using namespace System
using namespace System.Collections.Generic
using namespace System.IO

Set-StrictMode -Version Latest





###############################################################################
#
# MM RADIO SERVICE
#
# DECOUPLED RADIO MODE CONTROLLER MANAGING AN ISOLATED RADIO PLAYLIST,
# INDEPENDENT RADIO EQUALIZER SERVICE, BROADCAST GAIN/MUTE, AND BUILT-IN
# ICECAST-COMPATIBLE AAC-ADTS STREAMING ENGINE.
#
###############################################################################

Class MMRadioService {
    Static [String]$AssetsDirectory    = ''
    Static [Int]$MaxBackgroundBytes    = 15728640

    [PBConfigService]$ConfigService
    [MMPlaylist]$Playlist
    [MMEqualizerService]$EqualizerService
    [Object]$NativeEngine
    [ClampableInt]$Volume
    [Boolean]$IsMuted
    [MMTrackInfo]$CurrentTrack
    [PlaybackState]$PlaybackState
    [Int]$PositionMs
    [Int]$DurationMs
    [String]$LoadedPlaylistPath
    [String]$LoadedPlaylistName
    [String]$LastError
    [Hashtable]$ActiveBroadcastConfig
    [Boolean]$HasPendingConfigRestart
    [String]$ActiveStreamUrl
    [String]$ActiveWebUrl
    [Boolean]$EndHandledForCurrentTrack
    [ScriptBlock]$OnStateChanged
    [ScriptBlock]$OnStatusMessage
    [ScriptBlock]$OnError

    MMRadioService(
        [PBConfigService]$ConfigService
    ) {
        [PBConfigService]$ResolvedConfig = ($null -NE $ConfigService) ? $ConfigService : [PBConfigService]::new()

        $this.ConfigService             = $ResolvedConfig
        $this.Playlist                  = [MMPlaylist]::new()
        $this.Playlist.RepeatMode       = [RepeatMode]::Playlist
        $this.EqualizerService          = [MMEqualizerService]::new($ResolvedConfig, 'RadioEqualizer')
        $this.NativeEngine              = [MMEqualizerEngineNative]::CreateRadioEngine()
        $this.Volume                    = [ClampableInt]::new(100, 0, 100)
        $this.IsMuted                   = $false
        $this.CurrentTrack              = $null
        $this.PlaybackState             = [PlaybackState]::Stopped
        $this.PositionMs                = 0
        $this.DurationMs                = 0
        $this.LoadedPlaylistPath        = ''
        $this.LoadedPlaylistName        = ''
        $this.LastError                 = ''
        $this.ActiveBroadcastConfig     = $null
        $this.HasPendingConfigRestart   = $false
        $this.ActiveStreamUrl           = ''
        $this.ActiveWebUrl              = ''
        $this.EndHandledForCurrentTrack = $false
        $this.OnStateChanged            = $null
        $this.OnStatusMessage           = $null
        $this.OnError                   = $null

        $this.EqualizerService.Load()

        [MMRadioService]$SelfService              = $this
        $this.EqualizerService.OnEqualizerChanged = {
            Param(
                [MMEqualizerService]$EqService
            )

            $SelfService.ApplyEqualizerFromService()
            $SelfService.NotifyStateChanged()
        }.GetNewClosure()

        $this.ApplyEqualizerFromService()

        If($null -NE $this.NativeEngine) {
            $this.NativeEngine.SetVolume($this.Volume.Value, $this.IsMuted)
            $this.LoadWebPlayerAssets()
        }
    }

    [Void]LoadWebPlayerAssets() {
        If($null -EQ $this.NativeEngine) {
            Return
        }

        [String]$AssetsDir = [MMRadioService]::AssetsDirectory

        If(($null -EQ $AssetsDir) -OR ($AssetsDir.Trim().Length -EQ 0)) {
            $this.NativeEngine.ConfigureWebAssets('', $null, $null, $null, $null)

            Return
        }

        [String]$HtmlText     = ''
        [Byte[]]$LogoBytes    = $null
        [Byte[]]$BgDarkBytes  = $null
        [Byte[]]$BgLightBytes = $null
        [Byte[]]$FontBytes    = $null
        [String]$HtmlPath     = [Path]::Combine($AssetsDir, 'RadioWebPlayer.html')
        [String]$LogoPath     = [Path]::Combine($AssetsDir, 'BTIcon.png')
        [String]$BgDarkPath   = [Path]::Combine($AssetsDir, 'PSBoomboxWebPlayerBgDark.webp')
        [String]$BgLightPath  = [Path]::Combine($AssetsDir, 'PSBoomboxWebPlayerBgLight.webp')
        [String]$FontPath     = [Path]::Combine($AssetsDir, 'Fonts', 'GeistMono.woff2')

        Try {
            If([File]::Exists($HtmlPath) -EQ $true) {
                $HtmlText = [File]::ReadAllText($HtmlPath, [System.Text.Encoding]::UTF8)
            }
        } Catch {
            $HtmlText = ''
        }

        Try {
            If([File]::Exists($LogoPath) -EQ $true) {
                [FileInfo]$LogoInfo = [FileInfo]::new($LogoPath)

                If($LogoInfo.Length -LE [MMRadioService]::MaxBackgroundBytes) {
                    $LogoBytes = [File]::ReadAllBytes($LogoPath)
                }
            }
        } Catch {
            $LogoBytes = $null
        }

        Try {
            If([File]::Exists($BgDarkPath) -EQ $true) {
                [FileInfo]$BgDarkInfo = [FileInfo]::new($BgDarkPath)

                If(($BgDarkInfo.Length -GT 0) -AND ($BgDarkInfo.Length -LE [MMRadioService]::MaxBackgroundBytes)) {
                    $BgDarkBytes = [File]::ReadAllBytes($BgDarkPath)
                }
            }
        } Catch {
            $BgDarkBytes = $null
        }

        Try {
            If([File]::Exists($BgLightPath) -EQ $true) {
                [FileInfo]$BgLightInfo = [FileInfo]::new($BgLightPath)

                If(($BgLightInfo.Length -GT 0) -AND ($BgLightInfo.Length -LE [MMRadioService]::MaxBackgroundBytes)) {
                    $BgLightBytes = [File]::ReadAllBytes($BgLightPath)
                }
            }
        } Catch {
            $BgLightBytes = $null
        }

        Try {
            If([File]::Exists($FontPath) -EQ $true) {
                [FileInfo]$FontInfo = [FileInfo]::new($FontPath)

                If(($FontInfo.Length -GT 0) -AND ($FontInfo.Length -LE [MMRadioService]::MaxBackgroundBytes)) {
                    $FontBytes = [File]::ReadAllBytes($FontPath)
                }
            }
        } Catch {
            $FontBytes = $null
        }

        $this.NativeEngine.ConfigureWebAssets($HtmlText, $LogoBytes, $BgDarkBytes, $BgLightBytes, $FontBytes)
    }

    [Void]NotifyStateChanged() {
        If($null -NE $this.OnStateChanged) {
            $this.OnStateChanged.Invoke($this)
        }
    }

    [Void]NotifyStatus(
        [String]$Message
    ) {
        If(($null -NE $this.OnStatusMessage) -AND ($null -NE $Message) -AND ($Message.Length -GT 0)) {
            $this.OnStatusMessage.Invoke($Message)
        }
    }

    [Void]NotifyError(
        [String]$ErrorMsg
    ) {
        $this.LastError = ($null -EQ $ErrorMsg) ? '' : $ErrorMsg

        If(($null -NE $this.OnError) -AND ($this.LastError.Length -GT 0)) {
            $this.OnError.Invoke($this.LastError)
        }
    }

    [Boolean]HasPlaylist() {
        Return ($this.Playlist.Tracks.Count -GT 0)
    }

    [Boolean]IsOnAir() {
        If($null -EQ $this.NativeEngine) {
            Return $false
        }

        Return ([Boolean]$this.NativeEngine.IsOnAir)
    }

    [Boolean]IsPlaying() {
        Return ($this.PlaybackState -EQ [PlaybackState]::Playing)
    }

    [Boolean]IsPaused() {
        Return ($this.PlaybackState -EQ [PlaybackState]::Paused)
    }

    [Boolean]IsStopped() {
        Return ($this.PlaybackState -EQ [PlaybackState]::Stopped)
    }

    [Int]GetActiveListenerCount() {
        If(($null -EQ $this.NativeEngine) -OR ($this.IsOnAir() -EQ $false)) {
            Return 0
        }

        Return [Int]$this.NativeEngine.ActiveListenerCount
    }

    [Void]ApplyEqualizerFromService() {
        If(($null -NE $this.NativeEngine) -AND ($null -NE $this.EqualizerService)) {
            $this.NativeEngine.SetEqualizerState(
                $this.EqualizerService.Enabled,
                [Double]$this.EqualizerService.PreampDb,
                $this.EqualizerService.GetBandGainsAsDoubleArray()
            )
        }
    }

    [Boolean]LoadPlaylist(
        [String]$PlaylistPath
    ) {
        [Hashtable]$LoadResult = [MMPlaylistFileService]::LoadPlaylist($PlaylistPath)

        If($LoadResult.Success -EQ $false) {
            $this.NotifyError($LoadResult.ErrorMessage)

            Return $false
        }

        If($LoadResult.Tracks.Count -EQ 0) {
            [String]$EmptyMsg = 'Playlist contains no valid audio tracks.'
            $this.NotifyError($EmptyMsg)

            Return $false
        }

        $this.Stop()
        $this.Playlist.LoadTracks($LoadResult.Tracks, $LoadResult.PlaylistName, $LoadResult.SourcePath)
        $this.Playlist.RepeatMode = [RepeatMode]::Playlist
        $this.LoadedPlaylistPath  = $LoadResult.SourcePath
        $this.LoadedPlaylistName  = ($LoadResult.PlaylistName.Length -GT 0) ? $LoadResult.PlaylistName : [Path]::GetFileName($LoadResult.SourcePath)
        $this.CurrentTrack        = $null
        $this.PositionMs          = 0
        $this.DurationMs          = 0
        $this.LastError           = ''

        If($null -NE $this.NativeEngine) {
            $this.NativeEngine.SetStreamTrackMetadata('', '', '', '')
        }

        $this.NotifyStateChanged()
        $this.NotifyStatus("Loaded Radio playlist '$($this.LoadedPlaylistName)' ($($this.Playlist.Tracks.Count) tracks)")

        Return $true
    }

    [Boolean]PlayTrackAtIndex(
        [Int]$Index
    ) {
        If($this.Playlist.Tracks.Count -EQ 0) {
            $this.NotifyError('Load a Radio playlist first (press O).')

            Return $false
        }

        [Int]$TargetIdx = [Math]::Clamp($Index, 0, ($this.Playlist.Tracks.Count - 1))
        [Int]$Attempts  = 0
        [MMTrackInfo]$Chosen = $null

        While($Attempts -LT $this.Playlist.Tracks.Count) {
            [MMTrackInfo]$Candidate = $this.Playlist.Tracks[$TargetIdx]

            If(($null -NE $Candidate) -AND ($Candidate.Extension -IN [MMDirectoryService]::NativeAudioExtensions)) {
                $Chosen = $Candidate

                Break
            }

            $Attempts++
            $TargetIdx = ($TargetIdx + 1) % $this.Playlist.Tracks.Count
        }

        If($null -EQ $Chosen) {
            $this.Stop()
            $this.PlaybackState = [PlaybackState]::Error
            $this.NotifyError('Radio playlist contains no supported non-MIDI audio tracks.')
            $this.NotifyStateChanged()

            Return $false
        }

        If($TargetIdx -NE $Index) {
            $this.NotifyStatus('Skipped unsupported MIDI track in Radio Mode.')
        }

        [MMTrackInfo]$Selected = $this.Playlist.SelectIndex($TargetIdx)

        If(($null -EQ $Selected) -OR ($null -EQ $this.NativeEngine)) {
            Return $false
        }

        $this.CurrentTrack              = $Selected
        $this.PlaybackState             = [PlaybackState]::Loading
        $this.PositionMs                = 0
        $this.DurationMs                = 0
        $this.EndHandledForCurrentTrack = $false
        $this.LastError                 = ''

        [MMMetadataService]::PopulateTrackMetadata($Selected)

        $this.NativeEngine.SetVolume($this.Volume.Value, $this.IsMuted)
        $this.ApplyEqualizerFromService()

        [Boolean]$Opened = $this.NativeEngine.LoadAndPlay($Selected.FullPath, $Selected.DisplayName)

        If($Opened -EQ $false) {
            $this.PlaybackState = [PlaybackState]::Error
            $this.NotifyError("Radio unable to play '$($Selected.FileName)': $($this.NativeEngine.LastError)")
            $this.NotifyStateChanged()

            Return $false
        }

        $this.NativeEngine.SetStreamTrackMetadata($Selected.DisplayName, $Selected.Artist, $Selected.Title, $Selected.Album)

        $this.PlaybackState    = [PlaybackState]::Playing
        $this.DurationMs       = [Math]::Max(0, [Int]$this.NativeEngine.DurationMs)
        $Selected.DurationMs   = $this.DurationMs

        $this.NotifyStateChanged()
        $this.NotifyStatus("Radio playing: $($Selected.DisplayName)")

        Return $true
    }

    [Boolean]PlayOrTogglePause() {
        If($this.Playlist.Tracks.Count -EQ 0) {
            $this.NotifyStatus('Load a Radio playlist first (press O).')

            Return $false
        }

        If($this.IsPlaying() -EQ $true) {
            Return $this.Pause()
        }

        If($this.IsPaused() -EQ $true) {
            Return $this.Resume()
        }

        [Int]$TargetIdx = ($this.Playlist.CurrentIndex -GE 0) ? $this.Playlist.CurrentIndex : 0

        Return $this.PlayTrackAtIndex($TargetIdx)
    }

    [Boolean]Pause() {
        If(($this.IsPlaying() -EQ $false) -OR ($null -EQ $this.NativeEngine)) {
            Return $false
        }

        If($this.NativeEngine.Pause() -EQ $false) {
            Return $false
        }

        $this.PositionMs    = [Math]::Max(0, [Int]$this.NativeEngine.PositionMs)
        $this.PlaybackState = [PlaybackState]::Paused

        $this.NotifyStateChanged()
        $this.NotifyStatus('Radio playback paused (broadcasting silence if On-Air)')

        Return $true
    }

    [Boolean]Resume() {
        If(($this.IsPaused() -EQ $false) -OR ($null -EQ $this.NativeEngine)) {
            Return $false
        }

        If($this.NativeEngine.Resume() -EQ $false) {
            Return $false
        }

        $this.PlaybackState = [PlaybackState]::Playing

        $this.NotifyStateChanged()
        $this.NotifyStatus('Radio playback resumed')

        Return $true
    }

    [Void]Stop() {
        If($null -NE $this.NativeEngine) {
            $this.NativeEngine.Stop()
            $this.NativeEngine.SetStreamTrackMetadata('', '', '', '')
        }

        $this.PlaybackState             = [PlaybackState]::Stopped
        $this.PositionMs                = 0
        $this.DurationMs                = ($null -NE $this.CurrentTrack) ? $this.CurrentTrack.DurationMs : 0
        $this.EndHandledForCurrentTrack = $false

        $this.NotifyStateChanged()
    }

    [Boolean]PlayNext(
        [Boolean]$IsManual
    ) {
        If($this.Playlist.Tracks.Count -EQ 0) {
            Return $false
        }

        [Int]$StartIdx      = $this.Playlist.CurrentIndex
        [MMTrackInfo]$Next  = $this.Playlist.AdvanceNext($IsManual)

        If($null -EQ $Next) {
            $this.Stop()
            $this.NotifyStatus('End of Radio playlist reached')

            Return $false
        }

        If(($Next.Extension -IN [MMDirectoryService]::NativeAudioExtensions) -EQ $false) {
            [Int]$Guard = 0

            While(($null -NE $Next) -AND (($Next.Extension -IN [MMDirectoryService]::NativeAudioExtensions) -EQ $false) -AND ($Guard -LT $this.Playlist.Tracks.Count)) {
                $Next = $this.Playlist.AdvanceNext($true)
                $Guard++
            }

            If(($null -EQ $Next) -OR (($Next.Extension -IN [MMDirectoryService]::NativeAudioExtensions) -EQ $false)) {
                $this.Playlist.CurrentIndex = $StartIdx
                $this.Stop()
                $this.NotifyError('Radio playlist contains no supported non-MIDI audio tracks.')

                Return $false
            }
        }

        Return $this.PlayTrackAtIndex($this.Playlist.CurrentIndex)
    }

    [Boolean]PlayPrevious() {
        If($this.Playlist.Tracks.Count -EQ 0) {
            Return $false
        }

        [MMTrackInfo]$Prev = $this.Playlist.AdvancePrevious()

        If($null -EQ $Prev) {
            Return $false
        }

        Return $this.PlayTrackAtIndex($this.Playlist.CurrentIndex)
    }

    [Boolean]SeekRelative(
        [Int]$DeltaMs
    ) {
        If(($null -EQ $this.NativeEngine) -OR ($this.IsStopped() -EQ $true) -OR ($null -EQ $this.CurrentTrack)) {
            Return $false
        }

        [Int]$Target = $this.PositionMs + $DeltaMs

        If($this.DurationMs -GT 0) {
            $Target = [Math]::Clamp($Target, 0, $this.DurationMs)
        } Else {
            $Target = [Math]::Max(0, $Target)
        }

        [Boolean]$Ok = $this.NativeEngine.Seek($Target)

        If($Ok -EQ $true) {
            $this.PositionMs = [Math]::Max(0, [Int]$this.NativeEngine.PositionMs)
            $this.NotifyStateChanged()
        }

        Return $Ok
    }

    [RepeatMode]CycleRepeatMode() {
        [RepeatMode]$NewMode = $this.Playlist.CycleRepeatMode()

        $this.NotifyStateChanged()
        $this.NotifyStatus("Radio Repeat: $($NewMode)")

        Return $NewMode
    }

    [Boolean]ToggleShuffle() {
        [Boolean]$NewShuffle = $this.Playlist.ToggleShuffle()

        $this.NotifyStateChanged()
        $this.NotifyStatus(($NewShuffle -EQ $true) ? 'Radio Shuffle: On' : 'Radio Shuffle: Off')

        Return $NewShuffle
    }

    [Void]SetVolume(
        [Int]$Percent
    ) {
        $this.Volume.SetValue($Percent)

        If($null -NE $this.NativeEngine) {
            $this.NativeEngine.SetVolume($this.Volume.Value, $this.IsMuted)
        }

        $this.NotifyStateChanged()
    }

    [Void]AdjustVolume(
        [Int]$Delta
    ) {
        $this.SetVolume($this.Volume.Value + $Delta)
    }

    [Void]SetMuted(
        [Boolean]$Muted
    ) {
        $this.IsMuted = $Muted

        If($null -NE $this.NativeEngine) {
            $this.NativeEngine.SetVolume($this.Volume.Value, $this.IsMuted)
        }

        $this.NotifyStateChanged()
    }

    [Boolean]ToggleMute() {
        $this.SetMuted(($this.IsMuted -EQ $false))

        Return $this.IsMuted
    }

    [Hashtable]CaptureCurrentRadioConfig() {
        Return @{
            AllowLanConnections = $this.ConfigService.RadioAllowLanConnections
            Port                = $this.ConfigService.RadioPort
            BitrateKbps         = $this.ConfigService.RadioBitrateKbps
            MaxListeners        = $this.ConfigService.RadioMaxListeners
            MountPath           = $this.ConfigService.RadioMountPath
            StationName         = $this.ConfigService.RadioStationName
            EnableWebPlayer     = $this.ConfigService.RadioEnableWebPlayer
        }
    }

    [Boolean]StartBroadcast() {
        If($this.HasPlaylist() -EQ $false) {
            $this.NotifyError('Load a Radio playlist before going On-Air.')

            Return $false
        }

        If($null -EQ $this.NativeEngine) {
            Return $false
        }

        $this.LoadWebPlayerAssets()

        [Hashtable]$Cfg      = $this.CaptureCurrentRadioConfig()
        [String]$BindAddr    = ($Cfg.AllowLanConnections -EQ $true) ? '0.0.0.0' : '127.0.0.1'
        [Boolean]$Started    = $this.NativeEngine.StartBroadcast(
            $BindAddr,
            [Int]$Cfg.Port,
            [Int]$Cfg.BitrateKbps,
            [Int]$Cfg.MaxListeners,
            [String]$Cfg.MountPath,
            [String]$Cfg.StationName,
            [Boolean]$Cfg.EnableWebPlayer
        )

        If($Started -EQ $false) {
            $this.NotifyError([String]$this.NativeEngine.LastError)

            Return $false
        }

        [Int]$BoundPort                = [Int]$this.NativeEngine.BoundPort
        [String]$DisplayHost           = ($Cfg.AllowLanConnections -EQ $true) ? [MMEqualizerEngineNative]::GetPreferredLanIPv4() : '127.0.0.1'
        $this.LastError                = ''
        $this.ActiveBroadcastConfig    = $Cfg
        $this.HasPendingConfigRestart  = $false
        $this.ActiveStreamUrl          = "http://$($DisplayHost):$($BoundPort)$($Cfg.MountPath)"
        $this.ActiveWebUrl             = ($Cfg.EnableWebPlayer -EQ $true) ? "http://$($DisplayHost):$($BoundPort)/" : ''

        If($null -NE $this.CurrentTrack) {
            [MMMetadataService]::PopulateTrackMetadata($this.CurrentTrack)
            $this.NativeEngine.SetStreamTrackMetadata(
                $this.CurrentTrack.DisplayName,
                $this.CurrentTrack.Artist,
                $this.CurrentTrack.Title,
                $this.CurrentTrack.Album
            )
        }

        $this.NotifyStateChanged()
        $this.NotifyStatus("Radio ON-AIR: $($this.ActiveStreamUrl)")

        Return $true
    }

    [Void]StopBroadcast() {
        If($null -NE $this.NativeEngine) {
            $this.NativeEngine.StopBroadcast()
        }

        $this.LastError               = ''
        $this.ActiveBroadcastConfig   = $null
        $this.HasPendingConfigRestart = $false
        $this.ActiveStreamUrl         = ''
        $this.ActiveWebUrl            = ''

        $this.NotifyStateChanged()
        $this.NotifyStatus('Radio is now OFF-AIR')
    }

    [Boolean]ToggleBroadcast() {
        If($this.IsOnAir() -EQ $true) {
            $this.StopBroadcast()

            Return $false
        }

        Return $this.StartBroadcast()
    }

    [Boolean]CheckConfigDrift() {
        If(($this.IsOnAir() -EQ $false) -OR ($null -EQ $this.ActiveBroadcastConfig)) {
            $this.HasPendingConfigRestart = $false

            Return $false
        }

        [Hashtable]$Current = $this.CaptureCurrentRadioConfig()
        [Hashtable]$Active  = $this.ActiveBroadcastConfig
        [Boolean]$Changed   = (
            ($Current.AllowLanConnections -NE $Active.AllowLanConnections) -OR
            ($Current.Port -NE $Active.Port) -OR
            ($Current.BitrateKbps -NE $Active.BitrateKbps) -OR
            ($Current.MaxListeners -NE $Active.MaxListeners) -OR
            ($Current.MountPath -NE $Active.MountPath) -OR
            ($Current.StationName -NE $Active.StationName) -OR
            ($Current.EnableWebPlayer -NE $Active.EnableWebPlayer)
        )

        $this.HasPendingConfigRestart = $Changed

        Return $Changed
    }

    [Hashtable]GetBroadcastStats() {
        [Boolean]$Live         = $this.IsOnAir()
        [Boolean]$AllowLan     = (($Live -EQ $true) -AND ($null -NE $this.ActiveBroadcastConfig)) ? ([Boolean]$this.ActiveBroadcastConfig.AllowLanConnections) : $this.ConfigService.RadioAllowLanConnections
        [String]$BindScope     = ($AllowLan -EQ $true) ? 'LAN' : 'Localhost'
        [String]$StationName   = (($Live -EQ $true) -AND ($null -NE $this.ActiveBroadcastConfig)) ? [String]$this.ActiveBroadcastConfig.StationName : $this.ConfigService.RadioStationName
        [String]$PreviewHost   = ($AllowLan -EQ $true) ? [MMEqualizerEngineNative]::GetPreferredLanIPv4() : '127.0.0.1'
        [String]$UrlDisplay    = ($Live -EQ $true) ? $this.ActiveStreamUrl : "http://$($PreviewHost):$($this.ConfigService.RadioPort)$($this.ConfigService.RadioMountPath)"
        [Int]$Bitrate          = ($Live -EQ $true) ? [Int]$this.NativeEngine.BitrateKbps : $this.ConfigService.RadioBitrateKbps
        [Int]$MaxClients       = ($Live -EQ $true) ? [Int]$this.NativeEngine.MaxListeners : $this.ConfigService.RadioMaxListeners
        [Int]$Listeners          = ($Live -EQ $true) ? [Int]$this.NativeEngine.ActiveListenerCount : 0
        [Int]$PeakListeners      = ($Live -EQ $true) ? [Int]$this.NativeEngine.PeakListenerCount : 0
        [Int64]$TotalConns       = ($Live -EQ $true) ? [Int64]$this.NativeEngine.TotalConnections : [Int64]0
        [Int64]$TotalBytesSent   = ($Live -EQ $true) ? [Int64]$this.NativeEngine.TotalBytesSent : [Int64]0
        [Int]$OutboundKbps       = ($Live -EQ $true) ? [Int]$this.NativeEngine.OutboundKbps : 0
        [Int]$Uptime             = ($Live -EQ $true) ? [Int]$this.NativeEngine.UptimeSeconds : 0
        [Int64]$Dropped          = ($Live -EQ $true) ? [Int64]$this.NativeEngine.DroppedClients : [Int64]0
        [String]$Health          = ($null -NE $this.NativeEngine) ? [String]$this.NativeEngine.StreamHealth : 'Off-Air'
        [String]$FeedState       = ($null -NE $this.NativeEngine) ? [String]$this.NativeEngine.AudioFeedState : 'Off-Air'
        [Double]$OutputPeakLin   = ($null -NE $this.NativeEngine) ? [Double]$this.NativeEngine.OutputPeakLinear : 0.0
        [Double]$OutputPeakDb    = ($null -NE $this.NativeEngine) ? [Double]$this.NativeEngine.OutputPeakDbfs : -60.0
        [Int]$IcyListeners       = ($Live -EQ $true) ? [Int]$this.NativeEngine.IcyListenerCount : 0
        [String]$LastIcyTitle    = ($null -NE $this.NativeEngine) ? [String]$this.NativeEngine.LastIcyTitleSent : ''
        [String]$StreamTitle     = ($null -NE $this.NativeEngine) ? [String]$this.NativeEngine.CurrentStreamTitle : ''
        [Int]$MaxClientQueued    = ($Live -EQ $true) ? [Int]$this.NativeEngine.MaxClientQueuedBytes : 0
        [Int]$MaxClientQueueCap  = ($null -NE $this.NativeEngine) ? [Int]$this.NativeEngine.MaxClientQueueCapacityBytes : 65536
        [String[]]$RawClients    = ($Live -EQ $true) ? $this.NativeEngine.GetConnectedClientSummaries() : [String[]]@()
        [String[]]$ClientList    = ($null -NE $RawClients) ? $RawClients : [String[]]@()
        [Boolean]$WebEnabled     = (($Live -EQ $true) -AND ($null -NE $this.ActiveBroadcastConfig)) ? ([Boolean]$this.ActiveBroadcastConfig.EnableWebPlayer) : $this.ConfigService.RadioEnableWebPlayer
        [String]$WebUrlDisplay   = ($WebEnabled -EQ $true) ? (($Live -EQ $true) ? $this.ActiveWebUrl : "http://$($PreviewHost):$($this.ConfigService.RadioPort)/") : ''
        [String]$NativeErr       = ($null -NE $this.NativeEngine) ? [String]$this.NativeEngine.LastError : ''
        [String]$EffectiveErr    = ($NativeErr.Trim().Length -GT 0) ? $NativeErr.Trim() : $this.LastError.Trim()

        Return @{
            IsOnAir                    = $Live
            StationName                = $StationName
            AllowLanConnections        = $AllowLan
            BindScope                  = $BindScope
            StreamUrl                  = $UrlDisplay
            WebUrl                     = $WebUrlDisplay
            WebEnabled                 = $WebEnabled
            BitrateKbps                = $Bitrate
            ListenerCount              = $Listeners
            MaxListeners               = $MaxClients
            PeakListeners              = $PeakListeners
            TotalConnections           = $TotalConns
            TotalBytesSent             = $TotalBytesSent
            OutboundKbps               = $OutboundKbps
            AudioFeedState             = $FeedState
            OutputPeakLinear           = $OutputPeakLin
            OutputPeakDbfs             = $OutputPeakDb
            IcyListenerCount           = $IcyListeners
            LastIcyTitleSent           = $LastIcyTitle
            StreamTitle                = $StreamTitle
            MaxClientQueuedBytes       = $MaxClientQueued
            MaxClientQueueCapacityBytes = $MaxClientQueueCap
            ConnectedClients           = $ClientList
            UptimeSeconds              = $Uptime
            DroppedClients             = $Dropped
            Health                     = $Health
            LastError                  = $EffectiveErr
            HasPendingConfigRestart    = $this.HasPendingConfigRestart
            PlaylistName               = $this.LoadedPlaylistName
            PlaylistTrackCount         = $this.Playlist.Tracks.Count
        }
    }

    [Void]Poll(
        [Double]$DeltaTime
    ) {
        If($null -EQ $this.NativeEngine) {
            Return
        }

        If($this.IsPlaying() -EQ $true) {
            $this.PositionMs = [Math]::Max(0, [Int]$this.NativeEngine.PositionMs)

            If($this.NativeEngine.HasTrackEnded -EQ $true) {
                If($this.EndHandledForCurrentTrack -EQ $false) {
                    $this.EndHandledForCurrentTrack = $true
                    $null                            = $this.PlayNext($false)
                }
            }
        }
    }

    [Void]Dispose() {
        If($null -NE $this.NativeEngine) {
            $this.NativeEngine.Dispose()
            $this.NativeEngine = $null
        }
    }
}