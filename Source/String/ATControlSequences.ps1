using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# AT CONTROL SEQUENCES
#
# CONTAINS COMMON ANSI-TERMINATED STRINGS THAT ARE USED THROUGHOUT THE PROGRAM.
#
###############################################################################

Class ATControlSequences {
    Static [Boolean]$Use256ColorFallback     = $false
    Static [Boolean]$UseAsciiGlyphFallback   = $false
    Static [Int[]]$XtermCubeLevels           = [Int[]]@(0, 95, 135, 175, 215, 255)
    Static [String]$ForegroundColor24Prefix  = "`e[38;2;"
    Static [String]$BackgroundColor24Prefix  = "`e[48;2;"
    Static [String]$DecorationBlink          = "`e[5m"
    Static [String]$DecorationItalic         = "`e[3m"
    Static [String]$DecorationUnderline      = "`e[4m"
    Static [String]$DecorationStrikethru     = "`e[9m"
    Static [String]$ModifierReset            = "`e[0m"
    Static [String]$CursorHide               = "`e[?25l"
    Static [String]$CursorShow               = "`e[?25h"
    Static [String]$DrawOptimizeOn           = "`e[?2026h"
    Static [String]$DrawOptimizeOff          = "`e[?2026l"
    Static [String]$ClearScreen              = "`e[2J"
    Static [String]$CursorHome               = "`e[H"
    Static [String]$AltScreenEnter           = "`e[?1049h"
    Static [String]$AltScreenExit            = "`e[?1049l"

    Hidden Static [Int]NearestXtermCubeIndex(
        [Int]$Channel
    ) {
        If($Channel -LT 48) {
            Return 0
        }

        If($Channel -LT 115) {
            Return 1
        }

        If($Channel -LT 155) {
            Return 2
        }

        If($Channel -LT 195) {
            Return 3
        }

        If($Channel -LT 235) {
            Return 4
        }

        Return 5
    }

    Static [Int]RgbToXterm256(
        [Int]$R,
        [Int]$G,
        [Int]$B
    ) {
        [Int]$ClampedR = [Math]::Clamp($R, 0, 255)
        [Int]$ClampedG = [Math]::Clamp($G, 0, 255)
        [Int]$ClampedB = [Math]::Clamp($B, 0, 255)

        [Int]$Ri       = [ATControlSequences]::NearestXtermCubeIndex($ClampedR)
        [Int]$Gi       = [ATControlSequences]::NearestXtermCubeIndex($ClampedG)
        [Int]$Bi       = [ATControlSequences]::NearestXtermCubeIndex($ClampedB)

        [Int]$Cr       = [ATControlSequences]::XtermCubeLevels[$Ri]
        [Int]$Cg       = [ATControlSequences]::XtermCubeLevels[$Gi]
        [Int]$Cb       = [ATControlSequences]::XtermCubeLevels[$Bi]
        [Int]$CubeIdx  = 16 + (36 * $Ri) + (6 * $Gi) + $Bi
        [Int]$DrC      = $ClampedR - $Cr
        [Int]$DgC      = $ClampedG - $Cg
        [Int]$DbC      = $ClampedB - $Cb
        [Int]$CubeDist = ($DrC * $DrC) + ($DgC * $DgC) + ($DbC * $DbC)

        [Double]$GrayAvg = ($ClampedR + $ClampedG + $ClampedB) / 3.0
        [Int]$GrayStep   = [Math]::Clamp([Int][Math]::Round(($GrayAvg - 8.0) / 10.0), 0, 23)
        [Int]$Gv         = 8 + (10 * $GrayStep)
        [Int]$DrG        = $ClampedR - $Gv
        [Int]$DgG        = $ClampedG - $Gv
        [Int]$DbG        = $ClampedB - $Gv
        [Int]$GrayDist   = ($DrG * $DrG) + ($DgG * $DgG) + ($DbG * $DbG)

        If($GrayDist -LT $CubeDist) {
            Return (232 + $GrayStep)
        }

        Return $CubeIdx
    }

    Static [String]GenerateFG24String(
        [TrueColor]$Color
    ) {
        If([ATControlSequences]::Use256ColorFallback -EQ $true) {
            [Int]$Idx = [ATControlSequences]::RgbToXterm256($Color.Red.Value, $Color.Green.Value, $Color.Blue.Value)

            Return "`e[38;5;$($Idx)m"
        }

        Return "$([ATControlSequences]::ForegroundColor24Prefix)$($Color.Red.Value);$($Color.Green.Value);$($Color.Blue.Value)m"
    }

    Static [String]GenerateBG24String(
        [TrueColor]$Color
    ) {
        If([ATControlSequences]::Use256ColorFallback -EQ $true) {
            [Int]$Idx = [ATControlSequences]::RgbToXterm256($Color.Red.Value, $Color.Green.Value, $Color.Blue.Value)

            Return "`e[48;5;$($Idx)m"
        }

        Return "$([ATControlSequences]::BackgroundColor24Prefix)$($Color.Red.Value);$($Color.Green.Value);$($Color.Blue.Value)m"
    }

    Static [String]GenerateCoordinateString(
        [Int]$Row,
        [Int]$Column
    ) {
        Return "`e[$($Row.ToString());$($Column.ToString())H"
    }

    Static [String]GenerateThemeBgString() {
        If([ColorLibrary]::UseThemeBackground -EQ $true) {
            Return [ATControlSequences]::GenerateBG24String([ColorLibrary]::ThemeBackground)
        }

        Return ''
    }

    Static [String]GenerateThemeResetString() {
        If([ColorLibrary]::UseThemeBackground -EQ $true) {
            Return "$([ATControlSequences]::ModifierReset)$([ATControlSequences]::GenerateBG24String([ColorLibrary]::ThemeBackground))"
        }

        Return [ATControlSequences]::ModifierReset
    }

    Static [String]GenerateThemeClearScreenString() {
        Return "$([ATControlSequences]::GenerateThemeResetString())$([ATControlSequences]::ClearScreen)$([ATControlSequences]::CursorHome)"
    }
}
