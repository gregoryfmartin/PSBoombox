using namespace System
using namespace System.Collections
using namespace System.Collections.Generic
using namespace System.Collections.Specialized
using namespace System.IO
using namespace System.Text

Set-StrictMode -Version Latest





###############################################################################
#
# PB CONFIG SERVICE
#
# CENTRALIZED JSON CONFIGURATION MANAGER FOR CONFIG.JSON (UNDER %APPDATA%\
# PSBOOMBOX ON WINDOWS OR ~/.CONFIG/PSBOOMBOX ON LINUX AND MACOS) WITH
# GROUPED SECTIONS, AUTO-CREATION, LEGACY MIGRATION, AND MALFORMED FALLBACK.
#
###############################################################################

Class PBConfigService {
    Static [Int]$SchemaVersion                           = 1
    Static [String]$ConfigFileName                       = 'config.json'
    Static [String]$ConfigDirectoryOverride              = ''
    Static [String]$DefaultPodcastDownloadDirectoryOverride = ''
    Static [Int]$DefaultPodcastRetentionDays             = 7
    Static [Int]$MinPodcastRetentionDays                 = 0
    Static [Int]$MaxPodcastRetentionDays                 = 99
    Static [Int]$DefaultRadioPort                        = 8000
    Static [Int]$MinRadioPort                            = 1024
    Static [Int]$MaxRadioPort                            = 65535
    Static [Int]$DefaultRadioBitrateKbps                 = 128
    Static [Int[]]$AllowedRadioBitrates                  = @(96, 128, 192)
    Static [Int]$DefaultRadioMaxListeners                = 5
    Static [Int]$MinRadioMaxListeners                    = 1
    Static [Int]$MaxRadioMaxListeners                    = 50
    Static [String]$DefaultRadioMountPath                = '/stream'
    Static [String]$DefaultRadioStationName              = 'PSBoombox Radio'

    [String]$ConfigDirectory
    [String]$ConfigFilePath
    [Boolean]$IsLoaded
    [Boolean]$DidMigrateLegacyFiles
    [String]$LastError
    [String]$ThemeActiveTheme
    [String]$ThemeCustomThemePath
    [Boolean]$EqualizerEnabled
    [String]$EqualizerActivePreset
    [Int]$EqualizerPreampDb
    [Int[]]$EqualizerBands
    [List[Hashtable]]$EqualizerUserPresets
    [Boolean]$RadioEqualizerEnabled
    [String]$RadioEqualizerActivePreset
    [Int]$RadioEqualizerPreampDb
    [Int[]]$RadioEqualizerBands
    [List[Hashtable]]$RadioEqualizerUserPresets
    [Boolean]$GeneralPromptToQuit
    [Boolean]$GeneralShowDotfiles
    [Boolean]$BurntToastEnabled
    [String]$PodcastDownloadDirectory
    [Boolean]$PodcastRefreshOnStartup
    [Int]$PodcastCompletedRetentionDays
    [Boolean]$RadioAllowLanConnections
    [Int]$RadioPort
    [Int]$RadioBitrateKbps
    [Int]$RadioMaxListeners
    [String]$RadioMountPath
    [String]$RadioStationName
    [Boolean]$RadioEnableWebPlayer
    [Boolean]$VisualizersEnableSpring
    [Boolean]$VisualizersEnableSummer
    [Boolean]$VisualizersEnableFall
    [Boolean]$VisualizersEnableChristmas

    PBConfigService() {
        $this.Initialize('')
    }

    PBConfigService(
        [String]$ConfigDirectory
    ) {
        $this.Initialize($ConfigDirectory)
    }

    [Void]Initialize(
        [String]$ConfigDirectory
    ) {
        [String]$TargetDir = $ConfigDirectory

        If(($null -EQ $TargetDir) -OR ($TargetDir.Trim().Length -EQ 0)) {
            $TargetDir = [PBConfigService]::ConfigDirectoryOverride
        }

        If(($null -EQ $TargetDir) -OR ($TargetDir.Trim().Length -EQ 0)) {
            [String]$AppDataRoot = [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
            $TargetDir           = [Path]::Combine($AppDataRoot, 'PSBoombox')
        }

        $this.ConfigDirectory       = [Path]::GetFullPath($TargetDir)
        $this.ConfigFilePath        = [Path]::Combine($this.ConfigDirectory, [PBConfigService]::ConfigFileName)
        $this.IsLoaded              = $false
        $this.DidMigrateLegacyFiles = $false
        $this.LastError             = ''

        $this.ResetDefaults()
    }

    [Void]ResetDefaults() {
        $this.ThemeActiveTheme              = 'PSBoombox Default'
        $this.ThemeCustomThemePath          = ''
        $this.EqualizerEnabled              = $false
        $this.EqualizerActivePreset         = 'Flat'
        $this.EqualizerPreampDb             = 0
        $this.EqualizerBands                = [Int[]]@(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        $this.EqualizerUserPresets          = [List[Hashtable]]::new()
        $this.RadioEqualizerEnabled         = $false
        $this.RadioEqualizerActivePreset    = 'Flat'
        $this.RadioEqualizerPreampDb        = 0
        $this.RadioEqualizerBands           = [Int[]]@(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        $this.RadioEqualizerUserPresets     = [List[Hashtable]]::new()
        $this.GeneralPromptToQuit           = $true
        $this.GeneralShowDotfiles           = $false
        $this.BurntToastEnabled             = $false
        $this.PodcastDownloadDirectory      = ''
        $this.PodcastRefreshOnStartup       = $false
        $this.PodcastCompletedRetentionDays = [PBConfigService]::DefaultPodcastRetentionDays
        $this.RadioAllowLanConnections      = $false
        $this.RadioPort                     = [PBConfigService]::DefaultRadioPort
        $this.RadioBitrateKbps              = [PBConfigService]::DefaultRadioBitrateKbps
        $this.RadioMaxListeners             = [PBConfigService]::DefaultRadioMaxListeners
        $this.RadioMountPath                = [PBConfigService]::DefaultRadioMountPath
        $this.RadioStationName              = [PBConfigService]::DefaultRadioStationName
        $this.RadioEnableWebPlayer          = $true
        $this.VisualizersEnableSpring       = $false
        $this.VisualizersEnableSummer       = $false
        $this.VisualizersEnableFall         = $false
        $this.VisualizersEnableChristmas    = $false
    }

    [String]GetDefaultPodcastDownloadDirectory() {
        [String]$Override = [PBConfigService]::DefaultPodcastDownloadDirectoryOverride

        If(($null -NE $Override) -AND ($Override.Trim().Length -GT 0)) {
            Return [Path]::GetFullPath($Override.Trim())
        }

        [String]$UserProfileRoot = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)

        If(($null -EQ $UserProfileRoot) -OR ($UserProfileRoot.Trim().Length -EQ 0)) {
            $UserProfileRoot = $this.ConfigDirectory
        }

        Return [Path]::GetFullPath([Path]::Combine($UserProfileRoot, 'Music', 'PSBoombox', 'Podcasts'))
    }

    [String]GetResolvedPodcastDownloadDirectory() {
        If(($null -NE $this.PodcastDownloadDirectory) -AND ($this.PodcastDownloadDirectory.Trim().Length -GT 0)) {
            Return $this.PodcastDownloadDirectory.Trim()
        }

        Return $this.GetDefaultPodcastDownloadDirectory()
    }

    Static [Boolean]IsNumericValue(
        [Object]$Value
    ) {
        Return (($Value -IS [Int]) -OR ($Value -IS [Int64]) -OR ($Value -IS [Double]) -OR ($Value -IS [Decimal]))
    }

    Static [Boolean]IsHelpHotkey(
        [ConsoleKeyInfo]$KeyInfo
    ) {
        Return (($KeyInfo.Key -EQ [ConsoleKey]::D1) -AND ($KeyInfo.Modifiers -EQ [ConsoleModifiers]::None))
    }

    Static [Boolean]IsModeCycleHotkey(
        [ConsoleKeyInfo]$KeyInfo
    ) {
        Return (($KeyInfo.Key -EQ [ConsoleKey]::D2) -AND ($KeyInfo.Modifiers -EQ [ConsoleModifiers]::None))
    }

    Static [Boolean]IsOptionsHotkey(
        [ConsoleKeyInfo]$KeyInfo
    ) {
        Return (($KeyInfo.Key -EQ [ConsoleKey]::D3) -AND ($KeyInfo.Modifiers -EQ [ConsoleModifiers]::None))
    }

    [Void]ApplyThemeObject(
        [Object]$ThemeObj
    ) {
        If($null -EQ $ThemeObj) {
            Return
        }

        Try {
            If(($null -NE $ThemeObj.PSObject.Properties['ActiveTheme']) -AND ($ThemeObj.ActiveTheme -IS [String])) {
                [String]$SavedTheme = ([String]$ThemeObj.ActiveTheme).Trim()

                If($SavedTheme.Length -GT 0) {
                    $this.ThemeActiveTheme = $SavedTheme
                }
            }
        } Catch {
            # KEEP DEFAULT ACTIVE THEME ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $ThemeObj.PSObject.Properties['CustomThemePath']) -AND ($ThemeObj.CustomThemePath -IS [String])) {
                $this.ThemeCustomThemePath = ([String]$ThemeObj.CustomThemePath).Trim()
            }
        } Catch {
            # KEEP DEFAULT CUSTOM THEME PATH ON MALFORMED VALUE
        }
    }

    [Void]ApplyEqualizerObject(
        [Object]$EqObj
    ) {
        If($null -EQ $EqObj) {
            Return
        }

        Try {
            If(($null -NE $EqObj.PSObject.Properties['Enabled']) -AND ($EqObj.Enabled -IS [Boolean])) {
                $this.EqualizerEnabled = [Boolean]$EqObj.Enabled
            }
        } Catch {
            # KEEP DEFAULT EQUALIZER ENABLED ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $EqObj.PSObject.Properties['ActivePreset']) -AND ($EqObj.ActivePreset -IS [String])) {
                [String]$SavedPreset = ([String]$EqObj.ActivePreset).Trim()

                If($SavedPreset.Length -GT 0) {
                    $this.EqualizerActivePreset = $SavedPreset
                }
            }
        } Catch {
            # KEEP DEFAULT EQUALIZER PRESET ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $EqObj.PSObject.Properties['PreampDb']) -AND ([PBConfigService]::IsNumericValue($EqObj.PreampDb) -EQ $true)) {
                $this.EqualizerPreampDb = [Math]::Clamp([Int]$EqObj.PreampDb, -12, 12)
            }
        } Catch {
            # KEEP DEFAULT PREAMP ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $EqObj.PSObject.Properties['Bands']) -AND ($null -NE $EqObj.Bands) -AND ($EqObj.Bands -IS [IList])) {
                [Int[]]$LoadedBands = [Int[]]@(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

                For([Int]$Idx = 0; $Idx -LT 10; $Idx++) {
                    If($Idx -LT $EqObj.Bands.Count) {
                        [Object]$BandRaw = $EqObj.Bands[$Idx]

                        If([PBConfigService]::IsNumericValue($BandRaw) -EQ $true) {
                            $LoadedBands[$Idx] = [Math]::Clamp([Int]$BandRaw, -12, 12)
                        }
                    }
                }

                $this.EqualizerBands = $LoadedBands
            }
        } Catch {
            # KEEP DEFAULT BANDS ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $EqObj.PSObject.Properties['UserPresets']) -AND ($null -NE $EqObj.UserPresets) -AND ($EqObj.UserPresets -IS [IList])) {
                [List[Hashtable]]$ParsedUsers = [List[Hashtable]]::new()

                Foreach($RawUser in $EqObj.UserPresets) {
                    If(($null -EQ $RawUser) -OR ($null -EQ $RawUser.PSObject.Properties['Name']) -OR (-NOT ($RawUser.Name -IS [String]))) {
                        Continue
                    }

                    [String]$UserName = ([String]$RawUser.Name).Trim()

                    If($UserName.Length -EQ 0) {
                        Continue
                    }

                    [Int]$UserPre = 0

                    If(($null -NE $RawUser.PSObject.Properties['PreampDb']) -AND ([PBConfigService]::IsNumericValue($RawUser.PreampDb) -EQ $true)) {
                        $UserPre = [Math]::Clamp([Int]$RawUser.PreampDb, -12, 12)
                    }

                    [Int[]]$UserBands = [Int[]]@(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

                    If(($null -NE $RawUser.PSObject.Properties['Bands']) -AND ($null -NE $RawUser.Bands) -AND ($RawUser.Bands -IS [IList])) {
                        For([Int]$BIdx = 0; $BIdx -LT 10; $BIdx++) {
                            If($BIdx -LT $RawUser.Bands.Count) {
                                [Object]$UserBandRaw = $RawUser.Bands[$BIdx]

                                If([PBConfigService]::IsNumericValue($UserBandRaw) -EQ $true) {
                                    $UserBands[$BIdx] = [Math]::Clamp([Int]$UserBandRaw, -12, 12)
                                }
                            }
                        }
                    }

                    $ParsedUsers.Add(@{
                        Name     = $UserName
                        PreampDb = $UserPre
                        Bands    = $UserBands
                    })
                }

                $this.EqualizerUserPresets = $ParsedUsers
            }
        } Catch {
            # KEEP DEFAULT USER PRESETS ON MALFORMED VALUE
        }
    }

    [Void]ApplyGeneralObject(
        [Object]$GeneralObj
    ) {
        If($null -EQ $GeneralObj) {
            Return
        }

        Try {
            If(($null -NE $GeneralObj.PSObject.Properties['PromptToQuit']) -AND ($GeneralObj.PromptToQuit -IS [Boolean])) {
                $this.GeneralPromptToQuit = [Boolean]$GeneralObj.PromptToQuit
            }
        } Catch {
            # KEEP DEFAULT PROMPT TO QUIT ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $GeneralObj.PSObject.Properties['ShowDotfiles']) -AND ($GeneralObj.ShowDotfiles -IS [Boolean])) {
                $this.GeneralShowDotfiles = [Boolean]$GeneralObj.ShowDotfiles
            }
        } Catch {
            # KEEP DEFAULT SHOW DOTFILES ON MALFORMED VALUE
        }
    }

    [Void]ApplyVisualizersObject(
        [Object]$VizObj
    ) {
        If($null -EQ $VizObj) {
            Return
        }

        Try {
            If(($null -NE $VizObj.PSObject.Properties['EnableSpring']) -AND ($VizObj.EnableSpring -IS [Boolean])) {
                $this.VisualizersEnableSpring = [Boolean]$VizObj.EnableSpring
            }
        } Catch {
            # KEEP DEFAULT SPRING VISUALIZER ENABLED ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $VizObj.PSObject.Properties['EnableSummer']) -AND ($VizObj.EnableSummer -IS [Boolean])) {
                $this.VisualizersEnableSummer = [Boolean]$VizObj.EnableSummer
            }
        } Catch {
            # KEEP DEFAULT SUMMER VISUALIZER ENABLED ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $VizObj.PSObject.Properties['EnableFall']) -AND ($VizObj.EnableFall -IS [Boolean])) {
                $this.VisualizersEnableFall = [Boolean]$VizObj.EnableFall
            }
        } Catch {
            # KEEP DEFAULT FALL VISUALIZER ENABLED ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $VizObj.PSObject.Properties['EnableChristmas']) -AND ($VizObj.EnableChristmas -IS [Boolean])) {
                $this.VisualizersEnableChristmas = [Boolean]$VizObj.EnableChristmas
            }
        } Catch {
            # KEEP DEFAULT CHRISTMAS VISUALIZER ENABLED ON MALFORMED VALUE
        }
    }

    [Void]ApplyNotificationsObject(
        [Object]$NotifObj
    ) {
        If($null -EQ $NotifObj) {
            Return
        }

        Try {
            If(($null -NE $NotifObj.PSObject.Properties['BurntToastEnabled']) -AND ($NotifObj.BurntToastEnabled -IS [Boolean])) {
                $this.BurntToastEnabled = [Boolean]$NotifObj.BurntToastEnabled
            }
        } Catch {
            # KEEP DEFAULT NOTIFICATION ENABLED ON MALFORMED VALUE
        }
    }

    [Void]ApplyPodcastsObject(
        [Object]$PodsObj
    ) {
        If($null -EQ $PodsObj) {
            Return
        }

        Try {
            If(($null -NE $PodsObj.PSObject.Properties['DownloadDirectory']) -AND ($PodsObj.DownloadDirectory -IS [String])) {
                $this.PodcastDownloadDirectory = ([String]$PodsObj.DownloadDirectory).Trim()
            }
        } Catch {
            # KEEP DEFAULT PODCAST DOWNLOAD DIRECTORY ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $PodsObj.PSObject.Properties['RefreshOnStartup']) -AND ($PodsObj.RefreshOnStartup -IS [Boolean])) {
                $this.PodcastRefreshOnStartup = [Boolean]$PodsObj.RefreshOnStartup
            }
        } Catch {
            # KEEP DEFAULT REFRESH ON STARTUP ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $PodsObj.PSObject.Properties['CompletedRetentionDays']) -AND ([PBConfigService]::IsNumericValue($PodsObj.CompletedRetentionDays) -EQ $true)) {
                $this.PodcastCompletedRetentionDays = [Math]::Clamp(
                    [Int]$PodsObj.CompletedRetentionDays,
                    [PBConfigService]::MinPodcastRetentionDays,
                    [PBConfigService]::MaxPodcastRetentionDays
                )
            }
        } Catch {
            # KEEP DEFAULT RETENTION DAYS ON MALFORMED VALUE
        }
    }

    Static [String]NormalizeRadioMountPath(
        [String]$RawMount
    ) {
        If(($null -EQ $RawMount) -OR ($RawMount.Trim().Length -EQ 0)) {
            Return [PBConfigService]::DefaultRadioMountPath
        }

        [String]$Cleaned = $RawMount.Trim()
        [Int]$QueryIdx   = $Cleaned.IndexOf('?')

        If($QueryIdx -GE 0) {
            $Cleaned = $Cleaned.Substring(0, $QueryIdx)
        }

        [Int]$FragIdx = $Cleaned.IndexOf('#')

        If($FragIdx -GE 0) {
            $Cleaned = $Cleaned.Substring(0, $FragIdx)
        }

        $Cleaned = [Regex]::Replace($Cleaned, '\s+', '')

        While($Cleaned.StartsWith('/') -EQ $true) {
            $Cleaned = $Cleaned.Substring(1)
        }

        If($Cleaned.Length -EQ 0) {
            Return [PBConfigService]::DefaultRadioMountPath
        }

        Return "/$($Cleaned)"
    }

    Static [Int]NormalizeRadioBitrate(
        [Int]$BitrateKbps
    ) {
        If($BitrateKbps -IN [PBConfigService]::AllowedRadioBitrates) {
            Return $BitrateKbps
        }

        Return [PBConfigService]::DefaultRadioBitrateKbps
    }

    [Void]ApplyRadioObject(
        [Object]$RadioObj
    ) {
        If($null -EQ $RadioObj) {
            Return
        }

        Try {
            If(($null -NE $RadioObj.PSObject.Properties['AllowLanConnections']) -AND ($RadioObj.AllowLanConnections -IS [Boolean])) {
                $this.RadioAllowLanConnections = [Boolean]$RadioObj.AllowLanConnections
            }
        } Catch {
            # KEEP DEFAULT ALLOW LAN CONNECTIONS ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $RadioObj.PSObject.Properties['Port']) -AND ([PBConfigService]::IsNumericValue($RadioObj.Port) -EQ $true)) {
                $this.RadioPort = [Math]::Clamp(
                    [Int]$RadioObj.Port,
                    [PBConfigService]::MinRadioPort,
                    [PBConfigService]::MaxRadioPort
                )
            }
        } Catch {
            # KEEP DEFAULT RADIO PORT ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $RadioObj.PSObject.Properties['BitrateKbps']) -AND ([PBConfigService]::IsNumericValue($RadioObj.BitrateKbps) -EQ $true)) {
                $this.RadioBitrateKbps = [PBConfigService]::NormalizeRadioBitrate([Int]$RadioObj.BitrateKbps)
            }
        } Catch {
            # KEEP DEFAULT RADIO BITRATE ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $RadioObj.PSObject.Properties['MaxListeners']) -AND ([PBConfigService]::IsNumericValue($RadioObj.MaxListeners) -EQ $true)) {
                $this.RadioMaxListeners = [Math]::Clamp(
                    [Int]$RadioObj.MaxListeners,
                    [PBConfigService]::MinRadioMaxListeners,
                    [PBConfigService]::MaxRadioMaxListeners
                )
            }
        } Catch {
            # KEEP DEFAULT RADIO MAX LISTENERS ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $RadioObj.PSObject.Properties['MountPath']) -AND ($RadioObj.MountPath -IS [String])) {
                $this.RadioMountPath = [PBConfigService]::NormalizeRadioMountPath([String]$RadioObj.MountPath)
            }
        } Catch {
            # KEEP DEFAULT RADIO MOUNT PATH ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $RadioObj.PSObject.Properties['StationName']) -AND ($RadioObj.StationName -IS [String])) {
                [String]$Station = ([String]$RadioObj.StationName).Trim()

                If($Station.Length -GT 0) {
                    $this.RadioStationName = ($Station.Length -GT 64) ? $Station.Substring(0, 64) : $Station
                }
            }
        } Catch {
            # KEEP DEFAULT RADIO STATION NAME ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $RadioObj.PSObject.Properties['EnableWebPlayer']) -AND ($RadioObj.EnableWebPlayer -IS [Boolean])) {
                $this.RadioEnableWebPlayer = [Boolean]$RadioObj.EnableWebPlayer
            }
        } Catch {
            # KEEP DEFAULT RADIO ENABLE WEB PLAYER ON MALFORMED VALUE
        }
    }

    [Void]ApplyRadioEqualizerObject(
        [Object]$EqObj
    ) {
        If($null -EQ $EqObj) {
            Return
        }

        Try {
            If(($null -NE $EqObj.PSObject.Properties['Enabled']) -AND ($EqObj.Enabled -IS [Boolean])) {
                $this.RadioEqualizerEnabled = [Boolean]$EqObj.Enabled
            }
        } Catch {
            # KEEP DEFAULT RADIO EQUALIZER ENABLED ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $EqObj.PSObject.Properties['ActivePreset']) -AND ($EqObj.ActivePreset -IS [String])) {
                [String]$SavedPreset = ([String]$EqObj.ActivePreset).Trim()

                If($SavedPreset.Length -GT 0) {
                    $this.RadioEqualizerActivePreset = $SavedPreset
                }
            }
        } Catch {
            # KEEP DEFAULT RADIO EQUALIZER PRESET ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $EqObj.PSObject.Properties['PreampDb']) -AND ([PBConfigService]::IsNumericValue($EqObj.PreampDb) -EQ $true)) {
                $this.RadioEqualizerPreampDb = [Math]::Clamp([Int]$EqObj.PreampDb, -12, 12)
            }
        } Catch {
            # KEEP DEFAULT RADIO EQUALIZER PREAMP ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $EqObj.PSObject.Properties['Bands']) -AND ($null -NE $EqObj.Bands) -AND ($EqObj.Bands -IS [IList])) {
                [Int[]]$LoadedBands = [Int[]]@(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

                For([Int]$Idx = 0; $Idx -LT 10; $Idx++) {
                    If($Idx -LT $EqObj.Bands.Count) {
                        [Object]$BandRaw = $EqObj.Bands[$Idx]

                        If([PBConfigService]::IsNumericValue($BandRaw) -EQ $true) {
                            $LoadedBands[$Idx] = [Math]::Clamp([Int]$BandRaw, -12, 12)
                        }
                    }
                }

                $this.RadioEqualizerBands = $LoadedBands
            }
        } Catch {
            # KEEP DEFAULT RADIO EQUALIZER BANDS ON MALFORMED VALUE
        }

        Try {
            If(($null -NE $EqObj.PSObject.Properties['UserPresets']) -AND ($null -NE $EqObj.UserPresets) -AND ($EqObj.UserPresets -IS [IList])) {
                [List[Hashtable]]$ParsedUsers = [List[Hashtable]]::new()

                Foreach($RawUser in $EqObj.UserPresets) {
                    If(($null -EQ $RawUser) -OR ($null -EQ $RawUser.PSObject.Properties['Name']) -OR (-NOT ($RawUser.Name -IS [String]))) {
                        Continue
                    }

                    [String]$UserName = ([String]$RawUser.Name).Trim()

                    If($UserName.Length -EQ 0) {
                        Continue
                    }

                    [Int]$UserPre = 0

                    If(($null -NE $RawUser.PSObject.Properties['PreampDb']) -AND ([PBConfigService]::IsNumericValue($RawUser.PreampDb) -EQ $true)) {
                        $UserPre = [Math]::Clamp([Int]$RawUser.PreampDb, -12, 12)
                    }

                    [Int[]]$UserBands = [Int[]]@(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

                    If(($null -NE $RawUser.PSObject.Properties['Bands']) -AND ($null -NE $RawUser.Bands) -AND ($RawUser.Bands -IS [IList])) {
                        For([Int]$BIdx = 0; $BIdx -LT 10; $BIdx++) {
                            If($BIdx -LT $RawUser.Bands.Count) {
                                [Object]$UserBandRaw = $RawUser.Bands[$BIdx]

                                If([PBConfigService]::IsNumericValue($UserBandRaw) -EQ $true) {
                                    $UserBands[$BIdx] = [Math]::Clamp([Int]$UserBandRaw, -12, 12)
                                }
                            }
                        }
                    }

                    $ParsedUsers.Add(@{
                        Name     = $UserName
                        PreampDb = $UserPre
                        Bands    = $UserBands
                    })
                }

                $this.RadioEqualizerUserPresets = $ParsedUsers
            }
        } Catch {
            # KEEP DEFAULT RADIO EQUALIZER USER PRESETS ON MALFORMED VALUE
        }
    }

    [List[String]]MigrateLegacyFiles() {
        # DEPRECATED: ONE-TIME MIGRATION FROM LEGACY THEME.JSON AND EQUALIZER.JSON; REMOVE IN A FUTURE RELEASE
        [List[String]]$MigratedPaths = [List[String]]::new()
        [String]$LegacyThemePath      = [Path]::Combine($this.ConfigDirectory, 'theme.json')
        [String]$LegacyEqPath         = [Path]::Combine($this.ConfigDirectory, 'equalizer.json')

        If([File]::Exists($LegacyThemePath) -EQ $true) {
            Try {
                [String]$RawTheme = [File]::ReadAllText($LegacyThemePath, [Encoding]::UTF8)

                If($RawTheme.Trim().Length -GT 0) {
                    [Object]$ParsedTheme = $RawTheme | ConvertFrom-Json -ErrorAction Stop

                    If($null -NE $ParsedTheme) {
                        $this.ApplyThemeObject($ParsedTheme)
                        $MigratedPaths.Add($LegacyThemePath)
                    }
                }
            } Catch {
                $this.LastError = "Failed to migrate legacy theme.json: $($_.Exception.Message)"
            }
        }

        If([File]::Exists($LegacyEqPath) -EQ $true) {
            Try {
                [String]$RawEq = [File]::ReadAllText($LegacyEqPath, [Encoding]::UTF8)

                If($RawEq.Trim().Length -GT 0) {
                    [Object]$ParsedEq = $RawEq | ConvertFrom-Json -ErrorAction Stop

                    If($null -NE $ParsedEq) {
                        $this.ApplyEqualizerObject($ParsedEq)
                        $MigratedPaths.Add($LegacyEqPath)
                    }
                }
            } Catch {
                $this.LastError = "Failed to migrate legacy equalizer.json: $($_.Exception.Message)"
            }
        }

        Return $MigratedPaths
    }

    [Void]Load() {
        $this.LastError             = ''
        $this.DidMigrateLegacyFiles = $false

        $this.ResetDefaults()

        If([File]::Exists($this.ConfigFilePath) -EQ $false) {
            [List[String]]$MigratedFiles = $this.MigrateLegacyFiles()
            [Boolean]$Saved              = $this.Save()

            If(($Saved -EQ $true) -AND ($MigratedFiles.Count -GT 0)) {
                $this.DidMigrateLegacyFiles = $true

                Foreach($LegacyFile in $MigratedFiles) {
                    Try {
                        If([File]::Exists($LegacyFile) -EQ $true) {
                            [File]::Delete($LegacyFile)
                        }
                    } Catch {
                        # IGNORE LEGACY CLEANUP ERRORS
                    }
                }
            }

            $this.IsLoaded = $true

            Return
        }

        Try {
            [String]$RawJson = [File]::ReadAllText($this.ConfigFilePath, [Encoding]::UTF8)

            If($RawJson.Trim().Length -EQ 0) {
                $this.IsLoaded = $true

                Return
            }

            [Object]$Parsed = $RawJson | ConvertFrom-Json -ErrorAction Stop

            If($null -EQ $Parsed) {
                $this.IsLoaded = $true

                Return
            }

            If($null -NE $Parsed.PSObject.Properties['Theme']) {
                $this.ApplyThemeObject($Parsed.Theme)
            }

            If($null -NE $Parsed.PSObject.Properties['Equalizer']) {
                $this.ApplyEqualizerObject($Parsed.Equalizer)
            }

            If($null -NE $Parsed.PSObject.Properties['General']) {
                $this.ApplyGeneralObject($Parsed.General)
            }

            If($null -NE $Parsed.PSObject.Properties['Notifications']) {
                $this.ApplyNotificationsObject($Parsed.Notifications)
            }

            If($null -NE $Parsed.PSObject.Properties['Podcasts']) {
                $this.ApplyPodcastsObject($Parsed.Podcasts)
            }

            If($null -NE $Parsed.PSObject.Properties['Radio']) {
                $this.ApplyRadioObject($Parsed.Radio)
            }

            If($null -NE $Parsed.PSObject.Properties['RadioEqualizer']) {
                $this.ApplyRadioEqualizerObject($Parsed.RadioEqualizer)
            }

            If($null -NE $Parsed.PSObject.Properties['Visualizers']) {
                $this.ApplyVisualizersObject($Parsed.Visualizers)
            }
        } Catch {
            $this.LastError = "Failed to parse config settings: $($_.Exception.Message)"
            $this.ResetDefaults()
        }

        $this.IsLoaded = $true
    }

    [Void]SetThemeSection(
        [String]$ActiveTheme,
        [String]$CustomThemePath
    ) {
        $this.ThemeActiveTheme     = (($null -NE $ActiveTheme) -AND ($ActiveTheme.Trim().Length -GT 0)) ? $ActiveTheme.Trim() : 'PSBoombox Default'
        $this.ThemeCustomThemePath = ($null -NE $CustomThemePath) ? $CustomThemePath.Trim() : ''
    }

    [Void]SetEqualizerSection(
        [Boolean]$Enabled,
        [String]$ActivePreset,
        [Int]$PreampDb,
        [Int[]]$Bands,
        [List[Hashtable]]$UserPresets
    ) {
        $this.EqualizerEnabled      = $Enabled
        $this.EqualizerActivePreset = (($null -NE $ActivePreset) -AND ($ActivePreset.Trim().Length -GT 0)) ? $ActivePreset.Trim() : 'Flat'
        $this.EqualizerPreampDb     = [Math]::Clamp($PreampDb, -12, 12)

        [Int[]]$NormalizedBands = [Int[]]@(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

        If($null -NE $Bands) {
            For([Int]$Idx = 0; $Idx -LT 10; $Idx++) {
                If($Idx -LT $Bands.Length) {
                    $NormalizedBands[$Idx] = [Math]::Clamp([Int]$Bands[$Idx], -12, 12)
                }
            }
        }

        $this.EqualizerBands = $NormalizedBands

        [List[Hashtable]]$CopiedUsers = [List[Hashtable]]::new()

        If($null -NE $UserPresets) {
            Foreach($PresetEntry in $UserPresets) {
                If($null -EQ $PresetEntry) {
                    Continue
                }

                [Int[]]$PresetBands = [Int[]]@(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

                If($null -NE $PresetEntry.Bands) {
                    For([Int]$BIdx = 0; $BIdx -LT 10; $BIdx++) {
                        If($BIdx -LT $PresetEntry.Bands.Length) {
                            $PresetBands[$BIdx] = [Math]::Clamp([Int]$PresetEntry.Bands[$BIdx], -12, 12)
                        }
                    }
                }

                $CopiedUsers.Add(@{
                    Name     = [String]$PresetEntry.Name
                    PreampDb = [Math]::Clamp([Int]$PresetEntry.PreampDb, -12, 12)
                    Bands    = $PresetBands
                })
            }
        }

        $this.EqualizerUserPresets = $CopiedUsers
    }

    [Void]SetGeneralPromptToQuit(
        [Boolean]$Enabled
    ) {
        $this.GeneralPromptToQuit = $Enabled
    }

    [Void]SetGeneralShowDotfiles(
        [Boolean]$Enabled
    ) {
        $this.GeneralShowDotfiles = $Enabled
    }

    [Void]SetVisualizersSection(
        [Boolean]$EnableSpring,
        [Boolean]$EnableSummer,
        [Boolean]$EnableFall,
        [Boolean]$EnableChristmas
    ) {
        $this.VisualizersEnableSpring    = $EnableSpring
        $this.VisualizersEnableSummer    = $EnableSummer
        $this.VisualizersEnableFall      = $EnableFall
        $this.VisualizersEnableChristmas = $EnableChristmas
    }

    [Void]SetBurntToastEnabled(
        [Boolean]$Enabled
    ) {
        $this.BurntToastEnabled = $Enabled
    }

    [Void]SetPodcastDownloadDirectory(
        [String]$DirectoryPath
    ) {
        $this.PodcastDownloadDirectory = ($null -NE $DirectoryPath) ? $DirectoryPath.Trim() : ''
    }

    [Void]SetPodcastRefreshOnStartup(
        [Boolean]$Enabled
    ) {
        $this.PodcastRefreshOnStartup = $Enabled
    }

    [Void]SetPodcastCompletedRetentionDays(
        [Int]$Days
    ) {
        $this.PodcastCompletedRetentionDays = [Math]::Clamp(
            $Days,
            [PBConfigService]::MinPodcastRetentionDays,
            [PBConfigService]::MaxPodcastRetentionDays
        )
    }

    [Void]SetRadioEqualizerSection(
        [Boolean]$Enabled,
        [String]$ActivePreset,
        [Int]$PreampDb,
        [Int[]]$Bands,
        [List[Hashtable]]$UserPresets
    ) {
        $this.RadioEqualizerEnabled      = $Enabled
        $this.RadioEqualizerActivePreset = (($null -NE $ActivePreset) -AND ($ActivePreset.Trim().Length -GT 0)) ? $ActivePreset.Trim() : 'Flat'
        $this.RadioEqualizerPreampDb     = [Math]::Clamp($PreampDb, -12, 12)

        [Int[]]$NormalizedBands = [Int[]]@(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

        If($null -NE $Bands) {
            For([Int]$Idx = 0; $Idx -LT 10; $Idx++) {
                If($Idx -LT $Bands.Length) {
                    $NormalizedBands[$Idx] = [Math]::Clamp([Int]$Bands[$Idx], -12, 12)
                }
            }
        }

        $this.RadioEqualizerBands = $NormalizedBands

        [List[Hashtable]]$CopiedUsers = [List[Hashtable]]::new()

        If($null -NE $UserPresets) {
            Foreach($PresetEntry in $UserPresets) {
                If($null -EQ $PresetEntry) {
                    Continue
                }

                [Int[]]$PresetBands = [Int[]]@(0, 0, 0, 0, 0, 0, 0, 0, 0, 0)

                If($null -NE $PresetEntry.Bands) {
                    For([Int]$BIdx = 0; $BIdx -LT 10; $BIdx++) {
                        If($BIdx -LT $PresetEntry.Bands.Length) {
                            $PresetBands[$BIdx] = [Math]::Clamp([Int]$PresetEntry.Bands[$BIdx], -12, 12)
                        }
                    }
                }

                $CopiedUsers.Add(@{
                    Name     = [String]$PresetEntry.Name
                    PreampDb = [Math]::Clamp([Int]$PresetEntry.PreampDb, -12, 12)
                    Bands    = $PresetBands
                })
            }
        }

        $this.RadioEqualizerUserPresets = $CopiedUsers
    }

    [Void]SetRadioSection(
        [Boolean]$AllowLanConnections,
        [Int]$Port,
        [Int]$BitrateKbps,
        [Int]$MaxListeners,
        [String]$MountPath,
        [String]$StationName,
        [Boolean]$EnableWebPlayer
    ) {
        $this.RadioAllowLanConnections = $AllowLanConnections
        $this.RadioPort                = [Math]::Clamp($Port, [PBConfigService]::MinRadioPort, [PBConfigService]::MaxRadioPort)
        $this.RadioBitrateKbps         = [PBConfigService]::NormalizeRadioBitrate($BitrateKbps)
        $this.RadioMaxListeners        = [Math]::Clamp($MaxListeners, [PBConfigService]::MinRadioMaxListeners, [PBConfigService]::MaxRadioMaxListeners)
        $this.RadioMountPath           = [PBConfigService]::NormalizeRadioMountPath($MountPath)
        [String]$TrimmedStation        = ($null -NE $StationName) ? $StationName.Trim() : ''
        $this.RadioStationName         = ($TrimmedStation.Length -GT 0) ? (($TrimmedStation.Length -GT 64) ? $TrimmedStation.Substring(0, 64) : $TrimmedStation) : [PBConfigService]::DefaultRadioStationName
        $this.RadioEnableWebPlayer     = $EnableWebPlayer
    }

    [String]GetRadioBindAddress() {
        Return ($this.RadioAllowLanConnections -EQ $true) ? '0.0.0.0' : '127.0.0.1'
    }

    [Boolean]Save() {
        Try {
            If([Directory]::Exists($this.ConfigDirectory) -EQ $false) {
                $null = [Directory]::CreateDirectory($this.ConfigDirectory)
            }

            [OrderedDictionary]$Payload = [Ordered]@{
                Version        = [PBConfigService]::SchemaVersion
                Theme          = [Ordered]@{
                    ActiveTheme     = $this.ThemeActiveTheme
                    CustomThemePath = $this.ThemeCustomThemePath
                }
                Equalizer      = [Ordered]@{
                    Enabled      = $this.EqualizerEnabled
                    ActivePreset = $this.EqualizerActivePreset
                    PreampDb     = $this.EqualizerPreampDb
                    Bands        = @($this.EqualizerBands)
                    UserPresets  = @($this.EqualizerUserPresets)
                }
                Notifications  = [Ordered]@{
                    BurntToastEnabled = $this.BurntToastEnabled
                }
                General        = [Ordered]@{
                    PromptToQuit = $this.GeneralPromptToQuit
                    ShowDotfiles = $this.GeneralShowDotfiles
                }
                Podcasts       = [Ordered]@{
                    DownloadDirectory      = $this.PodcastDownloadDirectory
                    RefreshOnStartup       = $this.PodcastRefreshOnStartup
                    CompletedRetentionDays = $this.PodcastCompletedRetentionDays
                }
                Radio          = [Ordered]@{
                    AllowLanConnections = $this.RadioAllowLanConnections
                    Port                = $this.RadioPort
                    BitrateKbps         = $this.RadioBitrateKbps
                    MaxListeners        = $this.RadioMaxListeners
                    MountPath           = $this.RadioMountPath
                    StationName         = $this.RadioStationName
                    EnableWebPlayer     = $this.RadioEnableWebPlayer
                }
                RadioEqualizer = [Ordered]@{
                    Enabled      = $this.RadioEqualizerEnabled
                    ActivePreset = $this.RadioEqualizerActivePreset
                    PreampDb     = $this.RadioEqualizerPreampDb
                    Bands        = @($this.RadioEqualizerBands)
                    UserPresets  = @($this.RadioEqualizerUserPresets)
                }
                Visualizers    = [Ordered]@{
                    EnableSpring    = $this.VisualizersEnableSpring
                    EnableSummer    = $this.VisualizersEnableSummer
                    EnableFall      = $this.VisualizersEnableFall
                    EnableChristmas = $this.VisualizersEnableChristmas
                }
            }

            [String]$JsonText        = $Payload | ConvertTo-Json -Depth 6 -WarningAction SilentlyContinue
            [UTF8Encoding]$Utf8NoBom = [UTF8Encoding]::new($false)

            [File]::WriteAllText($this.ConfigFilePath, $JsonText, $Utf8NoBom)

            Return $true
        } Catch {
            $this.LastError = "Failed to save config settings: $($_.Exception.Message)"

            Return $false
        }
    }
}
