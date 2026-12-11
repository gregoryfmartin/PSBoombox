using namespace System
using namespace System.Globalization
using namespace System.IO
using namespace System.Management.Automation
using namespace System.Text

Set-StrictMode -Version Latest





<#
.SYNOPSIS
Asserts the state of a Context.
#>
Function Confirm-Context {
    Param(
        [Context]$Context
    )

    If($null -EQ $Context) {
        [ContextBroadcaster]::StaticBroadcast(
            "$([CustomEvents]::BadContext)",
            $null,
            $null
        )
    }
}





<#
.SYNOPSIS
Formats a duration in milliseconds as MM:SS or H:MM:SS.
#>
Function Format-Duration {
    Param(
        [Int]$Milliseconds
    )

    If($Milliseconds -LE 0) {
        Return '00:00'
    }

    [Int]$TotalSeconds = [Int][Math]::Floor($Milliseconds / 1000.0)
    [Int]$Hours        = [Int][Math]::Floor($TotalSeconds / 3600.0)
    [Int]$Minutes      = [Int][Math]::Floor(($TotalSeconds % 3600) / 60.0)
    [Int]$Seconds      = $TotalSeconds % 60

    If($Hours -GT 0) {
        Return "$($Hours):$($Minutes.ToString('00')):$($Seconds.ToString('00'))"
    }

    Return "$($Minutes.ToString('00')):$($Seconds.ToString('00'))"
}





<#
.SYNOPSIS
Strips C0/C1 control characters and normalizes line breaks/tabs to single spaces for safe terminal rendering.
#>
Function Remove-TerminalControlChars {
    Param(
        [String]$Text
    )

    If(($null -EQ $Text) -OR ($Text.Length -EQ 0)) {
        Return ''
    }

    [Boolean]$IsPlainAscii = $true

    For([Int]$Idx = 0; $Idx -LT $Text.Length; $Idx++) {
        [Int]$Code = [Int]$Text[$Idx]

        If(($Code -LT 0x20) -OR ($Code -GE 0x7F)) {
            $IsPlainAscii = $false

            Break
        }
    }

    If($IsPlainAscii -EQ $true) {
        Return $Text
    }

    [StringBuilder]$Sb        = [StringBuilder]::new($Text.Length)
    [Boolean]$PrevWasSpace   = $false

    For([Int]$Idx = 0; $Idx -LT $Text.Length; $Idx++) {
        [Char]$Ch  = $Text[$Idx]
        [Int]$Code = [Int]$Ch

        If(($Ch -EQ "`r") -OR ($Ch -EQ "`n") -OR ($Ch -EQ "`t")) {
            If($PrevWasSpace -EQ $false) {
                $null         = $Sb.Append(' ')
                $PrevWasSpace = $true
            }

            Continue
        }

        If(($Code -LT 0x20) -OR (($Code -GE 0x7F) -AND ($Code -LE 0x9F))) {
            Continue
        }

        $null         = $Sb.Append($Ch)
        $PrevWasSpace = ($Ch -EQ ' ')
    }

    Return $Sb.ToString()
}





<#
.SYNOPSIS
Returns the terminal display-cell width (0, 1, or 2) of a Unicode scalar code point using East Asian Width rules.
#>
Function Get-RuneDisplayWidth {
    Param(
        [Int]$CodePoint
    )

    If(($CodePoint -LT 0x20) -OR (($CodePoint -GE 0x7F) -AND ($CodePoint -LE 0x9F))) {
        Return 0
    }

    If(($CodePoint -EQ 0xFEFF) -OR
       (($CodePoint -GE 0x1160) -AND ($CodePoint -LE 0x11FF)) -OR
       (($CodePoint -GE 0x200B) -AND ($CodePoint -LE 0x200F)) -OR
       (($CodePoint -GE 0xFE00) -AND ($CodePoint -LE 0xFE0F)) -OR
       (($CodePoint -GE 0xE0100) -AND ($CodePoint -LE 0xE01EF))) {
        Return 0
    }

    [UnicodeCategory]$Cat = [CharUnicodeInfo]::GetUnicodeCategory($CodePoint)

    If(($Cat -EQ [UnicodeCategory]::NonSpacingMark) -OR
       ($Cat -EQ [UnicodeCategory]::EnclosingMark) -OR
       ($Cat -EQ [UnicodeCategory]::Format)) {
        Return 0
    }

    # EAST ASIAN WIDE (W), FULLWIDTH (F), AND STANDARD WIDE EMOJI RANGES
    If((($CodePoint -GE 0x1100) -AND ($CodePoint -LE 0x115F)) -OR
       ($CodePoint -EQ 0x2329) -OR
       ($CodePoint -EQ 0x232A) -OR
       (($CodePoint -GE 0x2E80) -AND ($CodePoint -LE 0x303E)) -OR
       (($CodePoint -GE 0x3040) -AND ($CodePoint -LE 0x309F)) -OR
       (($CodePoint -GE 0x30A0) -AND ($CodePoint -LE 0x30FF)) -OR
       (($CodePoint -GE 0x3100) -AND ($CodePoint -LE 0xA4CF)) -OR
       (($CodePoint -GE 0xA960) -AND ($CodePoint -LE 0xA97F)) -OR
       (($CodePoint -GE 0xAC00) -AND ($CodePoint -LE 0xD7A3)) -OR
       (($CodePoint -GE 0xF900) -AND ($CodePoint -LE 0xFAFF)) -OR
       (($CodePoint -GE 0xFE10) -AND ($CodePoint -LE 0xFE19)) -OR
       (($CodePoint -GE 0xFE30) -AND ($CodePoint -LE 0xFE6F)) -OR
       (($CodePoint -GE 0xFF00) -AND ($CodePoint -LE 0xFF60)) -OR
       (($CodePoint -GE 0xFFE0) -AND ($CodePoint -LE 0xFFE6)) -OR
       (($CodePoint -GE 0x1F300) -AND ($CodePoint -LE 0x1FAFF)) -OR
       (($CodePoint -GE 0x20000) -AND ($CodePoint -LE 0x3FFFD))) {
        Return 2
    }

    Return 1
}





<#
.SYNOPSIS
Calculates the total terminal display-cell width of a string, handling multi-width CJK/fullwidth/emoji and combining marks.
#>
Function Get-TerminalDisplayWidth {
    Param(
        [String]$Text
    )

    If(($null -EQ $Text) -OR ($Text.Length -EQ 0)) {
        Return 0
    }

    [Boolean]$IsPlainAscii = $true

    For([Int]$Idx = 0; $Idx -LT $Text.Length; $Idx++) {
        [Int]$Code = [Int]$Text[$Idx]

        If(($Code -LT 0x20) -OR ($Code -GE 0x7F)) {
            $IsPlainAscii = $false

            Break
        }
    }

    If($IsPlainAscii -EQ $true) {
        Return $Text.Length
    }

    [Int]$TotalCells = 0
    [Int]$Pos        = 0

    While($Pos -LT $Text.Length) {
        [Char]$Ch        = $Text[$Pos]
        [Int]$CodePoint  = [Int]$Ch
        [Int]$Step       = 1

        If(([Char]::IsHighSurrogate($Ch) -EQ $true) -AND (($Pos + 1) -LT $Text.Length) -AND ([Char]::IsLowSurrogate($Text[$Pos + 1]) -EQ $true)) {
            $CodePoint = [Char]::ConvertToUtf32($Ch, $Text[$Pos + 1])
            $Step      = 2
        }

        $TotalCells += Get-RuneDisplayWidth $CodePoint
        $Pos        += $Step
    }

    Return $TotalCells
}





<#
.SYNOPSIS
Truncates text to fit within MaxWidth terminal display cells, appending an ellipsis when clipped.
#>
Function Format-TruncatedText {
    Param(
        [String]$Text,
        [Int]$MaxWidth
    )

    If($MaxWidth -LE 0) {
        Return ''
    }

    [String]$SafeText = Remove-TerminalControlChars $Text

    If($SafeText.Length -EQ 0) {
        Return ''
    }

    [Boolean]$IsPlainAscii = $true

    For([Int]$Idx = 0; $Idx -LT $SafeText.Length; $Idx++) {
        [Int]$Code = [Int]$SafeText[$Idx]

        If(($Code -LT 0x20) -OR ($Code -GE 0x7F)) {
            $IsPlainAscii = $false

            Break
        }
    }

    If($IsPlainAscii -EQ $true) {
        If($SafeText.Length -LE $MaxWidth) {
            Return $SafeText
        }

        If($MaxWidth -LE 3) {
            Return $SafeText.Substring(0, $MaxWidth)
        }

        [Int]$KeepLength = $MaxWidth - 3

        Return "$($SafeText.Substring(0, $KeepLength))..."
    }

    [Int]$TotalCells = Get-TerminalDisplayWidth $SafeText

    If($TotalCells -LE $MaxWidth) {
        Return $SafeText
    }

    [Int]$Budget        = ($MaxWidth -LE 3) ? $MaxWidth : ($MaxWidth - 3)
    [StringBuilder]$Sb  = [StringBuilder]::new($SafeText.Length)
    [Int]$CurrentCells  = 0
    [Int]$Pos           = 0

    While($Pos -LT $SafeText.Length) {
        [Char]$Ch       = $SafeText[$Pos]
        [Int]$CodePoint = [Int]$Ch
        [Int]$Step      = 1

        If(([Char]::IsHighSurrogate($Ch) -EQ $true) -AND (($Pos + 1) -LT $SafeText.Length) -AND ([Char]::IsLowSurrogate($SafeText[$Pos + 1]) -EQ $true)) {
            $CodePoint = [Char]::ConvertToUtf32($Ch, $SafeText[$Pos + 1])
            $Step      = 2
        }

        [Int]$RuneWidth = Get-RuneDisplayWidth $CodePoint

        # NEVER EMIT AN ORPHAN COMBINING MARK AT START
        If(($RuneWidth -EQ 0) -AND ($Sb.Length -EQ 0)) {
            $Pos += $Step

            Continue
        }

        If(($CurrentCells + $RuneWidth) -GT $Budget) {
            Break
        }

        $null          = $Sb.Append($SafeText, $Pos, $Step)
        $CurrentCells += $RuneWidth
        $Pos          += $Step
    }

    If($MaxWidth -LE 3) {
        Return $Sb.ToString()
    }

    Return "$($Sb.ToString())..."
}





<#
.SYNOPSIS
Truncates and right-pads text with ASCII spaces so the resulting string occupies exactly Width terminal display cells.
#>
Function Format-PaddedText {
    Param(
        [String]$Text,
        [Int]$Width
    )

    If($Width -LE 0) {
        Return ''
    }

    [String]$Clipped = Format-TruncatedText $Text $Width
    [Int]$Cells      = Get-TerminalDisplayWidth $Clipped
    [Int]$PadCount   = [Math]::Max(0, ($Width - $Cells))

    If($PadCount -EQ 0) {
        Return $Clipped
    }

    Return "$($Clipped)$(' ' * $PadCount)"
}





<#
.SYNOPSIS
Truncates and left-pads text with ASCII spaces so the resulting string occupies exactly Width terminal display cells.
#>
Function Format-LeftPaddedText {
    Param(
        [String]$Text,
        [Int]$Width
    )

    If($Width -LE 0) {
        Return ''
    }

    [String]$Clipped = Format-TruncatedText $Text $Width
    [Int]$Cells      = Get-TerminalDisplayWidth $Clipped
    [Int]$PadCount   = [Math]::Max(0, ($Width - $Cells))

    If($PadCount -EQ 0) {
        Return $Clipped
    }

    Return "$(' ' * $PadCount)$($Clipped)"
}





<#
.SYNOPSIS
Compacts a directory path by preserving the root/drive letter and leaf folder name.
#>
Function Format-CompactDirectoryPath {
    Param(
        [String]$DirectoryPath
    )

    If(($null -EQ $DirectoryPath) -OR ($DirectoryPath.Trim().Length -EQ 0)) {
        Return ''
    }

    [String]$Trimmed = $DirectoryPath.Trim()
    [String]$Root    = ''

    Try {
        $Root = [Path]::GetPathRoot($Trimmed)
    } Catch {
        Return $Trimmed
    }

    If(($null -EQ $Root) -OR ($Root.Length -EQ 0)) {
        Return $Trimmed
    }

    [String]$Remainder      = $Trimmed.Substring($Root.Length)
    [String]$CleanRoot      = $Root.Replace('/', '\')
    [String]$NormalizedRoot = ($CleanRoot.EndsWith('\') -EQ $true) ? $CleanRoot : "$($CleanRoot)\"
    [Char[]]$Separators     = [Char[]]@('\', '/')
    [String[]]$Segments     = $Remainder.Split($Separators, [StringSplitOptions]::RemoveEmptyEntries)

    If($Segments.Length -EQ 0) {
        Return $NormalizedRoot
    }

    If($Segments.Length -EQ 1) {
        Return "$($NormalizedRoot)$($Segments[0])"
    }

    Return "$($NormalizedRoot)..\$($Segments[$Segments.Length - 1])"
}





<#
.SYNOPSIS
Expands a leading tilde (~, ~/..., or ~\...) to the current user's profile directory.
#>
Function Expand-UserPath {
    Param(
        [String]$RawPath
    )

    If(($null -EQ $RawPath) -OR ($RawPath.Trim().Length -EQ 0)) {
        Return ''
    }

    [String]$Trimmed = $RawPath.Trim()

    If(($Trimmed -EQ '~') -OR ($Trimmed.StartsWith('~/') -EQ $true) -OR ($Trimmed.StartsWith('~\') -EQ $true)) {
        [String]$UserHome = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)

        If(($null -EQ $UserHome) -OR ($UserHome.Length -EQ 0)) {
            Return $Trimmed
        }

        If($Trimmed.Length -LE 2) {
            Return $UserHome
        }

        Return [Path]::Combine($UserHome, $Trimmed.Substring(2))
    }

    Return $Trimmed
}





<#
.SYNOPSIS
Returns the native operating-system path for the current FileSystem location.
#>
Function Get-FileSystemLocation {
    Param(
        [PathIntrinsics]$PathIntrinsics = $null
    )

    If($null -NE $PathIntrinsics) {
        Try {
            [String]$IntrinsicPath = $PathIntrinsics.CurrentFileSystemLocation.ProviderPath

            If(($null -NE $IntrinsicPath) -AND ($IntrinsicPath.Length -GT 0)) {
                Return $IntrinsicPath
            }
        } Catch {
            # FALL THROUGH TO SESSION LOCATION LOOKUP
        }
    }

    Try {
        [String]$LocationPath = (Get-Location -PSProvider 'FileSystem' -ErrorAction Stop).ProviderPath

        If(($null -NE $LocationPath) -AND ($LocationPath.Length -GT 0)) {
            Return $LocationPath
        }
    } Catch {
        # FALL THROUGH TO PROCESS WORKING DIRECTORY
    }

    Return [Directory]::GetCurrentDirectory()
}





<#
.SYNOPSIS
Resolves a filesystem path or PSDrive PSPath to a canonical native OS path.
#>
Function Resolve-FileSystemPath {
    Param(
        [String]$RawPath,
        [String]$BaseDirectory = '',
        [PathIntrinsics]$PathIntrinsics = $null
    )

    If(($null -EQ $RawPath) -OR ($RawPath.Trim().Length -EQ 0)) {
        Return ''
    }

    [String]$Candidate = Expand-UserPath $RawPath

    [Int]$ColonIndex       = $Candidate.IndexOf(':')
    [Boolean]$HasDriveName = $false

    If($ColonIndex -GT 0) {
        [String]$BeforeColon = $Candidate.Substring(0, $ColonIndex)

        If(($BeforeColon.Contains('/') -EQ $false) -AND ($BeforeColon.Contains('\') -EQ $false)) {
            $HasDriveName = $true
        }
    }

    If(($HasDriveName -EQ $true) -OR ($BaseDirectory.Trim().Length -EQ 0)) {
        [PathIntrinsics]$ActiveIntrinsics = ($null -NE $PathIntrinsics) ? $PathIntrinsics : $ExecutionContext.SessionState.Path
        [ProviderInfo]$Provider           = $null
        [PSDriveInfo]$Drive               = $null

        Try {
            [String]$ProviderPath = $ActiveIntrinsics.GetUnresolvedProviderPathFromPSPath($Candidate, [Ref]$Provider, [Ref]$Drive)

            If(($null -EQ $Provider) -OR ($Provider.Name -NE 'FileSystem')) {
                [String]$ProviderName = ($null -NE $Provider) ? $Provider.Name : 'Unknown'

                Throw [ArgumentException]::new("Path '$($RawPath)' uses non-FileSystem provider '$($ProviderName)'.")
            }

            Return [Path]::GetFullPath($ProviderPath)
        } Catch [DriveNotFoundException] {
            If($Global:IsWindows -EQ $false) {
                [String]$FallbackBase = ($BaseDirectory.Trim().Length -GT 0) ? $BaseDirectory : (Get-FileSystemLocation $ActiveIntrinsics)
                [String]$PosixPath    = [Path]::GetFullPath([Path]::Combine($FallbackBase, $Candidate))

                If(([Directory]::Exists($PosixPath) -EQ $true) -OR ([File]::Exists($PosixPath) -EQ $true)) {
                    Return $PosixPath
                }
            }

            Throw
        }
    }

    If([Path]::IsPathRooted($Candidate) -EQ $false) {
        $Candidate = [Path]::Combine($BaseDirectory, $Candidate)
    }

    Return [Path]::GetFullPath($Candidate)
}