using namespace System
using namespace System.Collections.Generic
using namespace System.IO
using namespace System.Text

Set-StrictMode -Version Latest





###############################################################################
#
# UI THEME SERVICE
#
# LOADS EMBEDDED GOGH JSON COLOR THEMES AND OPTIONAL CUSTOM GOGH JSON FILES,
# MAPS PALETTES INTO COLORLIBRARY SEMANTIC TOKENS IN-PLACE, AND PERSISTS THE
# ACTIVE THEME TO %APPDATA%\PSBOOMBOX\CONFIG.JSON.
#
###############################################################################

Class UIThemeService {
    Static [String]$DefaultThemeName        = 'PSBoombox Default'
    Static [String]$ConfigDirectoryOverride = ''
    Static [String]$EmbeddedThemesFilePath  = ''

    [List[UIThemeDefinition]]$AllThemes
    [List[UIThemeDefinition]]$DarkThemes
    [List[UIThemeDefinition]]$LightThemes
    [UIThemeDefinition]$ActiveTheme
    [String]$ActiveThemeName
    [String]$ActiveCustomThemePath
    [PBConfigService]$ConfigService
    [String]$ConfigDirectory
    [String]$ConfigFilePath
    [String]$LastError
    [ScriptBlock]$OnThemeChanged

    UIThemeService() {
        $this.Initialize('')
    }

    UIThemeService(
        [String]$ConfigDirectory
    ) {
        $this.Initialize($ConfigDirectory)
    }

    UIThemeService(
        [PBConfigService]$ConfigService
    ) {
        $this.InitializeWithConfig($ConfigService)
    }

    [Void]Initialize(
        [String]$ConfigDirectory
    ) {
        [String]$TargetDir = $ConfigDirectory

        If(($null -EQ $TargetDir) -OR ($TargetDir.Trim().Length -EQ 0)) {
            $TargetDir = [UIThemeService]::ConfigDirectoryOverride
        }

        If(($null -EQ $TargetDir) -OR ($TargetDir.Trim().Length -EQ 0)) {
            $TargetDir = [PBConfigService]::ConfigDirectoryOverride
        }

        [PBConfigService]$LocalConfig = (($null -NE $TargetDir) -AND ($TargetDir.Trim().Length -GT 0)) ? [PBConfigService]::new($TargetDir) : [PBConfigService]::new()

        $this.InitializeWithConfig($LocalConfig)
    }

    [Void]InitializeWithConfig(
        [PBConfigService]$ConfigService
    ) {
        [PBConfigService]$ResolvedConfig = ($null -NE $ConfigService) ? $ConfigService : [PBConfigService]::new()

        $this.AllThemes             = [List[UIThemeDefinition]]::new()
        $this.DarkThemes            = [List[UIThemeDefinition]]::new()
        $this.LightThemes           = [List[UIThemeDefinition]]::new()
        $this.ActiveTheme           = $null
        $this.ActiveThemeName       = [UIThemeService]::DefaultThemeName
        $this.ActiveCustomThemePath = ''
        $this.ConfigService         = $ResolvedConfig
        $this.ConfigDirectory       = $ResolvedConfig.ConfigDirectory
        $this.ConfigFilePath        = $ResolvedConfig.ConfigFilePath
        $this.LastError             = ''
        $this.OnThemeChanged        = $null

        $this.LoadEmbeddedThemes()

        [UIThemeDefinition]$DefaultDef = $this.FindBuiltInTheme([UIThemeService]::DefaultThemeName)

        If($null -NE $DefaultDef) {
            $this.ActiveTheme = $DefaultDef
        }
    }

    [Void]LoadEmbeddedThemes() {
        $this.AllThemes.Clear()
        $this.DarkThemes.Clear()
        $this.LightThemes.Clear()

        [String]$JsonPath = [UIThemeService]::EmbeddedThemesFilePath

        If(($null -EQ $JsonPath) -OR ($JsonPath.Trim().Length -EQ 0) -OR ([File]::Exists($JsonPath) -EQ $false)) {
            [String]$Candidate = [Path]::Combine($PSScriptRoot, 'Themes.json')

            If([File]::Exists($Candidate) -EQ $true) {
                $JsonPath = $Candidate
            }
        }

        If(($null -EQ $JsonPath) -OR ($JsonPath.Trim().Length -EQ 0) -OR ([File]::Exists($JsonPath) -EQ $false)) {
            $this.LastError = 'Embedded Themes.json catalog not found.'

            Return
        }

        Try {
            [String]$RawJson = [File]::ReadAllText($JsonPath, [Encoding]::UTF8)
            [Object]$Parsed  = $RawJson | ConvertFrom-Json -ErrorAction Stop

            Foreach($Item in @($Parsed)) {
                [UIThemeDefinition]$Def = [UIThemeDefinition]::FromJsonObject($Item, '', $JsonPath, $false)
                $this.AllThemes.Add($Def)

                If($Def.Variant -EQ 'light') {
                    $this.LightThemes.Add($Def)
                } Else {
                    $this.DarkThemes.Add($Def)
                }
            }
        } Catch {
            $this.LastError = "Failed to load embedded themes: $($_.Exception.Message)"
        }
    }

    [UIThemeDefinition]FindBuiltInTheme(
        [String]$Name
    ) {
        If(($null -EQ $Name) -OR ($Name.Trim().Length -EQ 0)) {
            Return $null
        }

        [String]$Trimmed = $Name.Trim()

        Foreach($ThemeDef in $this.AllThemes) {
            If([String]::Equals($ThemeDef.Name, $Trimmed, [StringComparison]::OrdinalIgnoreCase) -EQ $true) {
                Return $ThemeDef
            }
        }

        Return $null
    }

    [UIThemeDefinition]LoadThemeFromFile(
        [String]$FilePath
    ) {
        $this.LastError = ''

        If(($null -EQ $FilePath) -OR ($FilePath.Trim().Length -EQ 0)) {
            $this.LastError = 'Theme file path cannot be empty.'

            Return $null
        }

        [String]$ResolvedPath = ''

        Try {
            [String]$Candidate = $FilePath.Trim()

            If([Path]::IsPathRooted($Candidate) -EQ $false) {
                $Candidate = [Path]::Combine((Get-Location).Path, $Candidate)
            }

            $ResolvedPath = [Path]::GetFullPath($Candidate)
        } Catch {
            $this.LastError = "Invalid theme path '$($FilePath)'."

            Return $null
        }

        If([File]::Exists($ResolvedPath) -EQ $false) {
            $this.LastError = "Theme file not found: '$($ResolvedPath)'."

            Return $null
        }

        Try {
            [String]$RawJson = [File]::ReadAllText($ResolvedPath, [Encoding]::UTF8)
            [Object]$Parsed  = $RawJson | ConvertFrom-Json -ErrorAction Stop

            If($null -EQ $Parsed) {
                $this.LastError = "Theme file '$($ResolvedPath)' is empty."

                Return $null
            }

            [Object]$TargetObj = $Parsed

            If($Parsed -IS [Array]) {
                If($Parsed.Length -EQ 0) {
                    $this.LastError = "Theme file '$($ResolvedPath)' contains an empty array."

                    Return $null
                }

                $TargetObj = $Parsed[0]
            }

            [String]$FallbackName = [Path]::GetFileNameWithoutExtension($ResolvedPath)

            Return [UIThemeDefinition]::FromJsonObject($TargetObj, $FallbackName, $ResolvedPath, $true)
        } Catch {
            $this.LastError = "Failed to parse theme file '$($ResolvedPath)': $($_.Exception.Message)"

            Return $null
        }
    }

    [Void]ApplyPaletteToColorLibrary(
        [UIThemeDefinition]$Theme
    ) {
        If($null -EQ $Theme) {
            Return
        }

        If($Theme.IsBuiltInDefault -EQ $true) {
            [ColorLibrary]::ResetSemanticDefaults()

            Return
        }

        [TrueColor]$Bg           = $Theme.Background
        [TrueColor]$Fg           = $Theme.Foreground
        [TrueColor]$Dim          = [TrueColor]::Blend($Bg, $Fg, 0.38)
        [TrueColor]$Muted        = [TrueColor]::Blend($Bg, $Fg, 0.58)
        [TrueColor]$BorderActive = [TrueColor]::Blend($Bg, $Fg, 0.80)

        [TrueColor]$Red     = [TrueColor]::EnsureContrast($Theme.Palette[1], $Bg, $Fg, 3.0)
        [TrueColor]$Green   = [TrueColor]::EnsureContrast($Theme.Palette[2], $Bg, $Fg, 3.0)
        [TrueColor]$Yellow  = [TrueColor]::EnsureContrast($Theme.Palette[3], $Bg, $Fg, 3.0)
        [TrueColor]$Blue    = [TrueColor]::EnsureContrast($Theme.Palette[4], $Bg, $Fg, 3.0)
        [TrueColor]$Magenta = [TrueColor]::EnsureContrast($Theme.Palette[5], $Bg, $Fg, 3.0)
        [TrueColor]$Cyan    = [TrueColor]::EnsureContrast($Theme.Palette[6], $Bg, $Fg, 3.0)
        [TrueColor]$Orange  = [TrueColor]::EnsureContrast(([TrueColor]::Blend($Red, $Yellow, 0.50)), $Bg, $Fg, 3.0)
        [TrueColor]$Mint    = [TrueColor]::EnsureContrast(([TrueColor]::Blend($Green, $Cyan, 0.50)), $Bg, $Fg, 3.0)

        [Boolean]$IsDarkTheme   = ([TrueColor]::GetRelativeLuminance($Bg) -LT 0.5)
        [Double]$SelectBgFactor = ($IsDarkTheme -EQ $true) ? 0.28 : 0.22
        [Double]$UnfocBgFactor  = ($IsDarkTheme -EQ $true) ? 0.14 : 0.11
        [TrueColor]$SelectedBg  = [TrueColor]::Blend($Bg, $Cyan, $SelectBgFactor)
        [TrueColor]$UnfocusedBg = [TrueColor]::Blend($Bg, $Fg, $UnfocBgFactor)
        [TrueColor]$SelectedFg  = [TrueColor]::EnsureContrast($Fg, $SelectedBg, $Fg, 4.5)

        [ColorLibrary]::ThemeBackground.CopyFrom($Bg)
        [ColorLibrary]::WindowBorderActiveColor.CopyFrom($BorderActive)
        [ColorLibrary]::WindowBorderInactiveColor.CopyFrom($Dim)
        [ColorLibrary]::TextActiveColor.CopyFrom($Fg)
        [ColorLibrary]::TextInactiveColor.CopyFrom($Dim)
        [ColorLibrary]::TextColor.CopyFrom($Fg)

        [ColorLibrary]::UICheckboxHasFocus.CopyFrom($Mint)
        [ColorLibrary]::UICheckboxChecked.CopyFrom($Green)
        [ColorLibrary]::UICheckboxInactiveColor.CopyFrom($Dim)
        [ColorLibrary]::UICheckboxActive.CopyFrom($Fg)

        [ColorLibrary]::UIChevronActive.CopyFrom($Fg)
        [ColorLibrary]::UIChevronInactive.CopyFrom($Dim)
        [ColorLibrary]::UIChevronHasFocus.CopyFrom($Mint)

        [ColorLibrary]::UILabelActive.CopyFrom($Fg)
        [ColorLibrary]::UILabelInactive.CopyFrom($Dim)

        [ColorLibrary]::UITextInputActive.CopyFrom($Fg)
        [ColorLibrary]::UITextInputInactive.CopyFrom($Dim)
        [ColorLibrary]::UITextInputHasFocus.CopyFrom($Mint)
        [ColorLibrary]::UITextInputPlaceholder.CopyFrom($Muted)
        [ColorLibrary]::UITextInputCursor.CopyFrom($Yellow)

        [ColorLibrary]::UIButtonActive.CopyFrom($Fg)
        [ColorLibrary]::UIButtonInactive.CopyFrom($Dim)
        [ColorLibrary]::UIButtonHasFocus.CopyFrom($Mint)
        [ColorLibrary]::UIButtonBracketActive.CopyFrom($Cyan)
        [ColorLibrary]::UIButtonBracketHasFocus.CopyFrom($Yellow)

        [ColorLibrary]::UIRadioButtonActive.CopyFrom($Fg)
        [ColorLibrary]::UIRadioButtonInactive.CopyFrom($Dim)
        [ColorLibrary]::UIRadioButtonHasFocus.CopyFrom($Mint)
        [ColorLibrary]::UIRadioButtonSelected.CopyFrom($Green)

        [ColorLibrary]::UIListItemActive.CopyFrom($Fg)
        [ColorLibrary]::UIListItemInactive.CopyFrom($Dim)
        [ColorLibrary]::UIListItemSelected.CopyFrom($SelectedFg)
        [ColorLibrary]::UIListItemSelectedBg.CopyFrom($SelectedBg)
        [ColorLibrary]::UIListItemSelectedUnfocusedBg.CopyFrom($UnfocusedBg)
        [ColorLibrary]::UIListItemHasFocus.CopyFrom($Mint)
        [ColorLibrary]::UIListScrollIndicator.CopyFrom($Cyan)

        [ColorLibrary]::UINumberSpinnerActive.CopyFrom($Fg)
        [ColorLibrary]::UINumberSpinnerInactive.CopyFrom($Dim)
        [ColorLibrary]::UINumberSpinnerHasFocus.CopyFrom($Mint)
        [ColorLibrary]::UINumberSpinnerValueModified.CopyFrom($Green)

        [ColorLibrary]::UIProgressBarFilled.CopyFrom($Green)
        [ColorLibrary]::UIProgressBarEmpty.CopyFrom($Dim)
        [ColorLibrary]::UIProgressBarInactive.CopyFrom($Dim)
        [ColorLibrary]::UIProgressBarBorder.CopyFrom($Fg)
        [ColorLibrary]::UIProgressBarText.CopyFrom($Fg)

        [ColorLibrary]::UITabActive.CopyFrom($Fg)
        [ColorLibrary]::UITabInactive.CopyFrom($Dim)
        [ColorLibrary]::UITabSelected.CopyFrom($Yellow)
        [ColorLibrary]::UITabHasFocus.CopyFrom($Mint)
        [ColorLibrary]::UITabBorderActive.CopyFrom($BorderActive)
        [ColorLibrary]::UITabBorderSelected.CopyFrom($Cyan)
        [ColorLibrary]::UITabBorderHasFocus.CopyFrom($Yellow)

        [ColorLibrary]::BoomboxBorderFocused.CopyFrom($Cyan)
        [ColorLibrary]::BoomboxStatusPlaying.CopyFrom($Green)
        [ColorLibrary]::BoomboxStatusPaused.CopyFrom($Yellow)
        [ColorLibrary]::BoomboxStatusStopped.CopyFrom($Muted)
        [ColorLibrary]::BoomboxStatusError.CopyFrom($Red)
        [ColorLibrary]::BoomboxDirEntry.CopyFrom($Cyan)
        [ColorLibrary]::BoomboxParentDirEntry.CopyFrom($Orange)
        [ColorLibrary]::BoomboxPlaylistFileEntry.CopyFrom($Magenta)
        [ColorLibrary]::BoomboxMediaFileEntry.CopyFrom($Fg)
        [ColorLibrary]::BoomboxNowPlayingEntry.CopyFrom($Green)
        [ColorLibrary]::BoomboxVolumeSafe.CopyFrom($Green)
        [ColorLibrary]::BoomboxVolumeHigh.CopyFrom($Yellow)
        [ColorLibrary]::BoomboxVolumeMuted.CopyFrom($Red)
        [ColorLibrary]::BoomboxScrubberFilled.CopyFrom($Cyan)
        [ColorLibrary]::BoomboxModalBorder.CopyFrom($Yellow)
        [ColorLibrary]::BoomboxFooterHint.CopyFrom($Muted)
        [ColorLibrary]::BoomboxFooterStatus.CopyFrom($Cyan)
        [ColorLibrary]::BoomboxFooterError.CopyFrom($Red)
        [ColorLibrary]::BoomboxSpinnerActive.CopyFrom($Green)

        [ColorLibrary]::BoomboxEqActive.CopyFrom($Mint)
        [ColorLibrary]::BoomboxEqInactive.CopyFrom($Muted)
        [ColorLibrary]::BoomboxEqBypassed.CopyFrom($Yellow)
        [ColorLibrary]::BoomboxEqSliderPos.CopyFrom($Cyan)
        [ColorLibrary]::BoomboxEqSliderNeg.CopyFrom($Orange)
        [ColorLibrary]::BoomboxEqSliderZero.CopyFrom($Fg)
        [ColorLibrary]::BoomboxEqSliderTrack.CopyFrom($Dim)
        [ColorLibrary]::BoomboxEqSliderFocused.CopyFrom($Yellow)

        [ColorLibrary]::BoomboxVizTrackLabel.CopyFrom($Fg)
        [ColorLibrary]::BoomboxVizHint.CopyFrom($Muted)
        [ColorLibrary]::BoomboxVizPeakCap.CopyFrom($Fg)
        [ColorLibrary]::BoomboxVizAxis.CopyFrom($Dim)

        [ColorLibrary]::BoomboxWarningBorder.CopyFrom($Yellow)
        [ColorLibrary]::BoomboxWarningTitle.CopyFrom($Yellow)
        [ColorLibrary]::BoomboxWarningText.CopyFrom($Fg)
        [ColorLibrary]::BoomboxWarningDimOk.CopyFrom($Green)
        [ColorLibrary]::BoomboxWarningDimBad.CopyFrom($Red)

        [ColorLibrary]::BoomboxPodcastUnplayed.CopyFrom($Cyan)
        [ColorLibrary]::BoomboxPodcastInProgress.CopyFrom($Yellow)
        [ColorLibrary]::BoomboxPodcastPlayed.CopyFrom($Muted)
        [ColorLibrary]::BoomboxPodcastDownloaded.CopyFrom($Green)
        [ColorLibrary]::BoomboxPodcastStreaming.CopyFrom($Yellow)
        [ColorLibrary]::BoomboxPodcastMetaLabel.CopyFrom($Cyan)
        [ColorLibrary]::BoomboxPodcastMetaValue.CopyFrom($Fg)

        [ColorLibrary]::BoomboxVizSpectrumGradient[0].CopyFrom($Blue)
        [ColorLibrary]::BoomboxVizSpectrumGradient[1].CopyFrom($Cyan)
        [ColorLibrary]::BoomboxVizSpectrumGradient[2].CopyFrom($Mint)
        [ColorLibrary]::BoomboxVizSpectrumGradient[3].CopyFrom($Green)
        [ColorLibrary]::BoomboxVizSpectrumGradient[4].CopyFrom(([TrueColor]::Blend($Green, $Yellow, 0.50)))
        [ColorLibrary]::BoomboxVizSpectrumGradient[5].CopyFrom($Yellow)
        [ColorLibrary]::BoomboxVizSpectrumGradient[6].CopyFrom($Orange)
        [ColorLibrary]::BoomboxVizSpectrumGradient[7].CopyFrom($Red)

        [ColorLibrary]::BoomboxVizMirrorGradient[0].CopyFrom($Blue)
        [ColorLibrary]::BoomboxVizMirrorGradient[1].CopyFrom($Cyan)
        [ColorLibrary]::BoomboxVizMirrorGradient[2].CopyFrom($Mint)
        [ColorLibrary]::BoomboxVizMirrorGradient[3].CopyFrom(([TrueColor]::Blend($Blue, $Magenta, 0.45)))
        [ColorLibrary]::BoomboxVizMirrorGradient[4].CopyFrom($Magenta)
        [ColorLibrary]::BoomboxVizMirrorGradient[5].CopyFrom(([TrueColor]::Blend($Magenta, $Red, 0.40)))
        [ColorLibrary]::BoomboxVizMirrorGradient[6].CopyFrom(([TrueColor]::Blend($Magenta, $Red, 0.70)))
        [ColorLibrary]::BoomboxVizMirrorGradient[7].CopyFrom($Red)

        [ColorLibrary]::BoomboxVizScopeGradient[0].CopyFrom($Cyan)
        [ColorLibrary]::BoomboxVizScopeGradient[1].CopyFrom($Mint)
        [ColorLibrary]::BoomboxVizScopeGradient[2].CopyFrom($Green)
        [ColorLibrary]::BoomboxVizScopeGradient[3].CopyFrom($Yellow)

        [ColorLibrary]::BoomboxVizRadialGradient[0].CopyFrom(([TrueColor]::Blend($Bg, $Blue, 0.65)))
        [ColorLibrary]::BoomboxVizRadialGradient[1].CopyFrom($Blue)
        [ColorLibrary]::BoomboxVizRadialGradient[2].CopyFrom($Cyan)
        [ColorLibrary]::BoomboxVizRadialGradient[3].CopyFrom($Mint)
        [ColorLibrary]::BoomboxVizRadialGradient[4].CopyFrom($Yellow)
        [ColorLibrary]::BoomboxVizRadialGradient[5].CopyFrom($Orange)
        [ColorLibrary]::BoomboxVizRadialGradient[6].CopyFrom($Magenta)
        [ColorLibrary]::BoomboxVizRadialGradient[7].CopyFrom($Fg)

        [ColorLibrary]::BoomboxVizWaterfallGradient[0].CopyFrom($Bg)
        [ColorLibrary]::BoomboxVizWaterfallGradient[1].CopyFrom(([TrueColor]::Blend($Bg, $Blue, 0.35)))
        [ColorLibrary]::BoomboxVizWaterfallGradient[2].CopyFrom(([TrueColor]::Blend($Bg, $Blue, 0.68)))
        [ColorLibrary]::BoomboxVizWaterfallGradient[3].CopyFrom($Blue)
        [ColorLibrary]::BoomboxVizWaterfallGradient[4].CopyFrom($Cyan)
        [ColorLibrary]::BoomboxVizWaterfallGradient[5].CopyFrom($Mint)
        [ColorLibrary]::BoomboxVizWaterfallGradient[6].CopyFrom($Yellow)
        [ColorLibrary]::BoomboxVizWaterfallGradient[7].CopyFrom($Orange)
        [ColorLibrary]::BoomboxVizWaterfallGradient[8].CopyFrom($Red)

        [TrueColor]$XmasDarkFoliage   = ($IsDarkTheme -EQ $true) ? [TrueColor]::Blend([ColorLibrary]::ForestGreen, $Bg, 0.25) : [ColorLibrary]::DarkGreen
        [TrueColor]$XmasMidFoliage    = [TrueColor]::Blend([ColorLibrary]::ForestGreen, $Green, 0.45)
        [TrueColor]$XmasBrightFoliage = ($IsDarkTheme -EQ $true) ? [TrueColor]::Blend([ColorLibrary]::ForestGreen, [ColorLibrary]::AppleGreenLight, 0.65) : [ColorLibrary]::SeaGreen
        [TrueColor]$XmasStarGold      = ($IsDarkTheme -EQ $true) ? [ColorLibrary]::Gold : [ColorLibrary]::DarkGoldenrod
        [TrueColor]$XmasStarHighlight = ($IsDarkTheme -EQ $true) ? [ColorLibrary]::LightGoldenrodYellow : [ColorLibrary]::Gold
        [TrueColor]$XmasSnowPrimary   = ($IsDarkTheme -EQ $true) ? [ColorLibrary]::White : [TrueColor]::Blend($Blue, $Cyan, 0.45)
        [TrueColor]$XmasSnowSecondary = ($IsDarkTheme -EQ $true) ? [ColorLibrary]::LightSkyBlue : [ColorLibrary]::SteelBlue
        [TrueColor]$XmasWarmLight     = ($IsDarkTheme -EQ $true) ? [ColorLibrary]::Ivory : $Orange

        [ColorLibrary]::BoomboxVizChristmasPalette[0].CopyFrom($XmasDarkFoliage)
        [ColorLibrary]::BoomboxVizChristmasPalette[1].CopyFrom($XmasMidFoliage)
        [ColorLibrary]::BoomboxVizChristmasPalette[2].CopyFrom($XmasBrightFoliage)
        [ColorLibrary]::BoomboxVizChristmasPalette[3].CopyFrom([ColorLibrary]::SaddleBrown)
        [ColorLibrary]::BoomboxVizChristmasPalette[4].CopyFrom($XmasStarGold)
        [ColorLibrary]::BoomboxVizChristmasPalette[5].CopyFrom($XmasStarHighlight)
        [ColorLibrary]::BoomboxVizChristmasPalette[6].CopyFrom($XmasSnowPrimary)
        [ColorLibrary]::BoomboxVizChristmasPalette[7].CopyFrom($XmasSnowSecondary)
        [ColorLibrary]::BoomboxVizChristmasPalette[8].CopyFrom($Red)
        [ColorLibrary]::BoomboxVizChristmasPalette[9].CopyFrom($Yellow)
        [ColorLibrary]::BoomboxVizChristmasPalette[10].CopyFrom($Blue)
        [ColorLibrary]::BoomboxVizChristmasPalette[11].CopyFrom($Cyan)
        [ColorLibrary]::BoomboxVizChristmasPalette[12].CopyFrom($Magenta)
        [ColorLibrary]::BoomboxVizChristmasPalette[13].CopyFrom($XmasWarmLight)

        # WINTER CABIN SCENE KEEPS RICH NIGHT-SKY & WARM-LAMP CONTRAST ACROSS THEMES
        [ColorLibrary]::BoomboxVizCabinPalette[0].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::MidnightBlue, 0.45)))
        [ColorLibrary]::BoomboxVizCabinPalette[1].CopyFrom([ColorLibrary]::MidnightBlue)
        [ColorLibrary]::BoomboxVizCabinPalette[2].CopyFrom([ColorLibrary]::Ivory)
        [ColorLibrary]::BoomboxVizCabinPalette[3].CopyFrom([ColorLibrary]::PaleGoldenrod)
        [ColorLibrary]::BoomboxVizCabinPalette[4].CopyFrom([ColorLibrary]::SteelBlue)
        [ColorLibrary]::BoomboxVizCabinPalette[5].CopyFrom([ColorLibrary]::AliceBlue)
        [ColorLibrary]::BoomboxVizCabinPalette[6].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::DarkGreen, 0.45)))
        [ColorLibrary]::BoomboxVizCabinPalette[7].CopyFrom(([TrueColor]::Blend([ColorLibrary]::DarkGreen, [ColorLibrary]::ForestGreen, 0.50)))
        [ColorLibrary]::BoomboxVizCabinPalette[8].CopyFrom([ColorLibrary]::Snow)
        [ColorLibrary]::BoomboxVizCabinPalette[9].CopyFrom([ColorLibrary]::LightSteelBlue)
        [ColorLibrary]::BoomboxVizCabinPalette[10].CopyFrom([ColorLibrary]::SaddleBrown)
        [ColorLibrary]::BoomboxVizCabinPalette[11].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::SaddleBrown, 0.55)))
        [ColorLibrary]::BoomboxVizCabinPalette[12].CopyFrom([ColorLibrary]::AppleYellowLight)
        [ColorLibrary]::BoomboxVizCabinPalette[13].CopyFrom([ColorLibrary]::AppleOrangeLight)

        # COZY FIREPLACE SCENE KEEPS WARM HEARTH & STONE CONTRAST ACROSS THEMES
        [ColorLibrary]::BoomboxVizFireplacePalette[0].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::DimGrey, 0.55)))
        [ColorLibrary]::BoomboxVizFireplacePalette[1].CopyFrom([ColorLibrary]::DimGrey)
        [ColorLibrary]::BoomboxVizFireplacePalette[2].CopyFrom([ColorLibrary]::SlateGrey)
        [ColorLibrary]::BoomboxVizFireplacePalette[3].CopyFrom([ColorLibrary]::SaddleBrown)
        [ColorLibrary]::BoomboxVizFireplacePalette[4].CopyFrom([ColorLibrary]::Peru)
        [ColorLibrary]::BoomboxVizFireplacePalette[5].CopyFrom([ColorLibrary]::Black)
        [ColorLibrary]::BoomboxVizFireplacePalette[6].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::SaddleBrown, 0.55)))
        [ColorLibrary]::BoomboxVizFireplacePalette[7].CopyFrom([ColorLibrary]::DarkRed)
        [ColorLibrary]::BoomboxVizFireplacePalette[8].CopyFrom([ColorLibrary]::OrangeRed)
        [ColorLibrary]::BoomboxVizFireplacePalette[9].CopyFrom([ColorLibrary]::AppleOrangeLight)
        [ColorLibrary]::BoomboxVizFireplacePalette[10].CopyFrom([ColorLibrary]::Gold)
        [ColorLibrary]::BoomboxVizFireplacePalette[11].CopyFrom([ColorLibrary]::LightGoldenrodYellow)
        [ColorLibrary]::BoomboxVizFireplacePalette[12].CopyFrom([ColorLibrary]::ForestGreen)
        [ColorLibrary]::BoomboxVizFireplacePalette[13].CopyFrom([ColorLibrary]::Crimson)

        # RUDOLPH PORTRAIT WITH THEME-AWARE BACKGROUND SNOW CONTRAST
        [TrueColor]$RudolphSnowClr = ($IsDarkTheme -EQ $true) ? [ColorLibrary]::White : [TrueColor]::Blend($Blue, $Cyan, 0.45)

        [ColorLibrary]::BoomboxVizRudolphPalette[0].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::SaddleBrown, 0.45)))
        [ColorLibrary]::BoomboxVizRudolphPalette[1].CopyFrom([ColorLibrary]::Peru)
        [ColorLibrary]::BoomboxVizRudolphPalette[2].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::SaddleBrown, 0.35)))
        [ColorLibrary]::BoomboxVizRudolphPalette[3].CopyFrom([ColorLibrary]::Sienna)
        [ColorLibrary]::BoomboxVizRudolphPalette[4].CopyFrom([ColorLibrary]::BurlyWood)
        [ColorLibrary]::BoomboxVizRudolphPalette[5].CopyFrom([ColorLibrary]::Wheat)
        [ColorLibrary]::BoomboxVizRudolphPalette[6].CopyFrom([ColorLibrary]::Black)
        [ColorLibrary]::BoomboxVizRudolphPalette[7].CopyFrom([ColorLibrary]::AppleRedLight)
        [ColorLibrary]::BoomboxVizRudolphPalette[8].CopyFrom([ColorLibrary]::MistyRose)
        [ColorLibrary]::BoomboxVizRudolphPalette[9].CopyFrom([ColorLibrary]::DeepPink)
        [ColorLibrary]::BoomboxVizRudolphPalette[10].CopyFrom([ColorLibrary]::FireBrick)
        [ColorLibrary]::BoomboxVizRudolphPalette[11].CopyFrom($RudolphSnowClr)
        [ColorLibrary]::BoomboxVizRudolphPalette[12].CopyFrom([ColorLibrary]::ForestGreen)

        # SANTA'S SLEIGH MOONLIT SKY & SILHOUETTES
        [ColorLibrary]::BoomboxVizSleighPalette[0].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::MidnightBlue, 0.35)))
        [ColorLibrary]::BoomboxVizSleighPalette[1].CopyFrom([ColorLibrary]::MidnightBlue)
        [ColorLibrary]::BoomboxVizSleighPalette[2].CopyFrom([ColorLibrary]::DarkSlateBlue)
        [ColorLibrary]::BoomboxVizSleighPalette[3].CopyFrom([ColorLibrary]::Ivory)
        [ColorLibrary]::BoomboxVizSleighPalette[4].CopyFrom([ColorLibrary]::LightSteelBlue)
        [ColorLibrary]::BoomboxVizSleighPalette[5].CopyFrom([ColorLibrary]::Black)
        [ColorLibrary]::BoomboxVizSleighPalette[6].CopyFrom([ColorLibrary]::SteelBlue)
        [ColorLibrary]::BoomboxVizSleighPalette[7].CopyFrom([ColorLibrary]::AliceBlue)
        [ColorLibrary]::BoomboxVizSleighPalette[8].CopyFrom([ColorLibrary]::Gold)
        [ColorLibrary]::BoomboxVizSleighPalette[9].CopyFrom([ColorLibrary]::LightSkyBlue)
        [ColorLibrary]::BoomboxVizSleighPalette[10].CopyFrom([ColorLibrary]::AppleRedLight)
        [ColorLibrary]::BoomboxVizSleighPalette[11].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::DarkBlue, 0.55)))

        # SPRING MEADOW SKY, HILLS, AND BLOWN FLOWER PETALS
        [TrueColor]$SpringSkyBot = ($IsDarkTheme -EQ $true) ? [ColorLibrary]::SkyBlue : [ColorLibrary]::LightSkyBlue

        [ColorLibrary]::BoomboxVizSpringMeadowPalette[0].CopyFrom([ColorLibrary]::SteelBlue)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[1].CopyFrom($SpringSkyBot)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[2].CopyFrom([ColorLibrary]::LemonChiffon)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[3].CopyFrom([ColorLibrary]::White)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[4].CopyFrom([ColorLibrary]::SeaGreen)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[5].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::ForestGreen, 0.30)))
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[6].CopyFrom([ColorLibrary]::MediumSeaGreen)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[7].CopyFrom([ColorLibrary]::ForestGreen)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[8].CopyFrom([ColorLibrary]::HotPink)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[9].CopyFrom([ColorLibrary]::Gold)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[10].CopyFrom([ColorLibrary]::Plum)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[11].CopyFrom([ColorLibrary]::LightCoral)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[12].CopyFrom([ColorLibrary]::FloralWhite)
        [ColorLibrary]::BoomboxVizSpringMeadowPalette[13].CopyFrom($Yellow)

        # FLOWER GARDEN PICKET FENCE, LUSH BED, AND DANCING HERO BLOOMS
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[0].CopyFrom([ColorLibrary]::DeepSkyBlue)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[1].CopyFrom([ColorLibrary]::Sienna)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[2].CopyFrom([ColorLibrary]::BurlyWood)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[3].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::SaddleBrown, 0.55)))
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[4].CopyFrom([ColorLibrary]::DarkGreen)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[5].CopyFrom([ColorLibrary]::MediumSeaGreen)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[6].CopyFrom([ColorLibrary]::ForestGreen)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[7].CopyFrom([ColorLibrary]::Gold)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[8].CopyFrom([ColorLibrary]::SaddleBrown)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[9].CopyFrom([ColorLibrary]::Crimson)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[10].CopyFrom([ColorLibrary]::HotPink)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[11].CopyFrom([ColorLibrary]::MediumOrchid)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[12].CopyFrom([ColorLibrary]::White)
        [ColorLibrary]::BoomboxVizFlowerGardenPalette[13].CopyFrom([ColorLibrary]::LightGoldenrodYellow)

        # EARLY-SUNSET BEACH VOLLEYBALL SILHOUETTES & HORIZON
        [ColorLibrary]::BoomboxVizVolleyballPalette[0].CopyFrom([ColorLibrary]::MidnightBlue)
        [ColorLibrary]::BoomboxVizVolleyballPalette[1].CopyFrom([ColorLibrary]::IndianRed)
        [ColorLibrary]::BoomboxVizVolleyballPalette[2].CopyFrom([ColorLibrary]::SandyBrown)
        [ColorLibrary]::BoomboxVizVolleyballPalette[3].CopyFrom([ColorLibrary]::LemonChiffon)
        [ColorLibrary]::BoomboxVizVolleyballPalette[4].CopyFrom([ColorLibrary]::DarkOrange)
        [ColorLibrary]::BoomboxVizVolleyballPalette[5].CopyFrom([ColorLibrary]::DarkSlateBlue)
        [ColorLibrary]::BoomboxVizVolleyballPalette[6].CopyFrom([ColorLibrary]::PeachPuff)
        [ColorLibrary]::BoomboxVizVolleyballPalette[7].CopyFrom([ColorLibrary]::Peru)
        [ColorLibrary]::BoomboxVizVolleyballPalette[8].CopyFrom([ColorLibrary]::BurlyWood)
        [ColorLibrary]::BoomboxVizVolleyballPalette[9].CopyFrom([ColorLibrary]::Black)
        [ColorLibrary]::BoomboxVizVolleyballPalette[10].CopyFrom([ColorLibrary]::Coral)
        [ColorLibrary]::BoomboxVizVolleyballPalette[11].CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::BoomboxVizVolleyballPalette[12].CopyFrom([ColorLibrary]::OldLace)
        [ColorLibrary]::BoomboxVizVolleyballPalette[13].CopyFrom([ColorLibrary]::Ivory)

        # TOP-DOWN OCEAN WAVES & BLUE-AND-YELLOW BEACH SANDAL
        [ColorLibrary]::BoomboxVizOceanWavesPalette[0].CopyFrom([ColorLibrary]::Wheat)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[1].CopyFrom([ColorLibrary]::Tan)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[2].CopyFrom([ColorLibrary]::Peru)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[3].CopyFrom([ColorLibrary]::Navy)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[4].CopyFrom([ColorLibrary]::Teal)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[5].CopyFrom([ColorLibrary]::Turquoise)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[6].CopyFrom([ColorLibrary]::Azure)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[7].CopyFrom([ColorLibrary]::PaleTurquoise)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[8].CopyFrom([ColorLibrary]::Gold)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[9].CopyFrom([ColorLibrary]::DarkGoldenrod)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[10].CopyFrom([ColorLibrary]::RoyalBlue)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[11].CopyFrom([ColorLibrary]::DeepSkyBlue)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[12].CopyFrom([ColorLibrary]::LightSalmon)
        [ColorLibrary]::BoomboxVizOceanWavesPalette[13].CopyFrom([ColorLibrary]::White)

        # AUTUMN FOREST PATHWAY WITH FALLING LEAVES
        [ColorLibrary]::BoomboxVizAutumnPathPalette[0].CopyFrom([ColorLibrary]::SlateGrey)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[1].CopyFrom([ColorLibrary]::Moccasin)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[2].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::SaddleBrown, 0.50)))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[3].CopyFrom([ColorLibrary]::SaddleBrown)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[4].CopyFrom([ColorLibrary]::Peru)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[5].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::Sienna, 0.45)))
        [ColorLibrary]::BoomboxVizAutumnPathPalette[6].CopyFrom([ColorLibrary]::FireBrick)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[7].CopyFrom([ColorLibrary]::OrangeRed)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[8].CopyFrom([ColorLibrary]::DarkOrange)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[9].CopyFrom([ColorLibrary]::Gold)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[10].CopyFrom([ColorLibrary]::Brown)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[11].CopyFrom([ColorLibrary]::DarkOliveGreen)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[12].CopyFrom([ColorLibrary]::Orange)
        [ColorLibrary]::BoomboxVizAutumnPathPalette[13].CopyFrom([ColorLibrary]::PapayaWhip)

        # LATE-AFTERNOON SUBURBAN STREET BIKE SILHOUETTES & LEAVES
        [ColorLibrary]::BoomboxVizAutumnBikePalette[0].CopyFrom([ColorLibrary]::SteelBlue)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[1].CopyFrom([ColorLibrary]::Goldenrod)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[2].CopyFrom([ColorLibrary]::Tomato)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[3].CopyFrom([ColorLibrary]::LightGoldenrodYellow)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[4].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::DarkSlateGrey, 0.45)))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[5].CopyFrom([ColorLibrary]::DarkSlateGrey)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[6].CopyFrom([ColorLibrary]::Gold)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[7].CopyFrom(([TrueColor]::Blend([ColorLibrary]::Black, [ColorLibrary]::DimGrey, 0.55)))
        [ColorLibrary]::BoomboxVizAutumnBikePalette[8].CopyFrom([ColorLibrary]::Khaki)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[9].CopyFrom([ColorLibrary]::DimGrey)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[10].CopyFrom([ColorLibrary]::Black)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[11].CopyFrom([ColorLibrary]::Orange)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[12].CopyFrom([ColorLibrary]::Crimson)
        [ColorLibrary]::BoomboxVizAutumnBikePalette[13].CopyFrom([ColorLibrary]::DarkOrange)
    }

    [Void]ApplyTheme(
        [UIThemeDefinition]$Theme,
        [Boolean]$Persist
    ) {
        If($null -EQ $Theme) {
            Return
        }

        $this.ApplyPaletteToColorLibrary($Theme)

        $this.ActiveTheme           = $Theme
        $this.ActiveThemeName       = $Theme.Name
        $this.ActiveCustomThemePath = ($Theme.IsCustom -EQ $true) ? $Theme.SourceFilePath : ''

        If($Persist -EQ $true) {
            $null = $this.Save()
        }

        If($null -NE $this.OnThemeChanged) {
            $this.OnThemeChanged.Invoke($this)
        }
    }

    [Boolean]ApplyThemeByNameOrPath(
        [String]$NameOrPath,
        [Boolean]$Persist
    ) {
        $this.LastError = ''

        If(($null -EQ $NameOrPath) -OR ($NameOrPath.Trim().Length -EQ 0)) {
            $this.LastError = 'Theme name or path cannot be empty.'

            Return $false
        }

        [String]$Trimmed                  = $NameOrPath.Trim()
        [UIThemeDefinition]$BuiltInMatch = $this.FindBuiltInTheme($Trimmed)

        If($null -NE $BuiltInMatch) {
            $this.ApplyTheme($BuiltInMatch, $Persist)

            Return $true
        }

        [String]$ResolvedFile = $Trimmed

        If([Path]::IsPathRooted($ResolvedFile) -EQ $false) {
            $ResolvedFile = [Path]::Combine((Get-Location).Path, $ResolvedFile)
        }

        If(([File]::Exists($ResolvedFile) -EQ $true) -OR ($Trimmed.EndsWith('.json', [StringComparison]::OrdinalIgnoreCase) -EQ $true)) {
            [UIThemeDefinition]$CustomDef = $this.LoadThemeFromFile($Trimmed)

            If($null -NE $CustomDef) {
                $this.ApplyTheme($CustomDef, $Persist)

                Return $true
            }

            Return $false
        }

        $this.LastError = "Theme '$($Trimmed)' not found. Falling back to '$($this.ActiveThemeName)'."

        Return $false
    }

    [Void]Load() {
        $this.LastError = ''

        [UIThemeDefinition]$DefaultDef = $this.FindBuiltInTheme([UIThemeService]::DefaultThemeName)

        If($this.ConfigService.IsLoaded -EQ $false) {
            $this.ConfigService.Load()
        }

        If($this.ConfigService.LastError.Length -GT 0) {
            $this.LastError = $this.ConfigService.LastError
        }

        [String]$SavedCustomPath = $this.ConfigService.ThemeCustomThemePath
        [String]$SavedThemeName  = $this.ConfigService.ThemeActiveTheme

        If(($SavedCustomPath.Length -GT 0) -AND ([File]::Exists($SavedCustomPath) -EQ $true)) {
            [UIThemeDefinition]$CustomDef = $this.LoadThemeFromFile($SavedCustomPath)

            If($null -NE $CustomDef) {
                $this.ApplyTheme($CustomDef, $false)

                Return
            }
        }

        If($SavedThemeName.Length -GT 0) {
            [UIThemeDefinition]$BuiltInDef = $this.FindBuiltInTheme($SavedThemeName)

            If($null -NE $BuiltInDef) {
                $this.ApplyTheme($BuiltInDef, $false)

                Return
            }
        }

        If($null -NE $DefaultDef) {
            $this.ApplyTheme($DefaultDef, $false)
        }
    }

    [Boolean]Save() {
        $this.ConfigService.SetThemeSection($this.ActiveThemeName, $this.ActiveCustomThemePath)

        [Boolean]$Saved = $this.ConfigService.Save()

        If($Saved -EQ $false) {
            $this.LastError = $this.ConfigService.LastError
        }

        Return $Saved
    }
}
