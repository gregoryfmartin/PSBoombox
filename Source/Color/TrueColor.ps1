using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# TRUE COLOR SUPPORT
#
###############################################################################

Class TrueColor {
    [ColorChannel]$Red
    [ColorChannel]$Green
    [ColorChannel]$Blue

    TrueColor() {
        $this.Red   = [ColorChannel]::new()
        $this.Green = [ColorChannel]::new()
        $this.Blue  = [ColorChannel]::new()
    }

    TrueColor(
        [ColorChannel]$Red,
        [ColorChannel]$Green,
        [ColorChannel]$Blue
    ) {
        If(($null -EQ $Red) -OR
            ($null -EQ $Green) -OR
            ($null -EQ $Blue)) {
            $this.Red   = [ColorChannel]::new()
            $this.Green = [ColorChannel]::new()
            $this.Blue  = [ColorChannel]::new()
        } Else {
            $this.Red   = $Red
            $this.Green = $Green
            $this.Blue  = $Blue
        }
    }

    TrueColor(
        [Int]$Hex
    ) {
        $this.Red   = [ColorChannel]::new(($Hex -SHR 16) -BAND 0xFF)
        $this.Green = [ColorChannel]::new(($Hex -SHR 8) -BAND 0xFF)
        $this.Blue  = [ColorChannel]::new($Hex -BAND 0xFF)
    }

    TrueColor(
        [TrueColor]$Source
    ) {
        If($null -EQ $Source) {
            $this.Red   = [ColorChannel]::new()
            $this.Green = [ColorChannel]::new()
            $this.Blue  = [ColorChannel]::new()
        } Else {
            $this.Red   = [ColorChannel]::new($Source.Red.Value)
            $this.Green = [ColorChannel]::new($Source.Green.Value)
            $this.Blue  = [ColorChannel]::new($Source.Blue.Value)
        }
    }

    [Void]CopyFrom(
        [TrueColor]$Source
    ) {
        If($null -EQ $Source) {
            Return
        }

        $this.Red.SetValue($Source.Red.Value)
        $this.Green.SetValue($Source.Green.Value)
        $this.Blue.SetValue($Source.Blue.Value)
    }

    [String]ToHexString() {
        Return "#$($this.Red.Value.ToString('X2'))$($this.Green.Value.ToString('X2'))$($this.Blue.Value.ToString('X2'))"
    }

    Static [TrueColor]FromHex(
        [String]$HexString
    ) {
        If($null -EQ $HexString) {
            Throw [ArgumentException]::new('Hex color string cannot be null.')
        }

        [String]$Cleaned = $HexString.Trim()

        If($Cleaned.StartsWith('#') -EQ $true) {
            $Cleaned = $Cleaned.Substring(1)
        } Elseif($Cleaned.StartsWith('0x', [StringComparison]::OrdinalIgnoreCase) -EQ $true) {
            $Cleaned = $Cleaned.Substring(2)
        }

        If(($Cleaned -MATCH '^[0-9A-Fa-f]{6}$') -EQ $false) {
            Throw [ArgumentException]::new("Invalid 24-bit hex color '$($HexString)'.")
        }

        Return [TrueColor]::new([Convert]::ToInt32($Cleaned, 16))
    }

    Static [TrueColor]Blend(
        [TrueColor]$FromColor,
        [TrueColor]$ToColor,
        [Double]$Factor
    ) {
        If(($null -EQ $FromColor) -OR ($null -EQ $ToColor)) {
            Return [TrueColor]::new()
        }

        [Double]$T = [Math]::Clamp($Factor, 0.0, 1.0)
        [Int]$R    = [Int][Math]::Round($FromColor.Red.Value + (($ToColor.Red.Value - $FromColor.Red.Value) * $T))
        [Int]$G    = [Int][Math]::Round($FromColor.Green.Value + (($ToColor.Green.Value - $FromColor.Green.Value) * $T))
        [Int]$B    = [Int][Math]::Round($FromColor.Blue.Value + (($ToColor.Blue.Value - $FromColor.Blue.Value) * $T))

        Return [TrueColor]::new(
            [ColorChannel]::new($R),
            [ColorChannel]::new($G),
            [ColorChannel]::new($B)
        )
    }

    Static [Double]GetRelativeLuminance(
        [TrueColor]$Color
    ) {
        If($null -EQ $Color) {
            Return 0.0
        }

        [Double]$SR   = [Double]$Color.Red.Value / 255.0
        [Double]$SG   = [Double]$Color.Green.Value / 255.0
        [Double]$SB   = [Double]$Color.Blue.Value / 255.0
        [Double]$LinR = ($SR -LE 0.03928) ? ($SR / 12.92) : [Math]::Pow((($SR + 0.055) / 1.055), 2.4)
        [Double]$LinG = ($SG -LE 0.03928) ? ($SG / 12.92) : [Math]::Pow((($SG + 0.055) / 1.055), 2.4)
        [Double]$LinB = ($SB -LE 0.03928) ? ($SB / 12.92) : [Math]::Pow((($SB + 0.055) / 1.055), 2.4)

        Return (0.2126 * $LinR) + (0.7152 * $LinG) + (0.0722 * $LinB)
    }

    Static [Double]GetContrastRatio(
        [TrueColor]$ColorA,
        [TrueColor]$ColorB
    ) {
        [Double]$LumA = [TrueColor]::GetRelativeLuminance($ColorA)
        [Double]$LumB = [TrueColor]::GetRelativeLuminance($ColorB)
        [Double]$MaxL = [Math]::Max($LumA, $LumB)
        [Double]$MinL = [Math]::Min($LumA, $LumB)

        Return (($MaxL + 0.05) / ($MinL + 0.05))
    }

    Static [TrueColor]EnsureContrast(
        [TrueColor]$Foreground,
        [TrueColor]$Background,
        [TrueColor]$Anchor,
        [Double]$MinRatio
    ) {
        If($null -EQ $Foreground) {
            Return [TrueColor]::new($Anchor)
        }

        If(($null -EQ $Background) -OR ($null -EQ $Anchor)) {
            Return [TrueColor]::new($Foreground)
        }

        If([TrueColor]::GetContrastRatio($Foreground, $Background) -GE $MinRatio) {
            Return [TrueColor]::new($Foreground)
        }

        For([Int]$Step = 1; $Step -LE 10; $Step++) {
            [Double]$Factor       = [Double]$Step * 0.1
            [TrueColor]$Candidate = [TrueColor]::Blend($Foreground, $Anchor, $Factor)

            If([TrueColor]::GetContrastRatio($Candidate, $Background) -GE $MinRatio) {
                Return $Candidate
            }
        }

        Return [TrueColor]::new($Anchor)
    }
}

Class ColorLibrary {
    Static [TrueColor]$IndianRed                    = [TrueColor]::new(0xCD5C5C)
    Static [TrueColor]$Crimson                      = [TrueColor]::new(0xDC143C)
    Static [TrueColor]$LightCoral                   = [TrueColor]::new(0xF08080)
    Static [TrueColor]$Red                          = [TrueColor]::new(0xFF0000)
    Static [TrueColor]$Salmon                       = [TrueColor]::new(0xFA8072)
    Static [TrueColor]$FireBrick                    = [TrueColor]::new(0xB22222)
    Static [TrueColor]$DarkSalmon                   = [TrueColor]::new(0xE9967A)
    Static [TrueColor]$DarkRed                      = [TrueColor]::new(0x8B0000)
    Static [TrueColor]$Pink                         = [TrueColor]::new(0xFFC0CB)
    Static [TrueColor]$MediumVioletRed              = [TrueColor]::new(0xC71585)
    Static [TrueColor]$LightPink                    = [TrueColor]::new(0xFFB6C1)
    Static [TrueColor]$PaleVioletRed                = [TrueColor]::new(0xDB7093)
    Static [TrueColor]$HotPink                      = [TrueColor]::new(0xFF69B4)
    Static [TrueColor]$DeepPink                     = [TrueColor]::new(0xFF1493)
    Static [TrueColor]$LightSalmon                  = [TrueColor]::new(0xFFA07A)
    Static [TrueColor]$DarkOrange                   = [TrueColor]::new(0xFF8C00)
    Static [TrueColor]$Coral                        = [TrueColor]::new(0xFF7F50)
    Static [TrueColor]$Orange                       = [TrueColor]::new(0xFFA500)
    Static [TrueColor]$Tomato                       = [TrueColor]::new(0xFF6347)
    Static [TrueColor]$Gold                         = [TrueColor]::new(0xFFD700)
    Static [TrueColor]$OrangeRed                    = [TrueColor]::new(0xFF4500)
    Static [TrueColor]$Yellow                       = [TrueColor]::new(0xFFFF00)
    Static [TrueColor]$LightYellow                  = [TrueColor]::new(0xFFFFE0)
    Static [TrueColor]$PapayaWhip                   = [TrueColor]::new(0xFFEFD5)
    Static [TrueColor]$LemonChiffon                 = [TrueColor]::new(0xFFFACD)
    Static [TrueColor]$Moccasin                     = [TrueColor]::new(0xFFE4B5)
    Static [TrueColor]$LightGoldenrodYellow         = [TrueColor]::new(0xFAFAD2)
    Static [TrueColor]$PeachPuff                    = [TrueColor]::new(0xFFDAB9)
    Static [TrueColor]$PaleGoldenrod                = [TrueColor]::new(0xEEE8AA)
    Static [TrueColor]$Khaki                        = [TrueColor]::new(0xF0E68C)
    Static [TrueColor]$DarkKhaki                    = [TrueColor]::new(0xBDB76B)
    Static [TrueColor]$Lavender                     = [TrueColor]::new(0xE6E6FA)
    Static [TrueColor]$MediumOrchid                 = [TrueColor]::new(0xBA55D3)
    Static [TrueColor]$Thistle                      = [TrueColor]::new(0xD8BFD8)
    Static [TrueColor]$Plum                         = [TrueColor]::new(0xDDA0DD)
    Static [TrueColor]$DarkViolet                   = [TrueColor]::new(0x9400D3)
    Static [TrueColor]$Violet                       = [TrueColor]::new(0xEE82EE)
    Static [TrueColor]$BlueViolet                   = [TrueColor]::new(0x8A2BE2)
    Static [TrueColor]$Orchid                       = [TrueColor]::new(0xDA70D6)
    Static [TrueColor]$MediumPurple                 = [TrueColor]::new(0x9370DB)
    Static [TrueColor]$Magenta                      = [TrueColor]::new(0xFF00FF)
    Static [TrueColor]$Fuchsia                      = [TrueColor]::new(0xFF00FF)
    Static [TrueColor]$SlateBlue                    = [TrueColor]::new(0x6A5ACD)
    Static [TrueColor]$MediumSlateBlue              = [TrueColor]::new(0x7B68EE)
    Static [TrueColor]$DarkSlateBlue                = [TrueColor]::new(0x483D8B)
    Static [TrueColor]$Purple                       = [TrueColor]::new(0x800080)
    Static [TrueColor]$Indigo                       = [TrueColor]::new(0x4B0082)
    Static [TrueColor]$GreenYellow                  = [TrueColor]::new(0xADFF2F)
    Static [TrueColor]$SeaGreen                     = [TrueColor]::new(0x2E8B57)
    Static [TrueColor]$Chartreuse                   = [TrueColor]::new(0x7FFF00)
    Static [TrueColor]$ForestGreen                  = [TrueColor]::new(0x228B22)
    Static [TrueColor]$LawnGreen                    = [TrueColor]::new(0x7CFC00)
    Static [TrueColor]$Green                        = [TrueColor]::new(0x008000)
    Static [TrueColor]$Lime                         = [TrueColor]::new(0x00FF00)
    Static [TrueColor]$DarkGreen                    = [TrueColor]::new(0x006400)
    Static [TrueColor]$LimeGreen                    = [TrueColor]::new(0x32CD32)
    Static [TrueColor]$YellowGreen                  = [TrueColor]::new(0x9ACD32)
    Static [TrueColor]$PaleGreen                    = [TrueColor]::new(0x98FB98)
    Static [TrueColor]$OliveDrab                    = [TrueColor]::new(0x6B8E23)
    Static [TrueColor]$LightGreen                   = [TrueColor]::new(0x90EE90)
    Static [TrueColor]$Olive                        = [TrueColor]::new(0x808000)
    Static [TrueColor]$MediumSpringGreen            = [TrueColor]::new(0x00FA9A)
    Static [TrueColor]$DarkOliveGreen               = [TrueColor]::new(0x556B2F)
    Static [TrueColor]$SpringGreen                  = [TrueColor]::new(0x00FF7F)
    Static [TrueColor]$MediumAquamarine             = [TrueColor]::new(0x66CDAA)
    Static [TrueColor]$MediumSeaGreen               = [TrueColor]::new(0x3CB371)
    Static [TrueColor]$DarkSeaGreen                 = [TrueColor]::new(0x8FBC8F)
    Static [TrueColor]$LightSeaGreen                = [TrueColor]::new(0x20B2AA)
    Static [TrueColor]$DarkCyan                     = [TrueColor]::new(0x008B8B)
    Static [TrueColor]$Teal                         = [TrueColor]::new(0x008080)
    Static [TrueColor]$Aqua                         = [TrueColor]::new(0x00FFFF)
    Static [TrueColor]$Cyan                         = [TrueColor]::new(0x00FFFF)
    Static [TrueColor]$SkyBlue                      = [TrueColor]::new(0x87CEEB)
    Static [TrueColor]$LightCyan                    = [TrueColor]::new(0xE0FFFF)
    Static [TrueColor]$LightSkyBlue                 = [TrueColor]::new(0x87CEFA)
    Static [TrueColor]$PaleTurquoise                = [TrueColor]::new(0xAFEEEE)
    Static [TrueColor]$DeepSkyBlue                  = [TrueColor]::new(0x00BFFF)
    Static [TrueColor]$Aquamarine                   = [TrueColor]::new(0x7FFFD4)
    Static [TrueColor]$DodgerBlue                   = [TrueColor]::new(0x1E90FF)
    Static [TrueColor]$Turquoise                    = [TrueColor]::new(0x40E0D0)
    Static [TrueColor]$CornflowerBlue               = [TrueColor]::new(0x6495ED)
    Static [TrueColor]$MediumTurquoise              = [TrueColor]::new(0x48D1CC)
    Static [TrueColor]$RoyalBlue                    = [TrueColor]::new(0x4169E1)
    Static [TrueColor]$DarkTurquoise                = [TrueColor]::new(0x00CED1)
    Static [TrueColor]$Blue                         = [TrueColor]::new(0x0000FF)
    Static [TrueColor]$CadetBlue                    = [TrueColor]::new(0x5F9EA0)
    Static [TrueColor]$MediumBlue                   = [TrueColor]::new(0x0000CD)
    Static [TrueColor]$SteelBlue                    = [TrueColor]::new(0x4682B4)
    Static [TrueColor]$DarkBlue                     = [TrueColor]::new(0x00008B)
    Static [TrueColor]$LightSteelBlue               = [TrueColor]::new(0xB0C4DE)
    Static [TrueColor]$Navy                         = [TrueColor]::new(0x000080)
    Static [TrueColor]$PowderBlue                   = [TrueColor]::new(0xB0E0E6)
    Static [TrueColor]$MidnightBlue                 = [TrueColor]::new(0x191970)
    Static [TrueColor]$LightBlue                    = [TrueColor]::new(0xADD8E6)
    Static [TrueColor]$Cornsilk                     = [TrueColor]::new(0xFFF8DC)
    Static [TrueColor]$RosyBrown                    = [TrueColor]::new(0xBC8F8F)
    Static [TrueColor]$BlanchedAlmond               = [TrueColor]::new(0xFFEBCD)
    Static [TrueColor]$SandyBrown                   = [TrueColor]::new(0xF4A460)
    Static [TrueColor]$Bisque                       = [TrueColor]::new(0xFFE4C4)
    Static [TrueColor]$Goldenrod                    = [TrueColor]::new(0xDAA520)
    Static [TrueColor]$NavajoWhite                  = [TrueColor]::new(0xFFDEAD)
    Static [TrueColor]$DarkGoldenrod                = [TrueColor]::new(0xB8860B)
    Static [TrueColor]$Wheat                        = [TrueColor]::new(0xF5DEB3)
    Static [TrueColor]$Peru                         = [TrueColor]::new(0xCD853F)
    Static [TrueColor]$BurlyWood                    = [TrueColor]::new(0xDEB887)
    Static [TrueColor]$Chocolate                    = [TrueColor]::new(0xD2691E)
    Static [TrueColor]$Tan                          = [TrueColor]::new(0xD2B48C)
    Static [TrueColor]$SaddleBrown                  = [TrueColor]::new(0x8B4513)
    Static [TrueColor]$Sienna                       = [TrueColor]::new(0xA0522D)
    Static [TrueColor]$Maroon                       = [TrueColor]::new(0x800000)
    Static [TrueColor]$Brown                        = [TrueColor]::new(0xA52A2A)
    Static [TrueColor]$White                        = [TrueColor]::new(0xFFFFFF)
    Static [TrueColor]$Gainsboro                    = [TrueColor]::new(0xDCDCDC)
    Static [TrueColor]$Snow                         = [TrueColor]::new(0xFFFAFA)
    Static [TrueColor]$LightGrey                    = [TrueColor]::new(0xD3D3D3)
    Static [TrueColor]$Honeydew                     = [TrueColor]::new(0xF0FFF0)
    Static [TrueColor]$Silver                       = [TrueColor]::new(0xC0C0C0)
    Static [TrueColor]$MintCream                    = [TrueColor]::new(0xF5FFFA)
    Static [TrueColor]$DarkGrey                     = [TrueColor]::new(0xA9A9A9)
    Static [TrueColor]$Azure                        = [TrueColor]::new(0xF0FFFF)
    Static [TrueColor]$Grey                         = [TrueColor]::new(0x808080)
    Static [TrueColor]$AliceBlue                    = [TrueColor]::new(0xF0F8FF)
    Static [TrueColor]$DimGrey                      = [TrueColor]::new(0x696969)
    Static [TrueColor]$GhostWhite                   = [TrueColor]::new(0xF8F8FF)
    Static [TrueColor]$LightSlateGrey               = [TrueColor]::new(0x778899)
    Static [TrueColor]$WhiteSmoke                   = [TrueColor]::new(0xF5F5F5)
    Static [TrueColor]$SlateGrey                    = [TrueColor]::new(0x708090)
    Static [TrueColor]$Seashell                     = [TrueColor]::new(0xFFF5EE)
    Static [TrueColor]$DarkSlateGrey                = [TrueColor]::new(0x2F4F4F)
    Static [TrueColor]$Beige                        = [TrueColor]::new(0xF5F5DC)
    Static [TrueColor]$Black                        = [TrueColor]::new(0x000000)
    Static [TrueColor]$OldLace                      = [TrueColor]::new(0xFDF5E6)
    Static [TrueColor]$FloralWhite                  = [TrueColor]::new(0xFFFAF0)
    Static [TrueColor]$Ivory                        = [TrueColor]::new(0xFFFFF0)
    Static [TrueColor]$AntiqueWhite                 = [TrueColor]::new(0xFAEBD7)
    Static [TrueColor]$Linen                        = [TrueColor]::new(0xFAF0E6)
    Static [TrueColor]$LavenderBlush                = [TrueColor]::new(0xFFF0F5)
    Static [TrueColor]$AppleRedLight                = [TrueColor]::new(0xFF383C)
    Static [TrueColor]$AppleRedDark                 = [TrueColor]::new(0xFF4245)
    Static [TrueColor]$AppleOrangeLight             = [TrueColor]::new(0xFF8D28)
    Static [TrueColor]$AppleOrangeDark              = [TrueColor]::new(0xFF9230)
    Static [TrueColor]$AppleYellowLight             = [TrueColor]::new(0xFFCC00)
    Static [TrueColor]$AppleYellowDark              = [TrueColor]::new(0xFFD600)
    Static [TrueColor]$AppleGreenLight              = [TrueColor]::new(0x34C759)
    Static [TrueColor]$AppleGreenDark               = [TrueColor]::new(0x30D158)
    Static [TrueColor]$AppleMintLight               = [TrueColor]::new(0x00C8B3)
    Static [TrueColor]$AppleMintDark                = [TrueColor]::new(0x00DAC3)
    Static [TrueColor]$AppleTealLight               = [TrueColor]::new(0x00C3D0)
    Static [TrueColor]$AppleTealDark                = [TrueColor]::new(0x00D2E0)
    Static [TrueColor]$AppleCyanLight               = [TrueColor]::new(0x00C0E8)
    Static [TrueColor]$AppleCyanDark                = [TrueColor]::new(0x3CD3FE)
    Static [TrueColor]$AppleBlueLight               = [TrueColor]::new(0x0088FF)
    Static [TrueColor]$AppleBlueDark                = [TrueColor]::new(0x0091FF)
    Static [TrueColor]$AppleIndigoLight             = [TrueColor]::new(0x6155F5)
    Static [TrueColor]$AppleIndigoDark              = [TrueColor]::new(0x6D7CFF)
    Static [TrueColor]$ApplePurpleLight             = [TrueColor]::new(0xCB30E0)
    Static [TrueColor]$ApplePurpleDark              = [TrueColor]::new(0xDB34F2)
    Static [TrueColor]$ApplePinkLight               = [TrueColor]::new(0xFF2D55)
    Static [TrueColor]$ApplePinkDark                = [TrueColor]::new(0xFF375F)
    Static [TrueColor]$AppleBrownLight              = [TrueColor]::new(0xAC7F5E)
    Static [TrueColor]$AppleBrownDark               = [TrueColor]::new(0xB78A66)
    Static [TrueColor]$MistyRose                    = [TrueColor]::new(0xFFE4E1)
    Static [TrueColor]$ThemeBackground              = [TrueColor]::new(0x0C0C0C)
    Static [Boolean]$UseThemeBackground            = $true
    Static [TrueColor]$WindowBorderActiveColor      = [TrueColor]::new([ColorLibrary]::Ivory)
    Static [TrueColor]$WindowBorderInactiveColor    = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$TextActiveColor              = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$TextInactiveColor            = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$TextColor                    = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UICheckboxHasFocus           = [TrueColor]::new([ColorLibrary]::AppleMintLight)
    Static [TrueColor]$UICheckboxChecked            = [TrueColor]::new([ColorLibrary]::AppleGreenLight)
    Static [TrueColor]$UICheckboxInactiveColor      = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UICheckboxActive             = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UIChevronActive              = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UIChevronInactive            = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UIChevronHasFocus            = [TrueColor]::new([ColorLibrary]::AppleMintLight)
    Static [TrueColor]$UILabelActive                = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UILabelInactive              = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UITextInputActive            = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UITextInputInactive          = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UITextInputHasFocus          = [TrueColor]::new([ColorLibrary]::AppleMintLight)
    Static [TrueColor]$UITextInputPlaceholder       = [TrueColor]::new([ColorLibrary]::SlateGrey)
    Static [TrueColor]$UITextInputCursor            = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$UIButtonActive               = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UIButtonInactive             = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UIButtonHasFocus             = [TrueColor]::new([ColorLibrary]::AppleMintLight)
    Static [TrueColor]$UIButtonBracketActive        = [TrueColor]::new([ColorLibrary]::AppleCyanLight)
    Static [TrueColor]$UIButtonBracketHasFocus      = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$UIRadioButtonActive          = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UIRadioButtonInactive        = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UIRadioButtonHasFocus        = [TrueColor]::new([ColorLibrary]::AppleMintLight)
    Static [TrueColor]$UIRadioButtonSelected        = [TrueColor]::new([ColorLibrary]::AppleGreenLight)
    Static [TrueColor]$UIListItemActive              = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UIListItemInactive            = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UIListItemSelected            = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UIListItemSelectedBg          = [TrueColor]::Blend([TrueColor]::new(0x0C0C0C), [ColorLibrary]::AppleCyanLight, 0.28)
    Static [TrueColor]$UIListItemSelectedUnfocusedBg = [TrueColor]::Blend([TrueColor]::new(0x0C0C0C), [ColorLibrary]::GhostWhite, 0.14)
    Static [TrueColor]$UIListItemHasFocus            = [TrueColor]::new([ColorLibrary]::AppleMintLight)
    Static [TrueColor]$UIListScrollIndicator         = [TrueColor]::new([ColorLibrary]::AppleCyanLight)
    Static [TrueColor]$UINumberSpinnerActive        = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UINumberSpinnerInactive      = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UINumberSpinnerHasFocus      = [TrueColor]::new([ColorLibrary]::AppleMintLight)
    Static [TrueColor]$UINumberSpinnerValueModified = [TrueColor]::new([ColorLibrary]::AppleGreenLight)
    Static [TrueColor]$UIProgressBarFilled          = [TrueColor]::new([ColorLibrary]::AppleGreenLight)
    Static [TrueColor]$UIProgressBarEmpty           = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UIProgressBarInactive        = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UIProgressBarBorder          = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UIProgressBarText            = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UITabActive                  = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$UITabInactive                = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$UITabSelected                = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$UITabHasFocus                = [TrueColor]::new([ColorLibrary]::AppleMintLight)
    Static [TrueColor]$UITabBorderActive            = [TrueColor]::new([ColorLibrary]::Ivory)
    Static [TrueColor]$UITabBorderSelected          = [TrueColor]::new([ColorLibrary]::AppleCyanLight)
    Static [TrueColor]$UITabBorderHasFocus          = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$BoomboxBorderFocused         = [TrueColor]::new([ColorLibrary]::AppleCyanLight)
    Static [TrueColor]$BoomboxStatusPlaying         = [TrueColor]::new([ColorLibrary]::AppleGreenLight)
    Static [TrueColor]$BoomboxStatusPaused          = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$BoomboxStatusStopped         = [TrueColor]::new([ColorLibrary]::SlateGrey)
    Static [TrueColor]$BoomboxStatusError           = [TrueColor]::new([ColorLibrary]::AppleRedLight)
    Static [TrueColor]$BoomboxDirEntry              = [TrueColor]::new([ColorLibrary]::AppleCyanLight)
    Static [TrueColor]$BoomboxParentDirEntry        = [TrueColor]::new([ColorLibrary]::AppleOrangeLight)
    Static [TrueColor]$BoomboxPlaylistFileEntry     = [TrueColor]::new([ColorLibrary]::ApplePurpleLight)
    Static [TrueColor]$BoomboxMediaFileEntry        = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$BoomboxNowPlayingEntry       = [TrueColor]::new([ColorLibrary]::AppleGreenLight)
    Static [TrueColor]$BoomboxVolumeSafe            = [TrueColor]::new([ColorLibrary]::AppleGreenLight)
    Static [TrueColor]$BoomboxVolumeHigh            = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$BoomboxVolumeMuted           = [TrueColor]::new([ColorLibrary]::AppleRedLight)
    Static [TrueColor]$BoomboxScrubberFilled        = [TrueColor]::new([ColorLibrary]::AppleCyanLight)
    Static [TrueColor]$BoomboxModalBorder           = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$BoomboxFooterHint            = [TrueColor]::new([ColorLibrary]::LightSlateGrey)
    Static [TrueColor]$BoomboxFooterStatus          = [TrueColor]::new([ColorLibrary]::AppleCyanLight)
    Static [TrueColor]$BoomboxFooterError           = [TrueColor]::new([ColorLibrary]::AppleRedLight)
    Static [TrueColor]$BoomboxSpinnerActive         = [TrueColor]::new([ColorLibrary]::AppleGreenLight)
    Static [TrueColor]$BoomboxEqActive              = [TrueColor]::new([ColorLibrary]::AppleMintLight)
    Static [TrueColor]$BoomboxEqInactive            = [TrueColor]::new([ColorLibrary]::SlateGrey)
    Static [TrueColor]$BoomboxEqBypassed            = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$BoomboxEqSliderPos           = [TrueColor]::new([ColorLibrary]::AppleCyanLight)
    Static [TrueColor]$BoomboxEqSliderNeg           = [TrueColor]::new([ColorLibrary]::AppleOrangeLight)
    Static [TrueColor]$BoomboxEqSliderZero          = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$BoomboxEqSliderTrack         = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$BoomboxEqSliderFocused       = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$BoomboxVizTrackLabel           = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$BoomboxVizHint                 = [TrueColor]::new([ColorLibrary]::LightSlateGrey)
    Static [TrueColor]$BoomboxVizPeakCap              = [TrueColor]::new([ColorLibrary]::White)
    Static [TrueColor]$BoomboxVizAxis                 = [TrueColor]::new([ColorLibrary]::DarkSlateGrey)
    Static [TrueColor]$BoomboxWarningBorder           = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$BoomboxWarningTitle            = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$BoomboxWarningText             = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor]$BoomboxWarningDimOk            = [TrueColor]::new([ColorLibrary]::AppleGreenLight)
    Static [TrueColor]$BoomboxWarningDimBad           = [TrueColor]::new([ColorLibrary]::AppleRedLight)
    Static [TrueColor]$BoomboxPodcastUnplayed         = [TrueColor]::new([ColorLibrary]::AppleCyanLight)
    Static [TrueColor]$BoomboxPodcastInProgress       = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$BoomboxPodcastPlayed           = [TrueColor]::new([ColorLibrary]::SlateGrey)
    Static [TrueColor]$BoomboxPodcastDownloaded       = [TrueColor]::new([ColorLibrary]::AppleGreenLight)
    Static [TrueColor]$BoomboxPodcastStreaming        = [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    Static [TrueColor]$BoomboxPodcastMetaLabel        = [TrueColor]::new([ColorLibrary]::AppleCyanLight)
    Static [TrueColor]$BoomboxPodcastMetaValue        = [TrueColor]::new([ColorLibrary]::GhostWhite)
    Static [TrueColor[]]$BoomboxVizSpectrumGradient  = @(
        [TrueColor]::new([ColorLibrary]::DeepSkyBlue),
        [TrueColor]::new([ColorLibrary]::AppleCyanLight),
        [TrueColor]::new([ColorLibrary]::AppleMintLight),
        [TrueColor]::new([ColorLibrary]::AppleGreenLight),
        [TrueColor]::new([ColorLibrary]::YellowGreen),
        [TrueColor]::new([ColorLibrary]::AppleYellowLight),
        [TrueColor]::new([ColorLibrary]::AppleOrangeLight),
        [TrueColor]::new([ColorLibrary]::AppleRedLight)
    )
    Static [TrueColor[]]$BoomboxVizMirrorGradient    = @(
        [TrueColor]::new([ColorLibrary]::AppleBlueLight),
        [TrueColor]::new([ColorLibrary]::AppleCyanLight),
        [TrueColor]::new([ColorLibrary]::AppleMintLight),
        [TrueColor]::new([ColorLibrary]::AppleIndigoLight),
        [TrueColor]::new([ColorLibrary]::ApplePurpleLight),
        [TrueColor]::new([ColorLibrary]::MediumOrchid),
        [TrueColor]::new([ColorLibrary]::ApplePinkLight),
        [TrueColor]::new([ColorLibrary]::HotPink)
    )
    Static [TrueColor[]]$BoomboxVizScopeGradient     = @(
        [TrueColor]::new([ColorLibrary]::AppleCyanLight),
        [TrueColor]::new([ColorLibrary]::AppleMintLight),
        [TrueColor]::new([ColorLibrary]::AppleGreenLight),
        [TrueColor]::new([ColorLibrary]::AppleYellowLight)
    )
    Static [TrueColor[]]$BoomboxVizRadialGradient    = @(
        [TrueColor]::new([ColorLibrary]::AppleIndigoDark),
        [TrueColor]::new([ColorLibrary]::AppleBlueLight),
        [TrueColor]::new([ColorLibrary]::AppleCyanLight),
        [TrueColor]::new([ColorLibrary]::AppleMintLight),
        [TrueColor]::new([ColorLibrary]::AppleYellowLight),
        [TrueColor]::new([ColorLibrary]::AppleOrangeLight),
        [TrueColor]::new([ColorLibrary]::ApplePinkLight),
        [TrueColor]::new([ColorLibrary]::White)
    )
    Static [TrueColor[]]$BoomboxVizWaterfallGradient = @(
        [TrueColor]::new([ColorLibrary]::Black),
        [TrueColor]::new([ColorLibrary]::MidnightBlue),
        [TrueColor]::new([ColorLibrary]::DarkSlateBlue),
        [TrueColor]::new([ColorLibrary]::AppleBlueLight),
        [TrueColor]::new([ColorLibrary]::AppleCyanLight),
        [TrueColor]::new([ColorLibrary]::AppleMintLight),
        [TrueColor]::new([ColorLibrary]::AppleYellowLight),
        [TrueColor]::new([ColorLibrary]::AppleOrangeLight),
        [TrueColor]::new([ColorLibrary]::AppleRedLight)
    )
    Static [TrueColor[]]$BoomboxVizChristmasPalette  = @(
        [TrueColor]::new(0x145A32),
        [TrueColor]::new(0x1E8449),
        [TrueColor]::new(0x2ECC71),
        [TrueColor]::new([ColorLibrary]::SaddleBrown),
        [TrueColor]::new([ColorLibrary]::Gold),
        [TrueColor]::new(0xFFF3B0),
        [TrueColor]::new([ColorLibrary]::White),
        [TrueColor]::new(0xA9DCFF),
        [TrueColor]::new([ColorLibrary]::AppleRedLight),
        [TrueColor]::new([ColorLibrary]::AppleYellowLight),
        [TrueColor]::new([ColorLibrary]::AppleBlueLight),
        [TrueColor]::new([ColorLibrary]::AppleCyanLight),
        [TrueColor]::new([ColorLibrary]::ApplePinkLight),
        [TrueColor]::new(0xFFF8E7)
    )
    Static [TrueColor[]]$BoomboxVizCabinPalette      = @(
        [TrueColor]::new(0x071022),
        [TrueColor]::new(0x11223E),
        [TrueColor]::new(0xFFFBE6),
        [TrueColor]::new(0xD8D4B8),
        [TrueColor]::new(0x46638A),
        [TrueColor]::new(0xE8F4FF),
        [TrueColor]::new(0x0D2B22),
        [TrueColor]::new(0x194D3B),
        [TrueColor]::new(0xE6F2FA),
        [TrueColor]::new(0x8CB2CF),
        [TrueColor]::new(0x6E3F24),
        [TrueColor]::new(0x3E2415),
        [TrueColor]::new(0xFFE27A),
        [TrueColor]::new(0xFF9F38)
    )
    Static [TrueColor[]]$BoomboxVizFireplacePalette  = @(
        [TrueColor]::new(0x3B3736),
        [TrueColor]::new(0x5A5350),
        [TrueColor]::new(0x7C746E),
        [TrueColor]::new(0x6B3E26),
        [TrueColor]::new(0x8E5636),
        [TrueColor]::new(0x140C0A),
        [TrueColor]::new(0x4E2A17),
        [TrueColor]::new(0x9E1B14),
        [TrueColor]::new(0xE03616),
        [TrueColor]::new(0xFF7B19),
        [TrueColor]::new(0xFFD038),
        [TrueColor]::new(0xFFF7D6),
        [TrueColor]::new(0x1F7A3E),
        [TrueColor]::new(0xD62839)
    )
    Static [TrueColor[]]$BoomboxVizRudolphPalette    = @(
        [TrueColor]::new(0x5E3C23),
        [TrueColor]::new(0x8C5E3C),
        [TrueColor]::new(0x6B3E20),
        [TrueColor]::new(0x9A5B32),
        [TrueColor]::new(0xCFA074),
        [TrueColor]::new(0xF6E6D2),
        [TrueColor]::new(0x120D0A),
        [TrueColor]::new(0xFF1E2D),
        [TrueColor]::new(0xFFD6DC),
        [TrueColor]::new(0xFF4D6A),
        [TrueColor]::new(0xA8182E),
        [TrueColor]::new([ColorLibrary]::White),
        [TrueColor]::new(0x228B4E)
    )
    Static [TrueColor[]]$BoomboxVizSleighPalette       = @(
        [TrueColor]::new(0x060D21),
        [TrueColor]::new(0x0F1E42),
        [TrueColor]::new(0x1F3A68),
        [TrueColor]::new(0xFFFCE8),
        [TrueColor]::new(0xB8CDE6),
        [TrueColor]::new(0x05070D),
        [TrueColor]::new(0x2D466E),
        [TrueColor]::new(0xF0F7FF),
        [TrueColor]::new(0xFFD859),
        [TrueColor]::new(0x7DD3FC),
        [TrueColor]::new(0xFF2A3B),
        [TrueColor]::new(0x10253A)
    )
    Static [TrueColor[]]$BoomboxVizSpringMeadowPalette = @(
        [TrueColor]::new(0x2B78C5),
        [TrueColor]::new(0x87CEFA),
        [TrueColor]::new(0xFFF4B0),
        [TrueColor]::new(0xFFFFFF),
        [TrueColor]::new(0x2E8B57),
        [TrueColor]::new(0x1E6B3A),
        [TrueColor]::new(0x3CB371),
        [TrueColor]::new(0x228B22),
        [TrueColor]::new(0xFF7EB6),
        [TrueColor]::new(0xFFD93D),
        [TrueColor]::new(0xC39BD3),
        [TrueColor]::new(0xFF6B6B),
        [TrueColor]::new(0xFFFDF7),
        [TrueColor]::new(0xF4D03F)
    )
    Static [TrueColor[]]$BoomboxVizFlowerGardenPalette = @(
        [TrueColor]::new(0x4AA3DF),
        [TrueColor]::new(0x8D6E63),
        [TrueColor]::new(0xBCAAA4),
        [TrueColor]::new(0x3E2723),
        [TrueColor]::new(0x1B5E20),
        [TrueColor]::new(0x43A047),
        [TrueColor]::new(0x2E7D32),
        [TrueColor]::new(0xFFD600),
        [TrueColor]::new(0x5D4037),
        [TrueColor]::new(0xE53935),
        [TrueColor]::new(0xF06292),
        [TrueColor]::new(0xAB47BC),
        [TrueColor]::new(0xFFFFFF),
        [TrueColor]::new(0xFFF176)
    )
    Static [TrueColor[]]$BoomboxVizVolleyballPalette   = @(
        [TrueColor]::new(0x2C225A),
        [TrueColor]::new(0xD95B5B),
        [TrueColor]::new(0xFFB36B),
        [TrueColor]::new(0xFFF5C0),
        [TrueColor]::new(0xFF8C42),
        [TrueColor]::new(0x134E6F),
        [TrueColor]::new(0xFFCA7A),
        [TrueColor]::new(0xB97A45),
        [TrueColor]::new(0xE6B87D),
        [TrueColor]::new(0x140E1A),
        [TrueColor]::new(0xFF924C),
        [TrueColor]::new(0x2B2533),
        [TrueColor]::new(0xF2E6D8),
        [TrueColor]::new(0xFFFDF5)
    )
    Static [TrueColor[]]$BoomboxVizOceanWavesPalette   = @(
        [TrueColor]::new(0xF0D5A0),
        [TrueColor]::new(0xD4B47C),
        [TrueColor]::new(0x9E7B4F),
        [TrueColor]::new(0x0A4F70),
        [TrueColor]::new(0x1282A2),
        [TrueColor]::new(0x38C6BD),
        [TrueColor]::new(0xF7FCFF),
        [TrueColor]::new(0xA8ECE7),
        [TrueColor]::new(0xFFD52E),
        [TrueColor]::new(0xD9A404),
        [TrueColor]::new(0x1D6FD8),
        [TrueColor]::new(0x5CA8FF),
        [TrueColor]::new(0xF4A28C),
        [TrueColor]::new(0xFFFFFF)
    )
    Static [TrueColor[]]$BoomboxVizAutumnPathPalette   = @(
        [TrueColor]::new(0x5E4B56),
        [TrueColor]::new(0xE8B878),
        [TrueColor]::new(0x3B2314),
        [TrueColor]::new(0x6B4226),
        [TrueColor]::new(0xA9744F),
        [TrueColor]::new(0x5C3A21),
        [TrueColor]::new(0xC0392B),
        [TrueColor]::new(0xD35400),
        [TrueColor]::new(0xE67E22),
        [TrueColor]::new(0xF1C40F),
        [TrueColor]::new(0x8E3B2E),
        [TrueColor]::new(0x556B2F),
        [TrueColor]::new(0xFFAE42),
        [TrueColor]::new(0xFFF3C4)
    )
    Static [TrueColor[]]$BoomboxVizAutumnBikePalette   = @(
        [TrueColor]::new(0x3D5A80),
        [TrueColor]::new(0xE09F3E),
        [TrueColor]::new(0xD95D39),
        [TrueColor]::new(0xFFF0A6),
        [TrueColor]::new(0x1E1B24),
        [TrueColor]::new(0x2E2633),
        [TrueColor]::new(0xFFD166),
        [TrueColor]::new(0x26282E),
        [TrueColor]::new(0xE9B44C),
        [TrueColor]::new(0x575B66),
        [TrueColor]::new(0x0E0D12),
        [TrueColor]::new(0xFFB703),
        [TrueColor]::new(0xD62828),
        [TrueColor]::new(0xF77F00)
    )

    Static [Void]ResetSemanticDefaults() {
        [ColorLibrary]::ThemeBackground.CopyFrom([TrueColor]::new(0x0C0C0C))
        [ColorLibrary]::WindowBorderActiveColor.CopyFrom([ColorLibrary]::Ivory)
        [ColorLibrary]::WindowBorderInactiveColor.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::TextActiveColor.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::TextInactiveColor.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::TextColor.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UICheckboxHasFocus.CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::UICheckboxChecked.CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::UICheckboxInactiveColor.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UICheckboxActive.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UIChevronActive.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UIChevronInactive.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UIChevronHasFocus.CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::UILabelActive.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UILabelInactive.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UITextInputActive.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UITextInputInactive.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UITextInputHasFocus.CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::UITextInputPlaceholder.CopyFrom([ColorLibrary]::SlateGrey)
        [ColorLibrary]::UITextInputCursor.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::UIButtonActive.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UIButtonInactive.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UIButtonHasFocus.CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::UIButtonBracketActive.CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::UIButtonBracketHasFocus.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::UIRadioButtonActive.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UIRadioButtonInactive.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UIRadioButtonHasFocus.CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::UIRadioButtonSelected.CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::UIListItemActive.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UIListItemInactive.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UIListItemSelected.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UIListItemSelectedBg.CopyFrom(([TrueColor]::Blend([TrueColor]::new(0x0C0C0C), [ColorLibrary]::AppleCyanLight, 0.28)))
        [ColorLibrary]::UIListItemSelectedUnfocusedBg.CopyFrom(([TrueColor]::Blend([TrueColor]::new(0x0C0C0C), [ColorLibrary]::GhostWhite, 0.14)))
        [ColorLibrary]::UIListItemHasFocus.CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::UIListScrollIndicator.CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::UINumberSpinnerActive.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UINumberSpinnerInactive.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UINumberSpinnerHasFocus.CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::UINumberSpinnerValueModified.CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::UIProgressBarFilled.CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::UIProgressBarEmpty.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UIProgressBarInactive.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UIProgressBarBorder.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UIProgressBarText.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UITabActive.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::UITabInactive.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::UITabSelected.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::UITabHasFocus.CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::UITabBorderActive.CopyFrom([ColorLibrary]::Ivory)
        [ColorLibrary]::UITabBorderSelected.CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::UITabBorderHasFocus.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxBorderFocused.CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxStatusPlaying.CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::BoomboxStatusPaused.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxStatusStopped.CopyFrom([ColorLibrary]::SlateGrey)
        [ColorLibrary]::BoomboxStatusError.CopyFrom([ColorLibrary]::AppleRedLight)
        [ColorLibrary]::BoomboxDirEntry.CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxParentDirEntry.CopyFrom([ColorLibrary]::AppleOrangeLight)
        [ColorLibrary]::BoomboxPlaylistFileEntry.CopyFrom([ColorLibrary]::ApplePurpleLight)
        [ColorLibrary]::BoomboxMediaFileEntry.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::BoomboxNowPlayingEntry.CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::BoomboxVolumeSafe.CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::BoomboxVolumeHigh.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxVolumeMuted.CopyFrom([ColorLibrary]::AppleRedLight)
        [ColorLibrary]::BoomboxScrubberFilled.CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxModalBorder.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxFooterHint.CopyFrom([ColorLibrary]::LightSlateGrey)
        [ColorLibrary]::BoomboxFooterStatus.CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxFooterError.CopyFrom([ColorLibrary]::AppleRedLight)
        [ColorLibrary]::BoomboxSpinnerActive.CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::BoomboxEqActive.CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::BoomboxEqInactive.CopyFrom([ColorLibrary]::SlateGrey)
        [ColorLibrary]::BoomboxEqBypassed.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxEqSliderPos.CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxEqSliderNeg.CopyFrom([ColorLibrary]::AppleOrangeLight)
        [ColorLibrary]::BoomboxEqSliderZero.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::BoomboxEqSliderTrack.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::BoomboxEqSliderFocused.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxVizTrackLabel.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::BoomboxVizHint.CopyFrom([ColorLibrary]::LightSlateGrey)
        [ColorLibrary]::BoomboxVizPeakCap.CopyFrom([ColorLibrary]::White)
        [ColorLibrary]::BoomboxVizAxis.CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::BoomboxWarningBorder.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxWarningTitle.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxWarningText.CopyFrom([ColorLibrary]::GhostWhite)
        [ColorLibrary]::BoomboxWarningDimOk.CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::BoomboxWarningDimBad.CopyFrom([ColorLibrary]::AppleRedLight)
        [ColorLibrary]::BoomboxPodcastUnplayed.CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxPodcastInProgress.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxPodcastPlayed.CopyFrom([ColorLibrary]::SlateGrey)
        [ColorLibrary]::BoomboxPodcastDownloaded.CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::BoomboxPodcastStreaming.CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxPodcastMetaLabel.CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxPodcastMetaValue.CopyFrom([ColorLibrary]::GhostWhite)

        [ColorLibrary]::BoomboxVizSpectrumGradient[0].CopyFrom([ColorLibrary]::DeepSkyBlue)
        [ColorLibrary]::BoomboxVizSpectrumGradient[1].CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxVizSpectrumGradient[2].CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::BoomboxVizSpectrumGradient[3].CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::BoomboxVizSpectrumGradient[4].CopyFrom([ColorLibrary]::YellowGreen)
        [ColorLibrary]::BoomboxVizSpectrumGradient[5].CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxVizSpectrumGradient[6].CopyFrom([ColorLibrary]::AppleOrangeLight)
        [ColorLibrary]::BoomboxVizSpectrumGradient[7].CopyFrom([ColorLibrary]::AppleRedLight)

        [ColorLibrary]::BoomboxVizMirrorGradient[0].CopyFrom([ColorLibrary]::AppleBlueLight)
        [ColorLibrary]::BoomboxVizMirrorGradient[1].CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxVizMirrorGradient[2].CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::BoomboxVizMirrorGradient[3].CopyFrom([ColorLibrary]::AppleIndigoLight)
        [ColorLibrary]::BoomboxVizMirrorGradient[4].CopyFrom([ColorLibrary]::ApplePurpleLight)
        [ColorLibrary]::BoomboxVizMirrorGradient[5].CopyFrom([ColorLibrary]::MediumOrchid)
        [ColorLibrary]::BoomboxVizMirrorGradient[6].CopyFrom([ColorLibrary]::ApplePinkLight)
        [ColorLibrary]::BoomboxVizMirrorGradient[7].CopyFrom([ColorLibrary]::HotPink)

        [ColorLibrary]::BoomboxVizScopeGradient[0].CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxVizScopeGradient[1].CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::BoomboxVizScopeGradient[2].CopyFrom([ColorLibrary]::AppleGreenLight)
        [ColorLibrary]::BoomboxVizScopeGradient[3].CopyFrom([ColorLibrary]::AppleYellowLight)

        [ColorLibrary]::BoomboxVizRadialGradient[0].CopyFrom([ColorLibrary]::AppleIndigoDark)
        [ColorLibrary]::BoomboxVizRadialGradient[1].CopyFrom([ColorLibrary]::AppleBlueLight)
        [ColorLibrary]::BoomboxVizRadialGradient[2].CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxVizRadialGradient[3].CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::BoomboxVizRadialGradient[4].CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxVizRadialGradient[5].CopyFrom([ColorLibrary]::AppleOrangeLight)
        [ColorLibrary]::BoomboxVizRadialGradient[6].CopyFrom([ColorLibrary]::ApplePinkLight)
        [ColorLibrary]::BoomboxVizRadialGradient[7].CopyFrom([ColorLibrary]::White)

        [ColorLibrary]::BoomboxVizWaterfallGradient[0].CopyFrom([ColorLibrary]::Black)
        [ColorLibrary]::BoomboxVizWaterfallGradient[1].CopyFrom([ColorLibrary]::MidnightBlue)
        [ColorLibrary]::BoomboxVizWaterfallGradient[2].CopyFrom([ColorLibrary]::DarkSlateBlue)
        [ColorLibrary]::BoomboxVizWaterfallGradient[3].CopyFrom([ColorLibrary]::AppleBlueLight)
        [ColorLibrary]::BoomboxVizWaterfallGradient[4].CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxVizWaterfallGradient[5].CopyFrom([ColorLibrary]::AppleMintLight)
        [ColorLibrary]::BoomboxVizWaterfallGradient[6].CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxVizWaterfallGradient[7].CopyFrom([ColorLibrary]::AppleOrangeLight)
        [ColorLibrary]::BoomboxVizWaterfallGradient[8].CopyFrom([ColorLibrary]::AppleRedLight)

        [ColorLibrary]::BoomboxVizChristmasPalette[0].CopyFrom([TrueColor]::new(0x145A32))
        [ColorLibrary]::BoomboxVizChristmasPalette[1].CopyFrom([TrueColor]::new(0x1E8449))
        [ColorLibrary]::BoomboxVizChristmasPalette[2].CopyFrom([TrueColor]::new(0x2ECC71))
        [ColorLibrary]::BoomboxVizChristmasPalette[3].CopyFrom([ColorLibrary]::SaddleBrown)
        [ColorLibrary]::BoomboxVizChristmasPalette[4].CopyFrom([ColorLibrary]::Gold)
        [ColorLibrary]::BoomboxVizChristmasPalette[5].CopyFrom([TrueColor]::new(0xFFF3B0))
        [ColorLibrary]::BoomboxVizChristmasPalette[6].CopyFrom([ColorLibrary]::White)
        [ColorLibrary]::BoomboxVizChristmasPalette[7].CopyFrom([TrueColor]::new(0xA9DCFF))
        [ColorLibrary]::BoomboxVizChristmasPalette[8].CopyFrom([ColorLibrary]::AppleRedLight)
        [ColorLibrary]::BoomboxVizChristmasPalette[9].CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxVizChristmasPalette[10].CopyFrom([ColorLibrary]::AppleBlueLight)
        [ColorLibrary]::BoomboxVizChristmasPalette[11].CopyFrom([ColorLibrary]::AppleCyanLight)
        [ColorLibrary]::BoomboxVizChristmasPalette[12].CopyFrom([ColorLibrary]::ApplePinkLight)
        [ColorLibrary]::BoomboxVizChristmasPalette[13].CopyFrom([TrueColor]::new(0xFFF8E7))

        [ColorLibrary]::BoomboxVizCabinPalette[0].CopyFrom([TrueColor]::new(0x071022))
        [ColorLibrary]::BoomboxVizCabinPalette[1].CopyFrom([TrueColor]::new(0x11223E))
        [ColorLibrary]::BoomboxVizCabinPalette[2].CopyFrom([TrueColor]::new(0xFFFBE6))
        [ColorLibrary]::BoomboxVizCabinPalette[3].CopyFrom([TrueColor]::new(0xD8D4B8))
        [ColorLibrary]::BoomboxVizCabinPalette[4].CopyFrom([TrueColor]::new(0x46638A))
        [ColorLibrary]::BoomboxVizCabinPalette[5].CopyFrom([TrueColor]::new(0xE8F4FF))
        [ColorLibrary]::BoomboxVizCabinPalette[6].CopyFrom([TrueColor]::new(0x0D2B22))
        [ColorLibrary]::BoomboxVizCabinPalette[7].CopyFrom([TrueColor]::new(0x194D3B))
        [ColorLibrary]::BoomboxVizCabinPalette[8].CopyFrom([TrueColor]::new(0xE6F2FA))
        [ColorLibrary]::BoomboxVizCabinPalette[9].CopyFrom([TrueColor]::new(0x8CB2CF))
        [ColorLibrary]::BoomboxVizCabinPalette[10].CopyFrom([TrueColor]::new(0x6E3F24))
        [ColorLibrary]::BoomboxVizCabinPalette[11].CopyFrom([TrueColor]::new(0x3E2415))
        [ColorLibrary]::BoomboxVizCabinPalette[12].CopyFrom([TrueColor]::new(0xFFE27A))
        [ColorLibrary]::BoomboxVizCabinPalette[13].CopyFrom([TrueColor]::new(0xFF9F38))

        [ColorLibrary]::BoomboxVizFireplacePalette[0].CopyFrom([TrueColor]::new(0x3B3736))
        [ColorLibrary]::BoomboxVizFireplacePalette[1].CopyFrom([TrueColor]::new(0x5A5350))
        [ColorLibrary]::BoomboxVizFireplacePalette[2].CopyFrom([TrueColor]::new(0x7C746E))
        [ColorLibrary]::BoomboxVizFireplacePalette[3].CopyFrom([TrueColor]::new(0x6B3E26))
        [ColorLibrary]::BoomboxVizFireplacePalette[4].CopyFrom([TrueColor]::new(0x8E5636))
        [ColorLibrary]::BoomboxVizFireplacePalette[5].CopyFrom([TrueColor]::new(0x140C0A))
        [ColorLibrary]::BoomboxVizFireplacePalette[6].CopyFrom([TrueColor]::new(0x4E2A17))
        [ColorLibrary]::BoomboxVizFireplacePalette[7].CopyFrom([TrueColor]::new(0x9E1B14))
        [ColorLibrary]::BoomboxVizFireplacePalette[8].CopyFrom([TrueColor]::new(0xE03616))
        [ColorLibrary]::BoomboxVizFireplacePalette[9].CopyFrom([TrueColor]::new(0xFF7B19))
        [ColorLibrary]::BoomboxVizFireplacePalette[10].CopyFrom([TrueColor]::new(0xFFD038))
        [ColorLibrary]::BoomboxVizFireplacePalette[11].CopyFrom([TrueColor]::new(0xFFF7D6))
        [ColorLibrary]::BoomboxVizFireplacePalette[12].CopyFrom([TrueColor]::new(0x1F7A3E))
        [ColorLibrary]::BoomboxVizFireplacePalette[13].CopyFrom([TrueColor]::new(0xD62839))

        [ColorLibrary]::BoomboxVizRudolphPalette[0].CopyFrom([TrueColor]::new(0x5E3C23))
        [ColorLibrary]::BoomboxVizRudolphPalette[1].CopyFrom([TrueColor]::new(0x8C5E3C))
        [ColorLibrary]::BoomboxVizRudolphPalette[2].CopyFrom([TrueColor]::new(0x6B3E20))
        [ColorLibrary]::BoomboxVizRudolphPalette[3].CopyFrom([TrueColor]::new(0x9A5B32))
        [ColorLibrary]::BoomboxVizRudolphPalette[4].CopyFrom([TrueColor]::new(0xCFA074))
        [ColorLibrary]::BoomboxVizRudolphPalette[5].CopyFrom([TrueColor]::new(0xF6E6D2))
        [ColorLibrary]::BoomboxVizRudolphPalette[6].CopyFrom([TrueColor]::new(0x120D0A))
        [ColorLibrary]::BoomboxVizRudolphPalette[7].CopyFrom([TrueColor]::new(0xFF1E2D))
        [ColorLibrary]::BoomboxVizRudolphPalette[8].CopyFrom([TrueColor]::new(0xFFD6DC))
        [ColorLibrary]::BoomboxVizRudolphPalette[9].CopyFrom([TrueColor]::new(0xFF4D6A))
        [ColorLibrary]::BoomboxVizRudolphPalette[10].CopyFrom([TrueColor]::new(0xA8182E))
        [ColorLibrary]::BoomboxVizRudolphPalette[11].CopyFrom([ColorLibrary]::White)
        [ColorLibrary]::BoomboxVizRudolphPalette[12].CopyFrom([TrueColor]::new(0x228B4E))

        [ColorLibrary]::BoomboxVizSleighPalette[0].CopyFrom([TrueColor]::new(0x060D21))
        [ColorLibrary]::BoomboxVizSleighPalette[1].CopyFrom([TrueColor]::new(0x0F1E42))
        [ColorLibrary]::BoomboxVizSleighPalette[2].CopyFrom([TrueColor]::new(0x1F3A68))
        [ColorLibrary]::BoomboxVizSleighPalette[3].CopyFrom([TrueColor]::new(0xFFFCE8))
        [ColorLibrary]::BoomboxVizSleighPalette[4].CopyFrom([TrueColor]::new(0xB8CDE6))
        [ColorLibrary]::BoomboxVizSleighPalette[5].CopyFrom([TrueColor]::new(0x05070D))
        [ColorLibrary]::BoomboxVizSleighPalette[6].CopyFrom([TrueColor]::new(0x2D466E))
        [ColorLibrary]::BoomboxVizSleighPalette[7].CopyFrom([TrueColor]::new(0xF0F7FF))
        [ColorLibrary]::BoomboxVizSleighPalette[8].CopyFrom([TrueColor]::new(0xFFD859))
        [ColorLibrary]::BoomboxVizSleighPalette[9].CopyFrom([TrueColor]::new(0x7DD3FC))
        [ColorLibrary]::BoomboxVizSleighPalette[10].CopyFrom([TrueColor]::new(0xFF2A3B))
        [ColorLibrary]::BoomboxVizSleighPalette[11].CopyFrom([TrueColor]::new(0x10253A))

        [ColorLibrary]::BoomboxVizSpringMeadowPalette[0].CopyFrom([TrueColor]::new(0x2B78C5))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[1].CopyFrom([TrueColor]::new(0x87CEFA))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[2].CopyFrom([TrueColor]::new(0xFFF4B0))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[3].CopyFrom([TrueColor]::new(0xFFFFFF))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[4].CopyFrom([TrueColor]::new(0x2E8B57))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[5].CopyFrom([TrueColor]::new(0x1E6B3A))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[6].CopyFrom([TrueColor]::new(0x3CB371))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[7].CopyFrom([TrueColor]::new(0x228B22))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[8].CopyFrom([TrueColor]::new(0xFF7EB6))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[9].CopyFrom([TrueColor]::new(0xFFD93D))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[10].CopyFrom([TrueColor]::new(0xC39BD3))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[11].CopyFrom([TrueColor]::new(0xFF6B6B))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[12].CopyFrom([TrueColor]::new(0xFFFDF7))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[13].CopyFrom([TrueColor]::new(0xF4D03F))

        [ColorLibrary]::BoomboxVizFlowerGardenPalette[0].CopyFrom([TrueColor]::new(0x4AA3DF))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[1].CopyFrom([TrueColor]::new(0x8D6E63))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[2].CopyFrom([TrueColor]::new(0xBCAAA4))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[3].CopyFrom([TrueColor]::new(0x3E2723))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[4].CopyFrom([TrueColor]::new(0x1B5E20))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[5].CopyFrom([TrueColor]::new(0x43A047))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[6].CopyFrom([TrueColor]::new(0x2E7D32))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[7].CopyFrom([TrueColor]::new(0xFFD600))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[8].CopyFrom([TrueColor]::new(0x5D4037))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[9].CopyFrom([TrueColor]::new(0xE53935))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[10].CopyFrom([TrueColor]::new(0xF06292))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[11].CopyFrom([TrueColor]::new(0xAB47BC))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[12].CopyFrom([TrueColor]::new(0xFFFFFF))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[13].CopyFrom([TrueColor]::new(0xFFF176))

        [ColorLibrary]::BoomboxVizVolleyballPalette[0].CopyFrom([TrueColor]::new(0x2C225A))
        [ColorLibrary]::BoomboxVizVolleyballPalette[1].CopyFrom([TrueColor]::new(0xD95B5B))
        [ColorLibrary]::BoomboxVizVolleyballPalette[2].CopyFrom([TrueColor]::new(0xFFB36B))
        [ColorLibrary]::BoomboxVizVolleyballPalette[3].CopyFrom([TrueColor]::new(0xFFF5C0))
        [ColorLibrary]::BoomboxVizVolleyballPalette[4].CopyFrom([TrueColor]::new(0xFF8C42))
        [ColorLibrary]::BoomboxVizVolleyballPalette[5].CopyFrom([TrueColor]::new(0x134E6F))
        [ColorLibrary]::BoomboxVizVolleyballPalette[6].CopyFrom([TrueColor]::new(0xFFCA7A))
        [ColorLibrary]::BoomboxVizVolleyballPalette[7].CopyFrom([TrueColor]::new(0xB97A45))
        [ColorLibrary]::BoomboxVizVolleyballPalette[8].CopyFrom([TrueColor]::new(0xE6B87D))
        [ColorLibrary]::BoomboxVizVolleyballPalette[9].CopyFrom([TrueColor]::new(0x140E1A))
        [ColorLibrary]::BoomboxVizVolleyballPalette[10].CopyFrom([TrueColor]::new(0xFF924C))
        [ColorLibrary]::BoomboxVizVolleyballPalette[11].CopyFrom([TrueColor]::new(0x2B2533))
        [ColorLibrary]::BoomboxVizVolleyballPalette[12].CopyFrom([TrueColor]::new(0xF2E6D8))
        [ColorLibrary]::BoomboxVizVolleyballPalette[13].CopyFrom([TrueColor]::new(0xFFFDF5))

        [ColorLibrary]::BoomboxVizOceanWavesPalette[0].CopyFrom([TrueColor]::new(0xF0D5A0))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[1].CopyFrom([TrueColor]::new(0xD4B47C))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[2].CopyFrom([TrueColor]::new(0x9E7B4F))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[3].CopyFrom([TrueColor]::new(0x0A4F70))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[4].CopyFrom([TrueColor]::new(0x1282A2))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[5].CopyFrom([TrueColor]::new(0x38C6BD))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[6].CopyFrom([TrueColor]::new(0xF7FCFF))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[7].CopyFrom([TrueColor]::new(0xA8ECE7))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[8].CopyFrom([TrueColor]::new(0xFFD52E))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[9].CopyFrom([TrueColor]::new(0xD9A404))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[10].CopyFrom([TrueColor]::new(0x1D6FD8))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[11].CopyFrom([TrueColor]::new(0x5CA8FF))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[12].CopyFrom([TrueColor]::new(0xF4A28C))
        [ColorLibrary]::BoomboxVizOceanWavesPalette[13].CopyFrom([TrueColor]::new(0xFFFFFF))

        [ColorLibrary]::BoomboxVizAutumnPathPalette[0].CopyFrom([TrueColor]::new(0x5E4B56))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[1].CopyFrom([TrueColor]::new(0xE8B878))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[2].CopyFrom([TrueColor]::new(0x3B2314))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[3].CopyFrom([TrueColor]::new(0x6B4226))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[4].CopyFrom([TrueColor]::new(0xA9744F))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[5].CopyFrom([TrueColor]::new(0x5C3A21))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[6].CopyFrom([TrueColor]::new(0xC0392B))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[7].CopyFrom([TrueColor]::new(0xD35400))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[8].CopyFrom([TrueColor]::new(0xE67E22))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[9].CopyFrom([TrueColor]::new(0xF1C40F))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[10].CopyFrom([TrueColor]::new(0x8E3B2E))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[11].CopyFrom([TrueColor]::new(0x556B2F))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[12].CopyFrom([TrueColor]::new(0xFFAE42))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[13].CopyFrom([TrueColor]::new(0xFFF3C4))

        [ColorLibrary]::BoomboxVizAutumnBikePalette[0].CopyFrom([TrueColor]::new(0x3D5A80))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[1].CopyFrom([TrueColor]::new(0xE09F3E))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[2].CopyFrom([TrueColor]::new(0xD95D39))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[3].CopyFrom([TrueColor]::new(0xFFF0A6))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[4].CopyFrom([TrueColor]::new(0x1E1B24))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[5].CopyFrom([TrueColor]::new(0x2E2633))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[6].CopyFrom([TrueColor]::new(0xFFD166))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[7].CopyFrom([TrueColor]::new(0x26282E))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[8].CopyFrom([TrueColor]::new(0xE9B44C))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[9].CopyFrom([TrueColor]::new(0x575B66))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[10].CopyFrom([TrueColor]::new(0x0E0D12))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[11].CopyFrom([TrueColor]::new(0xFFB703))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[12].CopyFrom([TrueColor]::new(0xD62828))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[13].CopyFrom([TrueColor]::new(0xF77F00))
    }

    Static [TrueColor]GetRandom() {
        Return [TrueColor]::new(
            [ColorChannel]::new((Get-Random -Minimum 1 -Maximum 255)),
            [ColorChannel]::new((Get-Random -Minimum 1 -Maximum 255)),
            [ColorChannel]::new((Get-Random -Minimum 1 -Maximum 255))
        )
    }
}
