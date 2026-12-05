using namespace System
using namespace System.Collections.Generic
using namespace System.IO
using namespace System.Text

Set-StrictMode -Version Latest





###############################################################################
#
# UI TERMINAL ARTWORK RENDERER
#
# OPTION B AUTO-NEGOTIATED TERMINAL GRAPHICS RENDERER (KITTY GRAPHICS PROTOCOL,
# SIXEL, OR UNICODE HALF-BLOCK ANSI FALLBACK) BACKED BY THE SIXEL POWERSHELL
# MODULE AND PRE-COMPUTED SIDECAR ARTWORK CACHE FILES.
#
###############################################################################

Class UITerminalArtworkRenderer {
    Static [Int]$DefaultImageId = 7711

    [TerminalImageProtocol]$ActiveProtocol
    [Int]$CellWidthPx
    [Int]$CellHeightPx
    [String]$LastRenderedPath
    [Int]$LastTopRow
    [Int]$LastLeftCol
    [Int]$LastCellCols
    [Int]$LastCellRows
    [Boolean]$HasRenderedGraphics
    [Int]$ImageId
    [MMPodcastCacheService]$CacheService
    [Dictionary[String, String]]$MemorySequenceCache

    UITerminalArtworkRenderer(
        [Object]$Capabilities
    ) {
        $this.InitRenderer($Capabilities, $null)
    }

    UITerminalArtworkRenderer(
        [Object]$Capabilities,
        [MMPodcastCacheService]$CacheService
    ) {
        $this.InitRenderer($Capabilities, $CacheService)
    }

    Hidden [Void]InitRenderer(
        [Object]$Capabilities,
        [MMPodcastCacheService]$CacheService
    ) {
        $this.ActiveProtocol      = [TerminalImageProtocol]::HalfBlock
        $this.CellWidthPx         = 8
        $this.CellHeightPx        = 16
        $this.LastRenderedPath    = ''
        $this.LastTopRow          = 0
        $this.LastLeftCol         = 0
        $this.LastCellCols        = 0
        $this.LastCellRows        = 0
        $this.HasRenderedGraphics = $false
        $this.ImageId             = [UITerminalArtworkRenderer]::DefaultImageId
        $this.CacheService        = $CacheService
        $this.MemorySequenceCache = [Dictionary[String, String]]::new([StringComparer]::Ordinal)

        $this.ApplyCapabilities($Capabilities)
    }

    [Void]SetCacheService(
        [MMPodcastCacheService]$CacheService
    ) {
        $this.CacheService = $CacheService
    }

    [Void]ApplyCapabilities(
        [Object]$Capabilities
    ) {
        If($null -EQ $Capabilities) {
            $this.ActiveProtocol = [TerminalImageProtocol]::HalfBlock

            Return
        }

        [String]$ProtoStr = ($null -NE $Capabilities.Protocol) ? [String]$Capabilities.Protocol : 'HalfBlock'

        Switch($ProtoStr) {
            'KittyGraphics' {
                $this.ActiveProtocol = [TerminalImageProtocol]::KittyGraphics

                Break
            }

            'Sixel' {
                $this.ActiveProtocol = [TerminalImageProtocol]::Sixel

                Break
            }

            Default {
                $this.ActiveProtocol = [TerminalImageProtocol]::HalfBlock

                Break
            }
        }

        If($Capabilities.CellWidthPx -GE 4) {
            $this.CellWidthPx = [Int]$Capabilities.CellWidthPx
        }

        If($Capabilities.CellHeightPx -GE 6) {
            $this.CellHeightPx = [Int]$Capabilities.CellHeightPx
        }
    }

    [Void]ForceProtocol(
        [TerminalImageProtocol]$Protocol
    ) {
        $this.ActiveProtocol = $Protocol
        $this.Invalidate()
    }

    [Void]Invalidate() {
        $this.LastRenderedPath    = ''
        $this.LastCellCols        = 0
        $this.LastCellRows        = 0
        $this.HasRenderedGraphics = $false
    }

    [String]GetModuleProtocolName(
        [TerminalImageProtocol]$Protocol
    ) {
        Switch($Protocol) {
            ([TerminalImageProtocol]::KittyGraphics) {
                Return 'KittyGraphicsProtocol'
            }

            ([TerminalImageProtocol]::Sixel) {
                Return 'Sixel'
            }

            Default {
                Return 'Blocks'
            }
        }

        Return 'Blocks'
    }

    [String]GetOrBuildRawSequence(
        [String]$ImagePath,
        [Int]$CellCols,
        [Int]$CellRows
    ) {
        If(([String]::IsNullOrWhiteSpace($ImagePath) -EQ $true) -OR ([File]::Exists($ImagePath) -EQ $false) -OR ($CellCols -LE 0) -OR ($CellRows -LE 0)) {
            Return ''
        }

        [String]$ProtoName = $this.ActiveProtocol.ToString()
        [String]$MemKey    = "$($ImagePath)|$($ProtoName)|$($CellCols)x$($CellRows)"
        [String]$CachedSeq = ''

        If($this.MemorySequenceCache.TryGetValue($MemKey, [Ref]$CachedSeq) -EQ $true) {
            Return $CachedSeq
        }

        If($null -NE $this.CacheService) {
            [String]$DiskSeq = $this.CacheService.ReadArtworkSidecar($ImagePath, $ProtoName, $CellCols, $CellRows)

            If($DiskSeq.Length -GT 0) {
                $this.MemorySequenceCache[$MemKey] = $DiskSeq

                Return $DiskSeq
            }
        }

        [String]$RawSeq      = ''
        [String]$ModuleProto = $this.GetModuleProtocolName($this.ActiveProtocol)

        Try {
            [Object]$CmdResult = ConvertTo-Sixel -Path $ImagePath -Width $CellCols -Height $CellRows -Protocol $ModuleProto -Force -ErrorAction Stop 3>$null 4>$null 5>$null 6>$null

            If($CmdResult -IS [Array]) {
                $RawSeq = ($CmdResult -join "`n")
            } Elseif($null -NE $CmdResult) {
                $RawSeq = [String]$CmdResult
            }
        } Catch {
            $RawSeq = ''
        }

        If($RawSeq.Length -GT 0) {
            $this.MemorySequenceCache[$MemKey] = $RawSeq

            If($null -NE $this.CacheService) {
                [Void]$this.CacheService.SaveArtworkSidecar($ImagePath, $ProtoName, $CellCols, $CellRows, $RawSeq)
            }
        }

        Return $RawSeq
    }

    [Void]PrecomputeArtwork(
        [String]$ImagePath,
        [Int]$CellCols,
        [Int]$CellRows
    ) {
        [Void]$this.GetOrBuildRawSequence($ImagePath, $CellCols, $CellRows)
    }

    [String]BuildPositionedSequence(
        [String]$ImagePath,
        [Int]$TopRow,
        [Int]$LeftCol,
        [Int]$CellCols,
        [Int]$CellRows
    ) {
        If(([String]::IsNullOrWhiteSpace($ImagePath) -EQ $true) -OR ([File]::Exists($ImagePath) -EQ $false) -OR ($CellCols -LE 0) -OR ($CellRows -LE 0)) {
            Return ''
        }

        If(($this.HasRenderedGraphics -EQ $true) -AND ($this.LastRenderedPath -EQ $ImagePath) -AND ($this.LastTopRow -EQ $TopRow) -AND ($this.LastLeftCol -EQ $LeftCol) -AND ($this.LastCellCols -EQ $CellCols) -AND ($this.LastCellRows -EQ $CellRows)) {
            Return ''
        }

        [String]$RawSeq = $this.GetOrBuildRawSequence($ImagePath, $CellCols, $CellRows)

        If($RawSeq.Length -EQ 0) {
            Return ''
        }

        [String]$OutSeq = ''

        If($this.ActiveProtocol -EQ [TerminalImageProtocol]::HalfBlock) {
            [String[]]$Lines      = $RawSeq.Split(@("`r`n", "`n"), [StringSplitOptions]::RemoveEmptyEntries)
            [Int]$LineLimit       = [Math]::Min($Lines.Length, $CellRows)
            [StringBuilder]$Sb    = [StringBuilder]::new($RawSeq.Length + ($LineLimit * 16))
            [String]$EscPrefix    = [String][Char]27

            For([Int]$R = 0; $R -LT $LineLimit; $R++) {
                [Void]$Sb.Append("$($EscPrefix)[$($TopRow + $R);$($LeftCol)H")
                [Void]$Sb.Append($Lines[$R])
                [Void]$Sb.Append("$($EscPrefix)[0m")
            }

            $OutSeq = $Sb.ToString()
        } Else {
            [String]$EscPrefix = [String][Char]27
            $OutSeq            = "$($EscPrefix)[$($TopRow);$($LeftCol)H$($RawSeq)"
        }

        If($OutSeq.Length -GT 0) {
            $this.LastRenderedPath    = $ImagePath
            $this.LastTopRow          = $TopRow
            $this.LastLeftCol         = $LeftCol
            $this.LastCellCols        = $CellCols
            $this.LastCellRows        = $CellRows
            $this.HasRenderedGraphics = $true
        }

        Return $OutSeq
    }

    [String]BuildClearSequence() {
        [String]$OutSeq = ''

        If(($this.HasRenderedGraphics -EQ $true) -AND ($this.ActiveProtocol -EQ [TerminalImageProtocol]::KittyGraphics)) {
            [String]$Esc = [String][Char]27
            $OutSeq      = "$($Esc)_Ga=d,d=a,q=2$($Esc)\"
        }

        $this.Invalidate()

        Return $OutSeq
    }
}
