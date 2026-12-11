using namespace System
using namespace System.Collections.Generic
using namespace System.IO

Set-StrictMode -Version Latest





###############################################################################
#
# BOOMBOX CORE
#
# APPLICATION CORE COORDINATING MEDIA SERVICES, PANELS, FOCUS ZONES, AND
# APPLICATION STATES FOR PSBOOMBOX.
#
###############################################################################

Class BoomboxCore : AppCore {
    [String]$InitialPath
    [String]$InitialPlaylistPath
    [String]$InitialTheme
    [Int]$LayoutWidth
    [Int]$LayoutHeight
    [Int]$LastViewportWidth
    [Int]$LastViewportHeight
    [Int]$SimulatedViewportWidth
    [Int]$SimulatedViewportHeight
    [Boolean]$IsBufferTooSmall
    [Boolean]$IsSuspendedForResize
    [Boolean]$PendingScreenClear
    [String]$SuspendedStateName
    [MMDirectoryService]$DirectoryService
    [MMDirectoryService]$RadioDirectoryService
    [MMPlaylist]$Playlist
    [MMMediaPlayer]$MediaPlayer
    [PBConfigService]$ConfigService
    [MMEqualizerService]$EqualizerService
    [MMNotificationService]$NotificationService
    [MMPodcastService]$PodcastService
    [MMRadioService]$RadioService
    [UIThemeService]$ThemeService
    [UIPlaybackControlPanel]$PlaybackPanel
    [UIDirectoryBrowserPanel]$DirectoryPanel
    [UIPlaylistPanel]$PlaylistPanel
    [UIPodcastListPanel]$PodcastListPanel
    [UIPodcastEpisodePanel]$PodcastEpisodePanel
    [UIPlaybackControlPanel]$RadioPlaybackPanel
    [UIRadioBroadcastPanel]$RadioBroadcastPanel
    [UIPlaylistPanel]$RadioPlaylistPanel
    [UIRadioEqualizerPanel]$RadioEqualizerPanel
    [UIPathInputModal]$PathModal
    [UIRadioPlaylistPickerModal]$RadioPlaylistPickerModal
    [UIEqualizerModal]$EqualizerModal
    [UIThemeModal]$ThemeModal
    [UIHelpModal]$HelpModal
    [UIOptionsModal]$OptionsModal
    [UIQuitConfirmModal]$QuitConfirmModal
    [UINoticeModal]$NoticeModal
    [UIPodcastSubscribeModal]$PodcastSubscribeModal
    [UIVisualizerCanvas]$VisualizerCanvas
    [UITerminalArtworkRenderer]$ArtworkRenderer
    [UIPodcastFullscreenPanel]$PodcastFullscreenPanel
    [List[UIVisualizerBase]]$Visualizers
    [Int]$ActiveVisualizerIndex
    [UILabel]$VisualizerTrackLabel
    [UIStatusFooterPanel]$FooterPanel
    [BoomboxFocusZone]$ActiveFocusZone
    [PodcastFocusZone]$ActivePodcastFocusZone
    [RadioFocusZone]$ActiveRadioFocusZone
    [String]$ActivePrimaryMode
    [String]$QuitPromptReturnState
    [String]$RadioPlaylistPromptReturnState
    [MMPodcastEpisode]$ActivePodcastEpisode
    [Boolean]$IsPlayingPodcast
    [Boolean]$PodcastPanelsSyncDirty
    [Boolean]$SuppressPodcastSelectionSync
    [Double]$PodcastProgressSaveTimer
    [Boolean]$AutoFocusPlaylistOnStart
    [String]$PendingStartupStatus
    [Boolean]$PendingStartupError

    BoomboxCore() : base() {
        $this.InitializeCore((Get-FileSystemLocation), '', '', $false)
    }

    BoomboxCore(
        [String]$InitialPath
    ) : base() {
        $this.InitializeCore($InitialPath, '', '', $false)
    }

    BoomboxCore(
        [String]$InitialPath,
        [String]$InitialPlaylistPath
    ) : base() {
        $this.InitializeCore($InitialPath, $InitialPlaylistPath, '', $false)
    }

    BoomboxCore(
        [String]$InitialPath,
        [String]$InitialPlaylistPath,
        [String]$InitialTheme
    ) : base() {
        $this.InitializeCore($InitialPath, $InitialPlaylistPath, $InitialTheme, $false)
    }

    BoomboxCore(
        [String]$InitialPath,
        [String]$InitialPlaylistPath,
        [String]$InitialTheme,
        [Boolean]$ForceAscii
    ) : base() {
        $this.InitializeCore($InitialPath, $InitialPlaylistPath, $InitialTheme, $ForceAscii)
    }

    [Void]InitializeCore(
        [String]$InitialPath,
        [String]$InitialPlaylistPath,
        [String]$InitialTheme,
        [Boolean]$ForceAscii
    ) {
        [Boolean]$UseAscii                        = ($ForceAscii -EQ $true) -OR ([MMEqualizerEngineNative]::DetectUseAsciiGlyphFallback() -EQ $true)
        [ATControlSequences]::UseAsciiGlyphFallback = $UseAscii
        [MMEqualizerEngineNative]::SetVisualizerUseAscii($UseAscii)

        $this.InitialPath                  = (($null -NE $InitialPath) -AND ($InitialPath.Length -GT 0)) ? $InitialPath : (Get-FileSystemLocation)
        $this.InitialPlaylistPath          = ($null -EQ $InitialPlaylistPath) ? '' : $InitialPlaylistPath
        $this.InitialTheme                 = ($null -EQ $InitialTheme) ? '' : $InitialTheme
        $this.LastViewportWidth            = 0
        $this.LastViewportHeight           = 0
        $this.SimulatedViewportWidth       = 0
        $this.SimulatedViewportHeight      = 0
        $this.IsBufferTooSmall             = $false
        $this.IsSuspendedForResize         = $false
        $this.PendingScreenClear           = $false
        $this.SuspendedStateName           = ''
        $this.DirectoryService             = [MMDirectoryService]::new()
        $this.RadioDirectoryService        = [MMDirectoryService]::new()
        $this.RadioDirectoryService.SetPlaylistsOnly($true)
        $this.Playlist                     = [MMPlaylist]::new()
        $this.ConfigService                = [PBConfigService]::new()
        $this.EqualizerService             = [MMEqualizerService]::new($this.ConfigService)
        $this.NotificationService          = [MMNotificationService]::new($this.ConfigService)
        $this.PodcastService               = [MMPodcastService]::new($this.ConfigService)
        $this.RadioService                 = [MMRadioService]::new($this.ConfigService)
        $this.ThemeService                 = [UIThemeService]::new($this.ConfigService)
        $this.MediaPlayer                  = [MMMediaPlayer]::new()
        $this.MediaPlayer.EqualizerService = $this.EqualizerService
        $this.ActiveFocusZone              = [BoomboxFocusZone]::DirectoryBrowser
        $this.ActivePodcastFocusZone       = [PodcastFocusZone]::Subscriptions
        $this.ActiveRadioFocusZone         = [RadioFocusZone]::BroadcastInfo
        $this.ActivePrimaryMode            = 'PBStateMainPlayer'
        $this.QuitPromptReturnState        = ''
        $this.RadioPlaylistPromptReturnState = 'PBStateMainPlayer'
        $this.ActivePodcastEpisode         = $null
        $this.IsPlayingPodcast             = $false
        $this.PodcastPanelsSyncDirty       = $true
        $this.SuppressPodcastSelectionSync = $false
        $this.PodcastProgressSaveTimer     = 0.0
        $this.AutoFocusPlaylistOnStart     = $false
        $this.PendingStartupStatus         = 'Ready'
        $this.PendingStartupError          = $false

        $this.ComputeLayoutBounds()
        $this.InitializeUiComponents()
    }

    [Void]SetSimulatedViewport(
        [Int]$Width,
        [Int]$Height
    ) {
        $this.SimulatedViewportWidth  = $Width
        $this.SimulatedViewportHeight = $Height
    }

    [Hashtable]GetViewportDimensions() {
        If(($this.SimulatedViewportWidth -GT 0) -AND ($this.SimulatedViewportHeight -GT 0)) {
            Return @{
                Width  = $this.SimulatedViewportWidth
                Height = $this.SimulatedViewportHeight
            }
        }

        If([Console]::IsOutputRedirected -EQ $false) {
            Try {
                [Int]$WinW = [Console]::WindowWidth
                [Int]$WinH = [Console]::WindowHeight

                If(($WinW -GT 0) -AND ($WinH -GT 0)) {
                    Return @{
                        Width  = $WinW
                        Height = $WinH
                    }
                }
            } Catch {
                # FALL BACK TO LAST KNOWN VIEWPORT DIMENSIONS DURING LIVE RESIZE
            }

            If(($this.LastViewportWidth -GT 0) -AND ($this.LastViewportHeight -GT 0)) {
                Return @{
                    Width  = $this.LastViewportWidth
                    Height = $this.LastViewportHeight
                }
            }
        }

        Return @{
            Width  = 100
            Height = 28
        }
    }

    [Void]ComputeLayoutBounds() {
        [Hashtable]$Dims         = $this.GetViewportDimensions()
        $this.LastViewportWidth  = $Dims.Width
        $this.LastViewportHeight = $Dims.Height
        $this.IsBufferTooSmall   = $this.Janitor.IsViewportBelowMinimum($Dims.Width, $Dims.Height, $this.BufferSpec)
        $this.LayoutWidth        = [Math]::Max($this.BufferSpec.BufferMinWidth.Value, $Dims.Width)
        $this.LayoutHeight       = [Math]::Max($this.BufferSpec.BufferMinHeight.Value, $Dims.Height)

        [ATCoordinates]::SetBounds(($this.LayoutHeight + 4), ($this.LayoutWidth + 4))
    }

    [Hashtable]ComputeRadioLayoutBounds() {
        [Int]$BottomEndRow  = $this.LayoutHeight - 1
        [Int]$LeftPaneWidth = [Int][Math]::Floor($this.LayoutWidth / 2)
        [Int]$EqHeight      = 18
        [Int]$EqTopRow      = [Math]::Max(14, ($BottomEndRow - $EqHeight))
        [Int]$UpperEndRow   = $EqTopRow - 1

        Return @{
            UpperTopRow   = 6
            UpperEndRow   = $UpperEndRow
            LeftPaneWidth = $LeftPaneWidth
            EqTopRow      = $EqTopRow
            BottomEndRow  = $BottomEndRow
        }
    }

    [Void]ResizeUiComponents() {
        [Int]$BottomTopRow      = 6
        [Int]$BottomEndRow      = $this.LayoutHeight - 1
        [Int]$LeftPaneWidth     = [Int][Math]::Floor($this.LayoutWidth / 2)
        [Hashtable]$RadioBounds = $this.ComputeRadioLayoutBounds()

        $this.PlaybackPanel.Resize($this.LayoutWidth)
        $this.DirectoryPanel.Resize($BottomTopRow, $BottomEndRow, 1, $LeftPaneWidth)
        $this.PlaylistPanel.Resize($BottomTopRow, $BottomEndRow, ($LeftPaneWidth + 1), $this.LayoutWidth)
        $this.PodcastListPanel.Resize($BottomTopRow, $BottomEndRow, 1, $LeftPaneWidth)
        $this.PodcastEpisodePanel.Resize($BottomTopRow, $BottomEndRow, ($LeftPaneWidth + 1), $this.LayoutWidth)
        $this.RadioPlaybackPanel.Resize($this.LayoutWidth)
        $this.RadioBroadcastPanel.Resize($RadioBounds.UpperTopRow, $RadioBounds.UpperEndRow, 1, $RadioBounds.LeftPaneWidth)
        $this.RadioPlaylistPanel.Resize($RadioBounds.UpperTopRow, $RadioBounds.UpperEndRow, ($RadioBounds.LeftPaneWidth + 1), $this.LayoutWidth)
        $this.RadioEqualizerPanel.Resize($RadioBounds.EqTopRow, $RadioBounds.BottomEndRow, 1, $this.LayoutWidth)
        $this.PathModal.Resize($this.LayoutWidth, $this.LayoutHeight)
        $this.RadioPlaylistPickerModal.Resize($this.LayoutWidth, $this.LayoutHeight)
        $this.EqualizerModal.Resize($this.LayoutWidth, $this.LayoutHeight)
        $this.ThemeModal.Resize($this.LayoutWidth, $this.LayoutHeight)
        $this.HelpModal.Resize($this.LayoutWidth, $this.LayoutHeight)
        $this.OptionsModal.Resize($this.LayoutWidth, $this.LayoutHeight)
        $this.QuitConfirmModal.Resize($this.LayoutWidth, $this.LayoutHeight)
        $this.NoticeModal.Resize($this.LayoutWidth, $this.LayoutHeight)
        $this.PodcastSubscribeModal.Resize($this.LayoutWidth, $this.LayoutHeight)
        $this.VisualizerCanvas.Initialize($this.LayoutWidth, [Math]::Max(6, ($this.LayoutHeight - 1)), 1, 1)
        $this.PodcastFullscreenPanel.Resize($this.LayoutWidth, $this.LayoutHeight)
        $this.VisualizerTrackLabel.SetLayout([ATCoordinates]::new($this.LayoutHeight, 2), [Math]::Max(20, ($this.LayoutWidth - 2)))
        $this.FooterPanel.Resize($this.LayoutHeight, $this.LayoutWidth)
        $this.SyncAllPanelsFromState()
        $this.SyncVisualizerTrackLabel()
    }

    [Void]ApplyViewportLayout(
        [Int]$Width,
        [Int]$Height
    ) {
        $this.LastViewportWidth  = $Width
        $this.LastViewportHeight = $Height
        $this.LayoutWidth        = [Math]::Max($this.BufferSpec.BufferMinWidth.Value, $Width)
        $this.LayoutHeight       = [Math]::Max($this.BufferSpec.BufferMinHeight.Value, $Height)

        [ATCoordinates]::SetBounds(($this.LayoutHeight + 4), ($this.LayoutWidth + 4))
        $this.ResizeUiComponents()

        $this.PendingScreenClear = $true
    }

    [Void]UpdateOnAirIndicators() {
        If($null -EQ $this.RadioService) {
            Return
        }

        [Boolean]$OnAir    = $this.RadioService.IsOnAir()
        [Int]$Listeners    = $this.RadioService.GetActiveListenerCount()

        If($null -NE $this.PlaybackPanel) {
            $this.PlaybackPanel.SetOnAirIndicator($OnAir, $Listeners)
        }

        If($null -NE $this.RadioPlaybackPanel) {
            $this.RadioPlaybackPanel.SetOnAirIndicator($OnAir, $Listeners)
        }
    }

    [Void]BeforeStateUpdate(
        [Context]$Context
    ) {
        $this.CheckAndHandleViewportResize($Context)

        If(($Global:IsMacOS -EQ $true) -AND ($null -NE $this.NotificationService) -AND ([Console]::IsOutputRedirected -EQ $false)) {
            [String]$PendingOsc = $this.NotificationService.DequeuePendingTerminalSequence()

            If($PendingOsc.Length -GT 0) {
                Write-Host $PendingOsc -NoNewline
            }
        }

        If($null -NE $this.RadioService) {
            [Double]$Dt = ($null -NE $Context -AND $null -NE $Context.References[[SMState]::ContextDeltaTime]) ? [Double]$Context.References[[SMState]::ContextDeltaTime] : 0.0
            $this.RadioService.Poll($Dt)
            $this.UpdateOnAirIndicators()
        }
    }

    [Void]CheckAndHandleViewportResize(
        [Context]$Context
    ) {
        If(($null -EQ $this.AppState) -OR ($this.AppState.CurrentState -EQ 'PBStateShutdown')) {
            Return
        }

        [Hashtable]$Dims   = $this.GetViewportDimensions()
        [Int]$CurW         = $Dims.Width
        [Int]$CurH         = $Dims.Height
        [Boolean]$TooSmall = $this.Janitor.IsViewportBelowMinimum($CurW, $CurH, $this.BufferSpec)

        If($this.AppState.CurrentState -EQ 'PBStateInit') {
            $this.LastViewportWidth  = $CurW
            $this.LastViewportHeight = $CurH
            $this.IsBufferTooSmall   = $TooSmall

            If(($TooSmall -EQ $false) -AND (($CurW -NE $this.LayoutWidth) -OR ($CurH -NE $this.LayoutHeight))) {
                $this.ApplyViewportLayout($CurW, $CurH)
            }

            Return
        }

        If($TooSmall -EQ $true) {
            $this.LastViewportWidth  = $CurW
            $this.LastViewportHeight = $CurH
            $this.IsBufferTooSmall   = $true

            If($this.AppState.CurrentState -NE 'PBStateBufferTooSmall') {
                $this.SuspendedStateName   = $this.AppState.CurrentState
                $this.IsSuspendedForResize = $true
                $this.PendingScreenClear   = $true

                $this.AppState.Trigger('BufferTooSmall', $Context)
            }

            Return
        }

        If($this.AppState.CurrentState -EQ 'PBStateBufferTooSmall') {
            $this.IsBufferTooSmall = $false

            $this.ApplyViewportLayout($CurW, $CurH)

            [String]$TargetState = ($this.SuspendedStateName.Length -GT 0) ? $this.SuspendedStateName : 'PBStateMainPlayer'

            If($TargetState -EQ 'PBStateVisualizer') {
                If($this.MediaPlayer.IsStopped() -EQ $true) {
                    $this.IsSuspendedForResize = $false

                    If($this.VisualizerTrackLabel.IsActive() -EQ $true) {
                        $this.VisualizerTrackLabel.Deactivate($Context)
                    }

                    $this.FooterPanel.SetStatus('Playback stopped. Returned to Playlist Mode.')
                    $this.AppState.Trigger('Resume_PBStateMainPlayer', $Context)

                    Return
                } Elseif($this.MediaPlayer.IsEqualizerBypassedForCurrentTrack() -EQ $true) {
                    $this.IsSuspendedForResize = $false

                    If($this.VisualizerTrackLabel.IsActive() -EQ $true) {
                        $this.VisualizerTrackLabel.Deactivate($Context)
                    }

                    $this.OpenMidiVisualizerNotice($Context, 'Resume_PBStateNoticeModal')

                    Return
                }
            } Elseif($TargetState -EQ 'PBStatePodcastFullscreen') {
                If($null -NE $this.ArtworkRenderer) {
                    $this.ArtworkRenderer.Invalidate()
                }
            }

            $this.AppState.Trigger("Resume_$($TargetState)", $Context)

            Return
        }

        $this.LastViewportWidth  = $CurW
        $this.LastViewportHeight = $CurH
        $this.IsBufferTooSmall   = $false

        If(($CurW -NE $this.LayoutWidth) -OR ($CurH -NE $this.LayoutHeight)) {
            $this.ApplyViewportLayout($CurW, $CurH)
        }
    }

    [Void]InitializeUiComponents() {
        [Int]$BottomTopRow  = 6
        [Int]$BottomEndRow  = $this.LayoutHeight - 1
        [Int]$LeftPaneWidth = [Int][Math]::Floor($this.LayoutWidth / 2)

        $this.PlaybackPanel          = [UIPlaybackControlPanel]::new($this.LayoutWidth)
        $this.DirectoryPanel         = [UIDirectoryBrowserPanel]::new($BottomTopRow, $BottomEndRow, 1, $LeftPaneWidth)
        $this.PlaylistPanel          = [UIPlaylistPanel]::new($BottomTopRow, $BottomEndRow, ($LeftPaneWidth + 1), $this.LayoutWidth)
        $this.PodcastListPanel       = [UIPodcastListPanel]::new($BottomTopRow, $BottomEndRow, 1, $LeftPaneWidth)
        $this.PodcastEpisodePanel    = [UIPodcastEpisodePanel]::new($BottomTopRow, $BottomEndRow, ($LeftPaneWidth + 1), $this.LayoutWidth)

        [Hashtable]$RadioBounds      = $this.ComputeRadioLayoutBounds()
        $this.RadioPlaybackPanel     = [UIPlaybackControlPanel]::new($this.LayoutWidth)
        $this.RadioPlaybackPanel.SetBaseTitle('PSBoombox Radio')
        $this.RadioBroadcastPanel    = [UIRadioBroadcastPanel]::new($RadioBounds.UpperTopRow, $RadioBounds.UpperEndRow, 1, $RadioBounds.LeftPaneWidth)
        $this.RadioPlaylistPanel     = [UIPlaylistPanel]::new($RadioBounds.UpperTopRow, $RadioBounds.UpperEndRow, ($RadioBounds.LeftPaneWidth + 1), $this.LayoutWidth)
        $this.RadioEqualizerPanel    = [UIRadioEqualizerPanel]::new($RadioBounds.EqTopRow, $RadioBounds.BottomEndRow, 1, $this.LayoutWidth)

        $this.PathModal                = [UIPathInputModal]::new($this.LayoutWidth, $this.LayoutHeight)
        $this.RadioPlaylistPickerModal = [UIRadioPlaylistPickerModal]::new($this.LayoutWidth, $this.LayoutHeight)
        $this.EqualizerModal           = [UIEqualizerModal]::new($this.LayoutWidth, $this.LayoutHeight)
        $this.ThemeModal             = [UIThemeModal]::new($this.LayoutWidth, $this.LayoutHeight)
        $this.HelpModal              = [UIHelpModal]::new($this.LayoutWidth, $this.LayoutHeight)
        $this.OptionsModal           = [UIOptionsModal]::new($this.LayoutWidth, $this.LayoutHeight)
        $this.QuitConfirmModal       = [UIQuitConfirmModal]::new($this.LayoutWidth, $this.LayoutHeight)
        $this.NoticeModal            = [UINoticeModal]::new($this.LayoutWidth, $this.LayoutHeight)
        $this.PodcastSubscribeModal  = [UIPodcastSubscribeModal]::new($this.LayoutWidth, $this.LayoutHeight)
        $this.VisualizerCanvas       = [UIVisualizerCanvas]::new($this.LayoutWidth, [Math]::Max(6, ($this.LayoutHeight - 1)), 1, 1)
        $this.ArtworkRenderer        = [UITerminalArtworkRenderer]::new($this.TerminalGraphicsCapabilities, $this.PodcastService.CacheService)
        $this.PodcastFullscreenPanel = [UIPodcastFullscreenPanel]::new($this.LayoutWidth, $this.LayoutHeight, $this.VisualizerCanvas, $this.ArtworkRenderer)
        $this.Visualizers            = [List[UIVisualizerBase]]::new()
        $this.Visualizers.Add([UIVisualizerSpectrum]::new())
        $this.Visualizers.Add([UIVisualizerMirror]::new())
        $this.Visualizers.Add([UIVisualizerOscilloscope]::new())
        $this.Visualizers.Add([UIVisualizerRadialPulse]::new())
        $this.Visualizers.Add([UIVisualizerWaterfall]::new())
        $this.Visualizers.Add([UIVisualizerSpringMeadow]::new())
        $this.Visualizers.Add([UIVisualizerFlowerGarden]::new())
        $this.Visualizers.Add([UIVisualizerBeachVolleyball]::new())
        $this.Visualizers.Add([UIVisualizerOceanWaves]::new())
        $this.Visualizers.Add([UIVisualizerAutumnPath]::new())
        $this.Visualizers.Add([UIVisualizerAutumnBikeRide]::new())
        $this.Visualizers.Add([UIVisualizerChristmasTree]::new())
        $this.Visualizers.Add([UIVisualizerWinterCabin]::new())
        $this.Visualizers.Add([UIVisualizerFireplace]::new())
        $this.Visualizers.Add([UIVisualizerRudolph]::new())
        $this.Visualizers.Add([UIVisualizerSantaSleigh]::new())
        $this.ActiveVisualizerIndex = 0
        $this.VisualizerTrackLabel  = [UILabel]::new('', [ATCoordinates]::new($this.LayoutHeight, 2), [ColorLibrary]::BoomboxVizTrackLabel, [Math]::Max(20, ($this.LayoutWidth - 2)))
        $this.FooterPanel           = [UIStatusFooterPanel]::new($this.LayoutHeight, $this.LayoutWidth)

        [BoomboxCore]$SelfCore = $this

        $this.PlaybackPanel.OnPrevClicked = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.PlayPreviousTrack()
        }.GetNewClosure()

        $this.PlaybackPanel.OnPlayPauseClicked = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.TogglePlayPause()
        }.GetNewClosure()

        $this.PlaybackPanel.OnStopClicked = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.StopPlayback()
        }.GetNewClosure()

        $this.PlaybackPanel.OnNextClicked = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.PlayNextTrack($true)
        }.GetNewClosure()

        $this.PlaybackPanel.OnRepeatClicked = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.CycleRepeatMode()
        }.GetNewClosure()

        $this.PlaybackPanel.OnShuffleClicked = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.ToggleShuffle()
        }.GetNewClosure()

        $this.PlaybackPanel.Scrubber.OnSeekRequested = {
            Param(
                [Int]$DeltaMs
            )

            $SelfCore.SeekRelative($DeltaMs)
        }.GetNewClosure()

        $this.PlaybackPanel.VolumeControl.OnVolumeChanged = {
            Param(
                [Int]$NewPercent
            )

            $SelfCore.SetVolume($NewPercent)
        }.GetNewClosure()

        $this.PlaybackPanel.VolumeControl.OnMuteToggled = {
            Param(
                [Boolean]$Muted
            )

            $SelfCore.SetMuted($Muted)
        }.GetNewClosure()

        $this.DirectoryPanel.DirectoryList.OnActivate = {
            Param(
                [UIList]$SourceList,
                [Context]$ActionContext
            )

            $SelfCore.ActivateSelectedDirectoryEntry()
        }.GetNewClosure()

        $this.PlaylistPanel.PlaylistList.OnActivate = {
            Param(
                [UIList]$SourceList,
                [Context]$ActionContext
            )

            $SelfCore.PlaySelectedPlaylistItem()
        }.GetNewClosure()

        $this.MediaPlayer.OnTrackEnded = {
            Param(
                [MMMediaPlayer]$Player
            )

            $SelfCore.HandleTrackEnded()
        }.GetNewClosure()

        $this.MediaPlayer.OnError = {
            Param(
                [String]$ErrorMsg
            )

            $SelfCore.FooterPanel.SetError($ErrorMsg)
        }.GetNewClosure()

        $this.EqualizerService.OnEqualizerChanged = {
            Param(
                [MMEqualizerService]$EqService
            )

            $SelfCore.MediaPlayer.ApplyEqualizerFromService()
            $SelfCore.PlaybackPanel.SyncFromPlayer($SelfCore.MediaPlayer, $SelfCore.Playlist)
        }.GetNewClosure()

        $this.EqualizerModal.OnToggleEq = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.ToggleEqualizer()
        }.GetNewClosure()

        $this.EqualizerModal.OnCyclePreset = {
            Param(
                [Int]$Direction
            )

            $SelfCore.CycleEqualizerPreset($Direction)
        }.GetNewClosure()

        $this.EqualizerModal.OnPreampChanged = {
            Param(
                [Int]$GainDb
            )

            $SelfCore.SetEqualizerPreamp($GainDb)
        }.GetNewClosure()

        $this.EqualizerModal.OnBandChanged = {
            Param(
                [Int]$BandIndex,
                [Int]$GainDb
            )

            $SelfCore.SetEqualizerBand($BandIndex, $GainDb)
        }.GetNewClosure()

        $this.EqualizerModal.OnSavePreset = {
            Param(
                [String]$PresetName
            )

            Return $SelfCore.SaveEqualizerUserPreset($PresetName)
        }.GetNewClosure()

        $this.EqualizerModal.OnDeletePreset = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.DeleteActiveEqualizerPreset()
        }.GetNewClosure()

        $this.EqualizerModal.OnResetFlat = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.ResetEqualizerFlat()
        }.GetNewClosure()

        $this.EqualizerModal.OnCloseRequested = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.TriggerCloseModal('CloseEqualizer', [Context]::new(@{ [SMState]::ContextBoomboxCore = $SelfCore }))
        }.GetNewClosure()

        $this.ThemeService.OnThemeChanged = {
            Param(
                [UIThemeService]$ChangedService
            )

            $SelfCore.RefreshAllForThemeChange()
        }.GetNewClosure()

        $this.ThemeModal.OnThemePreview = {
            Param(
                [UIThemeDefinition]$PreviewTheme
            )

            If($null -NE $PreviewTheme) {
                $SelfCore.ThemeService.ApplyTheme($PreviewTheme, $false)
                $SelfCore.FooterPanel.SetStatus("Theme preview: $($PreviewTheme.Name)")
            }
        }.GetNewClosure()

        $this.ThemeModal.OnThemeApply = {
            Param(
                [UIThemeDefinition]$SelectedTheme
            )

            If($null -NE $SelectedTheme) {
                $SelfCore.ThemeService.ApplyTheme($SelectedTheme, $true)
                $SelfCore.FooterPanel.SetStatus("Theme applied: $($SelectedTheme.Name)")
            }

            $SelfCore.TriggerCloseModal('CloseThemeSelector', [Context]::new(@{ [SMState]::ContextBoomboxCore = $SelfCore }))
        }.GetNewClosure()

        $this.ThemeModal.OnThemeCancel = {
            Param(
                [Context]$CancelContext
            )

            [PBStateThemeSelector]$ThemeState = $SelfCore.AppState.States['PBStateThemeSelector'] -AS [PBStateThemeSelector]

            If(($null -NE $ThemeState) -AND ($null -NE $ThemeState.OriginalTheme)) {
                $SelfCore.ThemeService.ApplyTheme($ThemeState.OriginalTheme, $false)
            }

            $SelfCore.FooterPanel.SetStatus("Theme change cancelled ($($SelfCore.ThemeService.ActiveThemeName))")
            $SelfCore.TriggerCloseModal('CloseThemeSelector', [Context]::new(@{ [SMState]::ContextBoomboxCore = $SelfCore }))
        }.GetNewClosure()

        $this.HelpModal.OnCloseRequested = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.FooterPanel.SetStatus('Ready')
            $SelfCore.TriggerCloseModal('CloseHelp', [Context]::new(@{ [SMState]::ContextBoomboxCore = $SelfCore }))
        }.GetNewClosure()

        $this.OptionsModal.OnSaveRequested = {
            Param(
                [Hashtable]$DraftOptions,
                [Context]$ActionContext
            )

            $SelfCore.ApplyOptionsSave($DraftOptions, 'Prompt', $ActionContext)
        }.GetNewClosure()

        $this.OptionsModal.OnRelocationDecision = {
            Param(
                [Hashtable]$DraftOptions,
                [String]$Decision,
                [Context]$ActionContext
            )

            $SelfCore.ApplyOptionsSave($DraftOptions, $Decision, $ActionContext)
        }.GetNewClosure()

        $this.OptionsModal.OnCancelRequested = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.FooterPanel.SetStatus('Options cancelled')
            $SelfCore.TriggerCloseModal('CloseOptions', [Context]::new(@{ [SMState]::ContextBoomboxCore = $SelfCore }))
        }.GetNewClosure()

        $this.QuitConfirmModal.OnConfirmQuit = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.AppState.Trigger('Quit', [Context]::new(@{ [SMState]::ContextBoomboxCore = $SelfCore }))
        }.GetNewClosure()

        $this.QuitConfirmModal.OnCancelQuit = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.CancelQuitPrompt($ActionContext)
        }.GetNewClosure()

        $this.PodcastListPanel.PodcastList.OnSelectionChanged = {
            Param(
                [UIList]$SourceList
            )

            If($SelfCore.SuppressPodcastSelectionSync -EQ $false) {
                $SelfCore.SyncPodcastEpisodesFromSelection()
            }
        }.GetNewClosure()

        $this.PodcastService.OnSubscriptionUpdated = {
            Param(
                [Hashtable]$ParseResult,
                [Boolean]$WasRefresh
            )

            [MMPodcastFeed]$Feed = $ParseResult.Feed
            [String]$Msg         = ($WasRefresh -EQ $true) ? "Refreshed '$($Feed.Title)' ($($Feed.Episodes.Count) episodes)" : "Subscribed to '$($Feed.Title)' ($($Feed.Episodes.Count) episodes)"

            If(($ParseResult.SkippedVideoCount -GT 0) -OR ($ParseResult.SkippedUnsupportedAudioCount -GT 0)) {
                [List[String]]$SkipParts = [List[String]]::new()

                If($ParseResult.SkippedVideoCount -GT 0) {
                    $SkipParts.Add("$($ParseResult.SkippedVideoCount) video")
                }

                If($ParseResult.SkippedUnsupportedAudioCount -GT 0) {
                    $SkipParts.Add("$($ParseResult.SkippedUnsupportedAudioCount) unsupported")
                }

                $Msg += "; skipped $($SkipParts -join ', ')"
            }

            $SelfCore.FooterPanel.SetStatus($Msg)
            $SelfCore.SyncPodcastPanelsFromState($Feed.Id)

            If($SelfCore.AppState.CurrentState -EQ 'PBStatePodcastSubscribe') {
                $SelfCore.AppState.Trigger('ClosePodcastSubscribe', [Context]::new(@{ [SMState]::ContextBoomboxCore = $SelfCore }))
            }
        }.GetNewClosure()

        $this.PodcastService.OnSubscribeFailed = {
            Param(
                [String]$ErrMsg,
                [Boolean]$WasRefresh
            )

            If($SelfCore.AppState.CurrentState -EQ 'PBStatePodcastSubscribe') {
                $SelfCore.PodcastSubscribeModal.SetErrorStatus($ErrMsg)
            }

            $SelfCore.FooterPanel.SetError($ErrMsg)
        }.GetNewClosure()

        $this.PodcastService.OnSearchCompleted = {
            Param(
                [List[MMPodcastSearchResult]]$Results,
                [String]$Query
            )

            $SelfCore.PodcastSubscribeModal.SetSearchResults($Results, $Query)
            $SelfCore.FooterPanel.SetStatus("Podcast search '$($Query)': $($Results.Count) result(s)")
        }.GetNewClosure()

        $this.PodcastService.OnSearchFailed = {
            Param(
                [String]$ErrMsg
            )

            If($SelfCore.AppState.CurrentState -EQ 'PBStatePodcastSubscribe') {
                $SelfCore.PodcastSubscribeModal.SetErrorStatus($ErrMsg)
            }

            $SelfCore.FooterPanel.SetError($ErrMsg)
        }.GetNewClosure()

        $this.PodcastService.OnArtworkCached = {
            Param(
                [MMPodcastFeed]$Feed,
                [String]$ArtPath
            )

            If(($null -NE $SelfCore.ArtworkRenderer) -AND ($null -NE $SelfCore.PodcastFullscreenPanel) -AND ($ArtPath.Length -GT 0)) {
                $SelfCore.ArtworkRenderer.PrecomputeArtwork(
                    $ArtPath,
                    $SelfCore.PodcastFullscreenPanel.ArtCellCols,
                    $SelfCore.PodcastFullscreenPanel.ArtCellRows
                )
            }

            If($SelfCore.AppState.CurrentState -EQ 'PBStatePodcastFullscreen') {
                $SelfCore.SyncPodcastFullscreenFromState()
            }
        }.GetNewClosure()

        $this.PodcastService.OnStreamResolved = {
            Param(
                [MMPodcastEpisode]$Episode,
                [String]$ResolvedUrl
            )

            $SelfCore.StartPodcastEpisodePlayback($Episode, $ResolvedUrl, $false)
        }.GetNewClosure()

        $this.PodcastService.OnStreamResolveFailed = {
            Param(
                [MMPodcastEpisode]$Episode,
                [String]$ErrMsg
            )

            $SelfCore.FooterPanel.SetError("Stream failed: $($ErrMsg) (Press D to download locally.)")
        }.GetNewClosure()

        $this.PodcastService.OnDownloadProgress = {
            Param(
                [MMPodcastEpisode]$Episode,
                [Int]$Percent,
                [Int64]$BytesRec,
                [Int64]$TotalBytes
            )

            [String]$RawTitle = ($null -NE $Episode) ? $Episode.Title : 'episode'
            [String]$Title    = $SelfCore.TruncateDisplayText($RawTitle, 32)
            $SelfCore.FooterPanel.SetStatus("Downloading '$($Title)'... $($Percent)%")
        }.GetNewClosure()

        $this.PodcastService.OnDownloadCompleted = {
            Param(
                [MMPodcastEpisode]$Episode
            )

            If($null -NE $Episode) {
                $SelfCore.PodcastService.HydrateEpisodeRuntimeFields($Episode)
            }

            $SelfCore.SyncPodcastPanelsFromState('')
            $SelfCore.FooterPanel.SetStatus("Downloaded '$($Episode.Title)' to $($Episode.LocalFilePath)")
        }.GetNewClosure()

        $this.PodcastService.OnDownloadFailed = {
            Param(
                [MMPodcastEpisode]$Episode,
                [String]$ErrMsg
            )

            $SelfCore.FooterPanel.SetError("Download failed: $($ErrMsg)")
        }.GetNewClosure()

        $this.PodcastService.OnRefreshProgress = {
            Param(
                [Int]$OkCount,
                [Int]$FailCount
            )

            $SelfCore.FooterPanel.SetStatus("Refreshed $($OkCount) feed(s) ($($FailCount) failed)")
            $SelfCore.SyncPodcastPanelsFromState('')
        }.GetNewClosure()

        # RADIO MODE EVENT WIRING (DECOUPLED FROM LOCAL PLAYBACK)
        $this.RadioService.OnStateChanged = {
            Param(
                [MMRadioService]$ChangedRadio
            )

            $SelfCore.UpdateOnAirIndicators()
            $SelfCore.SyncRadioPanelsFromState()
        }.GetNewClosure()

        $this.RadioService.OnStatusMessage = {
            Param(
                [String]$Msg
            )

            $SelfCore.FooterPanel.SetStatus($Msg)
        }.GetNewClosure()

        $this.RadioService.OnError = {
            Param(
                [String]$ErrMsg
            )

            $SelfCore.FooterPanel.SetError($ErrMsg)
        }.GetNewClosure()

        $this.RadioPlaybackPanel.OnPrevClicked = {
            Param(
                [Context]$ActionContext
            )

            $null = $SelfCore.RadioService.PlayPrevious()
        }.GetNewClosure()

        $this.RadioPlaybackPanel.OnPlayPauseClicked = {
            Param(
                [Context]$ActionContext
            )

            $null = $SelfCore.RadioService.PlayOrTogglePause()
        }.GetNewClosure()

        $this.RadioPlaybackPanel.OnStopClicked = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.RadioService.Stop()
        }.GetNewClosure()

        $this.RadioPlaybackPanel.OnNextClicked = {
            Param(
                [Context]$ActionContext
            )

            $null = $SelfCore.RadioService.PlayNext($true)
        }.GetNewClosure()

        $this.RadioPlaybackPanel.OnRepeatClicked = {
            Param(
                [Context]$ActionContext
            )

            $null = $SelfCore.RadioService.CycleRepeatMode()
        }.GetNewClosure()

        $this.RadioPlaybackPanel.OnShuffleClicked = {
            Param(
                [Context]$ActionContext
            )

            $null = $SelfCore.RadioService.ToggleShuffle()
        }.GetNewClosure()

        $this.RadioPlaybackPanel.Scrubber.OnSeekRequested = {
            Param(
                [Int]$DeltaMs
            )

            $null = $SelfCore.RadioService.SeekRelative($DeltaMs)
        }.GetNewClosure()

        $this.RadioPlaybackPanel.VolumeControl.OnVolumeChanged = {
            Param(
                [Int]$NewPercent
            )

            $SelfCore.RadioService.SetVolume($NewPercent)
        }.GetNewClosure()

        $this.RadioPlaybackPanel.VolumeControl.OnMuteToggled = {
            Param(
                [Boolean]$Muted
            )

            $SelfCore.RadioService.SetMuted($Muted)
        }.GetNewClosure()

        $this.RadioBroadcastPanel.OnToggleBroadcast = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.ToggleRadioBroadcast()
        }.GetNewClosure()

        $this.RadioBroadcastPanel.OnLoadPlaylist = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.OpenRadioPlaylistPrompt($ActionContext)
        }.GetNewClosure()

        $this.RadioPlaylistPanel.PlaylistList.OnActivate = {
            Param(
                [UIList]$SourceList,
                [Context]$ActionContext
            )

            $SelfCore.PlaySelectedRadioPlaylistItem()
        }.GetNewClosure()

        $this.RadioEqualizerPanel.OnToggleEq = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.ToggleRadioEqualizer()
        }.GetNewClosure()

        $this.RadioEqualizerPanel.OnCyclePreset = {
            Param(
                [Int]$Direction
            )

            $SelfCore.CycleRadioEqualizerPreset($Direction)
        }.GetNewClosure()

        $this.RadioEqualizerPanel.OnPreampChanged = {
            Param(
                [Int]$GainDb
            )

            $SelfCore.SetRadioEqualizerPreamp($GainDb)
        }.GetNewClosure()

        $this.RadioEqualizerPanel.OnBandChanged = {
            Param(
                [Int]$BandIndex,
                [Int]$GainDb
            )

            $SelfCore.SetRadioEqualizerBand($BandIndex, $GainDb)
        }.GetNewClosure()

        $this.RadioEqualizerPanel.OnSavePreset = {
            Param(
                [String]$PresetName
            )

            Return $SelfCore.SaveRadioEqualizerUserPreset($PresetName)
        }.GetNewClosure()

        $this.RadioEqualizerPanel.OnDeletePreset = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.DeleteActiveRadioEqualizerPreset()
        }.GetNewClosure()

        $this.RadioEqualizerPanel.OnResetFlat = {
            Param(
                [Context]$ActionContext
            )

            $SelfCore.ResetRadioEqualizerFlat()
        }.GetNewClosure()
    }

    [Void]RefreshAllForThemeChange() {
        [TrueColor]$CanvasBg = ([ColorLibrary]::UseThemeBackground -EQ $true) ? [ColorLibrary]::ThemeBackground : $null

        $this.VisualizerCanvas.SetBackgroundColor($CanvasBg)

        Foreach($Viz in $this.Visualizers) {
            If($null -NE $Viz) {
                $Viz.RefreshPalette()
            }
        }

        $this.SyncAllPanelsFromState()
        $this.PlaybackPanel.SetAllElementsDirty()
        $this.DirectoryPanel.SetAllElementsDirty()
        $this.PlaylistPanel.SetAllElementsDirty()
        $this.PodcastListPanel.SetAllElementsDirty()
        $this.PodcastEpisodePanel.SetAllElementsDirty()
        $this.RadioPlaybackPanel.SetAllElementsDirty()
        $this.RadioBroadcastPanel.SetAllElementsDirty()
        $this.RadioPlaylistPanel.SetAllElementsDirty()
        $this.RadioEqualizerPanel.SetAllElementsDirty()
        $this.PathModal.SetAllElementsDirty()
        $this.RadioPlaylistPickerModal.MarkAllDirtyForThemeChange()
        $this.EqualizerModal.SetAllElementsDirty()
        $this.ThemeModal.MarkAllDirtyForThemeChange()
        $this.HelpModal.MarkAllDirtyForThemeChange()
        $this.OptionsModal.MarkAllDirtyForThemeChange()
        $this.QuitConfirmModal.MarkAllDirtyForThemeChange()
        $this.NoticeModal.SetAllElementsDirty()
        $this.PodcastSubscribeModal.SetAllElementsDirty()
        $this.PodcastFullscreenPanel.Dirty = $true

        If($null -NE $this.ArtworkRenderer) {
            $this.ArtworkRenderer.Invalidate()
        }

        $this.FooterPanel.SetAllElementsDirty()

        $this.VisualizerTrackLabel.Dirty = $true
        $this.PendingScreenClear         = $true
    }

    [Void]InitializeStates() {
        If(($null -NE $this.ArtworkRenderer) -AND ($null -NE $this.TerminalGraphicsCapabilities)) {
            $this.ArtworkRenderer.ApplyCapabilities($this.TerminalGraphicsCapabilities)
        }

        $this.AppState = [SMStateMachine]::new('PBStateInit')

        $this.AppState.AddStates(@(
            [PBStateInit]::new(),
            [PBStateMainPlayer]::new(),
            [PBStatePodcastPlayer]::new(),
            [PBStatePodcastSubscribe]::new(),
            [PBStatePodcastFullscreen]::new(),
            [PBStateRadioPlayer]::new(),
            [PBStateRadioPlaylistPrompt]::new(),
            [PBStateDirectoryPrompt]::new(),
            [PBStatePlaylistSavePrompt]::new(),
            [PBStateEqualizer]::new(),
            [PBStateThemeSelector]::new(),
            [PBStateHelp]::new(),
            [PBStateOptions]::new(),
            [PBStateQuitConfirm]::new(),
            [PBStateNoticeModal]::new(),
            [PBStateVisualizer]::new(),
            [PBStateBufferTooSmall]::new(),
            [PBStateShutdown]::new()
        ))

        $this.AppState.AddTransitions(@(
            [SMTransition]::new('PBStateInit', 'Ready', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateInit', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateInit', 'FatalError', 'PBStateShutdown'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenPodcastMode', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenRadioMode', 'PBStateRadioPlayer'),
            [SMTransition]::new('PBStatePodcastPlayer', 'ClosePodcastMode', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStatePodcastPlayer', 'OpenRadioMode', 'PBStateRadioPlayer'),
            [SMTransition]::new('PBStateRadioPlayer', 'OpenMainPlayer', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateRadioPlayer', 'OpenRadioPlaylistPrompt', 'PBStateRadioPlaylistPrompt'),
            [SMTransition]::new('PBStateRadioPlaylistPrompt', 'CloseRadioPlaylistPromptToRadio', 'PBStateRadioPlayer'),
            [SMTransition]::new('PBStateRadioPlaylistPrompt', 'CloseRadioPlaylistPromptToMain', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateRadioPlaylistPrompt', 'CloseRadioPlaylistPromptToPodcast', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStateRadioPlayer', 'OpenHelp', 'PBStateHelp'),
            [SMTransition]::new('PBStateHelp', 'CloseHelpToRadio', 'PBStateRadioPlayer'),
            [SMTransition]::new('PBStateRadioPlayer', 'OpenOptions', 'PBStateOptions'),
            [SMTransition]::new('PBStateOptions', 'CloseOptionsToRadio', 'PBStateRadioPlayer'),
            [SMTransition]::new('PBStateRadioPlayer', 'OpenThemeSelector', 'PBStateThemeSelector'),
            [SMTransition]::new('PBStateThemeSelector', 'CloseThemeSelectorToRadio', 'PBStateRadioPlayer'),
            [SMTransition]::new('PBStateRadioPlayer', 'OpenNoticeModal', 'PBStateNoticeModal'),
            [SMTransition]::new('PBStateNoticeModal', 'CloseNoticeModalToRadio', 'PBStateRadioPlayer'),
            [SMTransition]::new('PBStateRadioPlayer', 'OpenQuitConfirm', 'PBStateQuitConfirm'),
            [SMTransition]::new('PBStateRadioPlayer', 'Quit', 'PBStateShutdown'),
            [SMTransition]::new('PBStatePodcastPlayer', 'OpenPodcastSubscribe', 'PBStatePodcastSubscribe'),
            [SMTransition]::new('PBStatePodcastSubscribe', 'ClosePodcastSubscribe', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStatePodcastPlayer', 'OpenPodcastFullscreen', 'PBStatePodcastFullscreen'),
            [SMTransition]::new('PBStatePodcastFullscreen', 'ClosePodcastFullscreen', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStatePodcastFullscreen', 'OpenQuitConfirm', 'PBStateQuitConfirm'),
            [SMTransition]::new('PBStatePodcastFullscreen', 'Quit', 'PBStateShutdown'),
            [SMTransition]::new('PBStatePodcastPlayer', 'OpenEqualizer', 'PBStateEqualizer'),
            [SMTransition]::new('PBStateEqualizer', 'CloseEqualizerToPodcast', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStatePodcastPlayer', 'OpenThemeSelector', 'PBStateThemeSelector'),
            [SMTransition]::new('PBStateThemeSelector', 'CloseThemeSelectorToPodcast', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStatePodcastPlayer', 'OpenHelp', 'PBStateHelp'),
            [SMTransition]::new('PBStateHelp', 'CloseHelpToPodcast', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStatePodcastPlayer', 'OpenOptions', 'PBStateOptions'),
            [SMTransition]::new('PBStateOptions', 'CloseOptionsToPodcast', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStatePodcastPlayer', 'OpenNoticeModal', 'PBStateNoticeModal'),
            [SMTransition]::new('PBStateNoticeModal', 'CloseNoticeModalToPodcast', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStatePodcastPlayer', 'OpenQuitConfirm', 'PBStateQuitConfirm'),
            [SMTransition]::new('PBStatePodcastPlayer', 'Quit', 'PBStateShutdown'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenDirectoryPrompt', 'PBStateDirectoryPrompt'),
            [SMTransition]::new('PBStateDirectoryPrompt', 'CloseDirectoryPrompt', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenSavePlaylistPrompt', 'PBStatePlaylistSavePrompt'),
            [SMTransition]::new('PBStatePlaylistSavePrompt', 'CloseSavePlaylistPrompt', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenEqualizer', 'PBStateEqualizer'),
            [SMTransition]::new('PBStateEqualizer', 'CloseEqualizer', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenThemeSelector', 'PBStateThemeSelector'),
            [SMTransition]::new('PBStateThemeSelector', 'CloseThemeSelector', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenHelp', 'PBStateHelp'),
            [SMTransition]::new('PBStateHelp', 'CloseHelp', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenOptions', 'PBStateOptions'),
            [SMTransition]::new('PBStateOptions', 'CloseOptions', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenNoticeModal', 'PBStateNoticeModal'),
            [SMTransition]::new('PBStateNoticeModal', 'CloseNoticeModal', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateNoticeModal', 'Quit', 'PBStateShutdown'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenVisualizer', 'PBStateVisualizer'),
            [SMTransition]::new('PBStateVisualizer', 'CloseVisualizer', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateVisualizer', 'VisualizerToNoticeModal', 'PBStateNoticeModal'),
            [SMTransition]::new('PBStateVisualizer', 'OpenQuitConfirm', 'PBStateQuitConfirm'),
            [SMTransition]::new('PBStateVisualizer', 'Quit', 'PBStateShutdown'),
            [SMTransition]::new('PBStateMainPlayer', 'OpenQuitConfirm', 'PBStateQuitConfirm'),
            [SMTransition]::new('PBStateMainPlayer', 'Quit', 'PBStateShutdown'),
            [SMTransition]::new('PBStateQuitConfirm', 'Quit', 'PBStateShutdown'),
            [SMTransition]::new('PBStateQuitConfirm', 'CloseQuitConfirmToMain', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateQuitConfirm', 'CloseQuitConfirmToPodcast', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStateQuitConfirm', 'CloseQuitConfirmToRadio', 'PBStateRadioPlayer'),
            [SMTransition]::new('PBStateQuitConfirm', 'CloseQuitConfirmToVisualizer', 'PBStateVisualizer'),
            [SMTransition]::new('PBStateQuitConfirm', 'CloseQuitConfirmToPodcastFullscreen', 'PBStatePodcastFullscreen'),
            [SMTransition]::new('PBStateMainPlayer', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStatePodcastPlayer', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStatePodcastSubscribe', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStatePodcastFullscreen', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateRadioPlayer', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateRadioPlaylistPrompt', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateDirectoryPrompt', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStatePlaylistSavePrompt', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateEqualizer', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateThemeSelector', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateHelp', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateOptions', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateQuitConfirm', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateNoticeModal', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateVisualizer', 'BufferTooSmall', 'PBStateBufferTooSmall'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateMainPlayer', 'PBStateMainPlayer'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStatePodcastPlayer', 'PBStatePodcastPlayer'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStatePodcastSubscribe', 'PBStatePodcastSubscribe'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStatePodcastFullscreen', 'PBStatePodcastFullscreen'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateRadioPlayer', 'PBStateRadioPlayer'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateRadioPlaylistPrompt', 'PBStateRadioPlaylistPrompt'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateDirectoryPrompt', 'PBStateDirectoryPrompt'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStatePlaylistSavePrompt', 'PBStatePlaylistSavePrompt'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateEqualizer', 'PBStateEqualizer'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateThemeSelector', 'PBStateThemeSelector'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateHelp', 'PBStateHelp'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateOptions', 'PBStateOptions'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateQuitConfirm', 'PBStateQuitConfirm'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateNoticeModal', 'PBStateNoticeModal'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Resume_PBStateVisualizer', 'PBStateVisualizer'),
            [SMTransition]::new('PBStateBufferTooSmall', 'Quit', 'PBStateShutdown')
        ))
    }

    [String]GetCurrentPlayingPath() {
        If(($null -NE $this.MediaPlayer.CurrentTrack) -AND ($this.MediaPlayer.IsStopped() -EQ $false)) {
            Return $this.MediaPlayer.CurrentTrack.FullPath
        }

        Return ''
    }

    [Void]SetPrimaryPanelsDirty() {
        If($this.ActivePrimaryMode -EQ 'PBStateRadioPlayer') {
            $this.RadioPlaybackPanel.SetAllElementsDirty()
            $this.RadioBroadcastPanel.SetAllElementsDirty()
            $this.RadioPlaylistPanel.SetAllElementsDirty()
            $this.RadioEqualizerPanel.SetAllElementsDirty()
        } Else {
            $this.PlaybackPanel.SetAllElementsDirty()

            If($this.ActivePrimaryMode -EQ 'PBStatePodcastPlayer') {
                $this.PodcastListPanel.SetAllElementsDirty()
                $this.PodcastEpisodePanel.SetAllElementsDirty()
            } Else {
                $this.DirectoryPanel.SetAllElementsDirty()
                $this.PlaylistPanel.SetAllElementsDirty()
            }
        }

        $this.FooterPanel.SetAllElementsDirty()
    }

    [Void]PreparePrimaryPanelsForModal(
        [Context]$Context,
        [Boolean]$DeactivatePanels
    ) {
        If($this.ActivePrimaryMode -EQ 'PBStateRadioPlayer') {
            $this.RadioPlaybackPanel.UnfocusAllElements($Context)
            $this.RadioBroadcastPanel.UnfocusAllElements($Context)
            $this.RadioPlaylistPanel.UnfocusAllElements($Context)
            $this.RadioEqualizerPanel.UnfocusAllElements($Context)

            If($DeactivatePanels -EQ $true) {
                $this.RadioPlaybackPanel.Deactivate($Context)
                $this.RadioBroadcastPanel.Deactivate($Context)
                $this.RadioPlaylistPanel.Deactivate($Context)
                $this.RadioEqualizerPanel.Deactivate($Context)
            } Else {
                $this.RadioPlaybackPanel.SetFocusedBorderHighlight($false)
                $this.RadioBroadcastPanel.SetFocusedBorderHighlight($false)
                $this.RadioPlaylistPanel.SetFocusedBorderHighlight($false)
                $this.RadioEqualizerPanel.SetFocusedBorderHighlight($false)
                $this.SetPrimaryPanelsDirty()
            }

            Return
        }

        $this.PlaybackPanel.UnfocusAllElements($Context)

        If($this.ActivePrimaryMode -EQ 'PBStatePodcastPlayer') {
            $this.PodcastListPanel.UnfocusAllElements($Context)
            $this.PodcastEpisodePanel.UnfocusAllElements($Context)

            If($DeactivatePanels -EQ $true) {
                $this.PlaybackPanel.Deactivate($Context)
                $this.PodcastListPanel.Deactivate($Context)
                $this.PodcastEpisodePanel.Deactivate($Context)
            } Else {
                $this.PlaybackPanel.SetFocusedBorderHighlight($false)
                $this.PodcastListPanel.SetFocusedBorderHighlight($false)
                $this.PodcastEpisodePanel.SetFocusedBorderHighlight($false)
                $this.SetPrimaryPanelsDirty()
            }
        } Else {
            $this.DirectoryPanel.UnfocusAllElements($Context)
            $this.PlaylistPanel.UnfocusAllElements($Context)

            If($DeactivatePanels -EQ $true) {
                $this.PlaybackPanel.Deactivate($Context)
                $this.DirectoryPanel.Deactivate($Context)
                $this.PlaylistPanel.Deactivate($Context)
            } Else {
                $this.PlaybackPanel.SetFocusedBorderHighlight($false)
                $this.DirectoryPanel.SetFocusedBorderHighlight($false)
                $this.PlaylistPanel.SetFocusedBorderHighlight($false)
                $this.SetPrimaryPanelsDirty()
            }
        }
    }

    [Void]DrawPrimaryPanels() {
        If($this.ActivePrimaryMode -EQ 'PBStateRadioPlayer') {
            $this.RadioPlaybackPanel.Draw()
            $this.RadioBroadcastPanel.Draw()
            $this.RadioPlaylistPanel.Draw()
            $this.RadioEqualizerPanel.Draw()

            Return
        }

        $this.PlaybackPanel.Draw()

        If($this.ActivePrimaryMode -EQ 'PBStatePodcastPlayer') {
            $this.PodcastListPanel.Draw()
            $this.PodcastEpisodePanel.Draw()
        } Else {
            $this.DirectoryPanel.Draw()
            $this.PlaylistPanel.Draw()
        }
    }

    [Void]TriggerCloseModal(
        [String]$BaseCloseTransition,
        [Context]$Context
    ) {
        [String]$ResolvedTransition = $BaseCloseTransition

        If($this.ActivePrimaryMode -EQ 'PBStatePodcastPlayer') {
            $ResolvedTransition = "$($BaseCloseTransition)ToPodcast"
        } Elseif($this.ActivePrimaryMode -EQ 'PBStateRadioPlayer') {
            $ResolvedTransition = "$($BaseCloseTransition)ToRadio"
        }

        $this.AppState.Trigger($ResolvedTransition, $Context)
    }

    [Void]RequestQuit(
        [Context]$Context
    ) {
        [Context]$ResolvedContext = [Context]::new(@{ [SMState]::ContextBoomboxCore = $this })

        If(($null -NE $this.ConfigService) -AND ($this.ConfigService.GeneralPromptToQuit -EQ $true)) {
            $this.QuitPromptReturnState = $this.AppState.CurrentState

            $this.AppState.Trigger('OpenQuitConfirm', $ResolvedContext)
        } Else {
            $this.AppState.Trigger('Quit', $ResolvedContext)
        }
    }

    [Void]CancelQuitPrompt(
        [Context]$Context
    ) {
        [String]$ReturnState        = $this.QuitPromptReturnState
        $this.QuitPromptReturnState = ''
        [Context]$ResolvedContext   = [Context]::new(@{ [SMState]::ContextBoomboxCore = $this })
        [String]$TransitionName     = 'CloseQuitConfirmToMain'

        If($ReturnState -EQ 'PBStateVisualizer') {
            $TransitionName = ($this.MediaPlayer.IsStopped() -EQ $true) ? 'CloseQuitConfirmToMain' : 'CloseQuitConfirmToVisualizer'
        } Elseif($ReturnState -EQ 'PBStatePodcastFullscreen') {
            $TransitionName = 'CloseQuitConfirmToPodcastFullscreen'
        } Elseif($ReturnState -EQ 'PBStatePodcastPlayer') {
            $TransitionName = 'CloseQuitConfirmToPodcast'
        } Elseif($ReturnState -EQ 'PBStateRadioPlayer') {
            $TransitionName = 'CloseQuitConfirmToRadio'
        }

        $this.FooterPanel.SetStatus('Quit cancelled')
        $this.AppState.Trigger($TransitionName, $ResolvedContext)
    }

    [Void]SyncAllPanelsFromState() {
        [String]$PlayingPath    = $this.GetCurrentPlayingPath()
        [String]$PlayingFeedId  = ($this.IsPlayingPodcast -EQ $true -AND $null -NE $this.ActivePodcastEpisode) ? $this.ActivePodcastEpisode.FeedId : ''
        [String]$PlayingEpGuid  = ($this.IsPlayingPodcast -EQ $true -AND $null -NE $this.ActivePodcastEpisode) ? $this.ActivePodcastEpisode.Guid : ''

        $this.UpdateOnAirIndicators()
        $this.PlaybackPanel.SyncFromPlayer($this.MediaPlayer, $this.Playlist)
        $this.DirectoryPanel.UpdatePlayingMarker($PlayingPath)
        $this.PlaylistPanel.UpdatePlayingIndex(($this.IsPlayingPodcast -EQ $false) ? $this.Playlist.CurrentIndex : -1)
        $this.PodcastListPanel.UpdatePlayingMarker($PlayingFeedId)
        $this.PodcastEpisodePanel.UpdatePlayingMarker($PlayingEpGuid)
        $this.SyncRadioPanelsFromState()
    }

    [Void]SetFocusZone(
        [BoomboxFocusZone]$Zone,
        [Context]$Context
    ) {
        $this.PlaybackPanel.UnfocusAllElements($Context)
        $this.DirectoryPanel.UnfocusAllElements($Context)
        $this.PlaylistPanel.UnfocusAllElements($Context)

        $this.PlaybackPanel.SetFocusedBorderHighlight($false)
        $this.DirectoryPanel.SetFocusedBorderHighlight($false)
        $this.PlaylistPanel.SetFocusedBorderHighlight($false)

        $this.ActiveFocusZone = $Zone

        Switch($Zone) {
            ([BoomboxFocusZone]::DirectoryBrowser) {
                $this.DirectoryPanel.SetFocusedBorderHighlight($true)
                $this.DirectoryPanel.FocusFirst($Context)

                Break
            }

            ([BoomboxFocusZone]::Playlist) {
                $this.PlaylistPanel.SetFocusedBorderHighlight($true)
                $this.PlaylistPanel.FocusFirst($Context)

                Break
            }

            ([BoomboxFocusZone]::PlaybackControls) {
                $this.PlaybackPanel.SetFocusedBorderHighlight($true)
                $this.PlaybackPanel.FocusElementByKey(12, $Context)

                Break
            }
        }
    }

    [Void]CycleFocusZone(
        [Boolean]$Reverse,
        [Context]$Context
    ) {
        [BoomboxFocusZone]$NextZone = [BoomboxFocusZone]::DirectoryBrowser

        If($Reverse -EQ $false) {
            Switch($this.ActiveFocusZone) {
                ([BoomboxFocusZone]::DirectoryBrowser) {
                    $NextZone = [BoomboxFocusZone]::Playlist

                    Break
                }

                ([BoomboxFocusZone]::Playlist) {
                    $NextZone = [BoomboxFocusZone]::PlaybackControls

                    Break
                }

                Default {
                    $NextZone = [BoomboxFocusZone]::DirectoryBrowser

                    Break
                }
            }
        } Else {
            Switch($this.ActiveFocusZone) {
                ([BoomboxFocusZone]::DirectoryBrowser) {
                    $NextZone = [BoomboxFocusZone]::PlaybackControls

                    Break
                }

                ([BoomboxFocusZone]::PlaybackControls) {
                    $NextZone = [BoomboxFocusZone]::Playlist

                    Break
                }

                Default {
                    $NextZone = [BoomboxFocusZone]::DirectoryBrowser

                    Break
                }
            }
        }

        $this.SetFocusZone($NextZone, $Context)
    }

    [Void]PlayTrack(
        [MMTrackInfo]$Track
    ) {
        If($null -EQ $Track) {
            Return
        }

        If($this.IsPlayingPodcast -EQ $true) {
            $this.FlushCurrentPodcastProgress($true)
            $this.IsPlayingPodcast     = $false
            $this.ActivePodcastEpisode = $null
        }

        If($this.MediaPlayer.LoadAndPlay($Track) -EQ $true) {
            $this.FooterPanel.SetStatus("Playing `"$($Track.DisplayName)`"")
            $this.NotificationService.NotifyTrackChange($Track)
        }

        $this.SyncAllPanelsFromState()
    }

    [Void]PlaySelectedPlaylistItem() {
        [Int]$SelectedIdx = $this.PlaylistPanel.GetSelectedTrackIndex()

        If($SelectedIdx -LT 0) {
            Return
        }

        [MMTrackInfo]$Track = $this.Playlist.SelectIndex($SelectedIdx)

        If($null -NE $Track) {
            $this.PlayTrack($Track)
        }
    }

    [Void]TogglePlayPause() {
        If(($this.MediaPlayer.IsPlaying() -EQ $false) -AND ($this.MediaPlayer.IsPaused() -EQ $false)) {
            If($this.ActivePrimaryMode -EQ 'PBStatePodcastPlayer') {
                $this.PlaySelectedPodcastEpisode()

                Return
            }

            [MMTrackInfo]$TargetTrack = $this.Playlist.GetCurrentTrack()

            If(($null -EQ $TargetTrack) -AND ($this.Playlist.Tracks.Count -GT 0)) {
                $TargetTrack = $this.Playlist.SelectIndex(0)
            }

            If($null -NE $TargetTrack) {
                $this.PlayTrack($TargetTrack)
            } Else {
                $this.FooterPanel.SetStatus('Playlist is empty. Select a track first.')
            }

            Return
        }

        If($this.MediaPlayer.TogglePlayPause() -EQ $true) {
            [String]$Verb      = ($this.MediaPlayer.IsPlaying() -EQ $true) ? 'Resumed' : 'Paused'
            [String]$TrackName = ($null -NE $this.MediaPlayer.CurrentTrack) ? $this.MediaPlayer.CurrentTrack.DisplayName : 'track'

            If(($this.IsPlayingPodcast -EQ $true) -AND ($this.MediaPlayer.IsPaused() -EQ $true)) {
                $this.FlushCurrentPodcastProgress($true)
            }

            $this.FooterPanel.SetStatus("$($Verb) `"$($TrackName)`"")
            $this.SyncAllPanelsFromState()
        }
    }

    [Void]StopPlayback() {
        If($this.IsPlayingPodcast -EQ $true) {
            $this.FlushCurrentPodcastProgress($true)
        }

        $this.MediaPlayer.Stop()
        $this.NotificationService.DismissNotification()
        $this.FooterPanel.SetStatus('Playback stopped')
        $this.SyncAllPanelsFromState()
    }

    [Void]PlayNextTrack(
        [Boolean]$IsManual
    ) {
        If($this.IsPlayingPodcast -EQ $true) {
            If($IsManual -EQ $true) {
                $this.PlayAdjacentPodcastEpisode(-1)
            } Else {
                $this.StopPlayback()
                $this.FooterPanel.SetStatus('Podcast episode finished')
            }

            Return
        }

        [MMTrackInfo]$NextTrack = $this.Playlist.AdvanceNext($IsManual)

        If($null -NE $NextTrack) {
            $this.PlayTrack($NextTrack)
            $this.PlaylistPanel.PlaylistList.SelectIndex($this.Playlist.CurrentIndex)
        } Else {
            $this.StopPlayback()
            $this.FooterPanel.SetStatus('Reached end of playlist')
        }
    }

    [Void]PlayPreviousTrack() {
        If($this.IsPlayingPodcast -EQ $true) {
            $this.PlayAdjacentPodcastEpisode(1)

            Return
        }

        [MMTrackInfo]$PrevTrack = $this.Playlist.AdvancePrevious()

        If($null -NE $PrevTrack) {
            $this.PlayTrack($PrevTrack)
            $this.PlaylistPanel.PlaylistList.SelectIndex($this.Playlist.CurrentIndex)
        } Else {
            $this.FooterPanel.SetStatus('Playlist is empty')
        }
    }

    [Void]HandleTrackEnded() {
        If($this.IsPlayingPodcast -EQ $true) {
            If(($null -NE $this.ActivePodcastEpisode) -AND ($null -NE $this.PodcastService)) {
                [Int]$EndPos = ($this.MediaPlayer.DurationMs -GT 0) ? $this.MediaPlayer.DurationMs : $this.MediaPlayer.PositionMs
                $this.PodcastService.UpdatePlaybackProgress($this.ActivePodcastEpisode, $EndPos, $this.MediaPlayer.DurationMs)
                $this.PodcastService.MarkEpisodeCompleted($this.ActivePodcastEpisode)
                $null = $this.PodcastService.CleanupExpiredCompletedDownloads('')
            }

            $this.NotificationService.DismissNotification()
            $this.SyncPodcastPanelsFromState('')
            $this.SyncAllPanelsFromState()
            $this.FooterPanel.SetStatus('Podcast episode finished')

            Return
        }

        $this.PlayNextTrack($false)
    }

    [Void]SeekRelative(
        [Int]$DeltaMs
    ) {
        If($this.MediaPlayer.SeekRelative($DeltaMs) -EQ $true) {
            $this.PlaybackPanel.SyncFromPlayer($this.MediaPlayer, $this.Playlist)
            $this.FooterPanel.SetStatus("Seeked to $(Format-Duration $this.MediaPlayer.PositionMs)")
        }
    }

    [Void]SetVolume(
        [Int]$Percent
    ) {
        $this.MediaPlayer.SetVolume($Percent)
        $this.PlaybackPanel.SyncFromPlayer($this.MediaPlayer, $this.Playlist)
        $this.FooterPanel.SetStatus("Volume: $($this.MediaPlayer.Volume.Value)%")
    }

    [Void]AdjustVolume(
        [Int]$Delta
    ) {
        $this.MediaPlayer.AdjustVolume($Delta)
        $this.PlaybackPanel.SyncFromPlayer($this.MediaPlayer, $this.Playlist)
        $this.FooterPanel.SetStatus("Volume: $($this.MediaPlayer.Volume.Value)%")
    }

    [Void]SetMuted(
        [Boolean]$Muted
    ) {
        If($this.MediaPlayer.IsMuted -NE $Muted) {
            $null = $this.MediaPlayer.ToggleMute()
        }

        $this.PlaybackPanel.SyncFromPlayer($this.MediaPlayer, $this.Playlist)
        $this.FooterPanel.SetStatus(($this.MediaPlayer.IsMuted -EQ $true) ? 'Audio muted' : "Audio unmuted ($($this.MediaPlayer.Volume.Value)%)")
    }

    [Void]ToggleMute() {
        [Boolean]$Muted = $this.MediaPlayer.ToggleMute()

        $this.PlaybackPanel.SyncFromPlayer($this.MediaPlayer, $this.Playlist)
        $this.FooterPanel.SetStatus(($Muted -EQ $true) ? 'Audio muted' : "Audio unmuted ($($this.MediaPlayer.Volume.Value)%)")
    }

    [Void]CycleRepeatMode() {
        [RepeatMode]$Mode = $this.Playlist.CycleRepeatMode()

        $this.PlaybackPanel.SyncFromPlayer($this.MediaPlayer, $this.Playlist)
        $this.FooterPanel.SetStatus("Repeat mode: $($Mode)")
    }

    [Void]ToggleShuffle() {
        [Boolean]$Enabled = $this.Playlist.ToggleShuffle()

        $this.PlaybackPanel.SyncFromPlayer($this.MediaPlayer, $this.Playlist)
        $this.FooterPanel.SetStatus(($Enabled -EQ $true) ? 'Shuffle: On' : 'Shuffle: Off')
    }

    [Void]StartStartupPodcastRefreshIfEnabled() {
        If(($null -EQ $this.ConfigService) -OR ($null -EQ $this.PodcastService)) {
            Return
        }

        If(($this.ConfigService.PodcastRefreshOnStartup -EQ $true) -AND ($this.PodcastService.Subscriptions.Count -GT 0)) {
            $this.PodcastService.StartRefreshAllAsync()

            If($this.PendingStartupError -EQ $false) {
                $this.FooterPanel.SetStatus("Refreshing $($this.PodcastService.Subscriptions.Count) podcast feed(s) in background...")
            }
        }
    }

    [Void]ApplyOptionsSave(
        [Hashtable]$Draft,
        [String]$RelocationAction,
        [Context]$Context
    ) {
        If($null -EQ $Draft) {
            Return
        }

        [String]$RawDir         = ($null -NE $Draft.DownloadDirectory) ? (Expand-UserPath ([String]$Draft.DownloadDirectory)) : ''
        [String]$OldResolvedDir = [Path]::GetFullPath($this.ConfigService.GetResolvedPodcastDownloadDirectory())
        [String]$NewStoredDir   = ''
        [String]$NewResolvedDir = ''

        If($RawDir.Length -EQ 0) {
            $NewStoredDir   = ''
            $NewResolvedDir = [Path]::GetFullPath($this.ConfigService.GetDefaultPodcastDownloadDirectory())
        } Else {
            Try {
                [Char[]]$InvalidChars = [Path]::GetInvalidPathChars()

                If(($RawDir.IndexOfAny($InvalidChars) -GE 0) -OR ($RawDir -MATCH '[*?<>|"]')) {
                    Throw [ArgumentException]::new('Path contains illegal characters.')
                }

                [String]$CandidateDir = Resolve-FileSystemPath $RawDir

                If(($Global:IsWindows -EQ $true) -AND ($CandidateDir.Length -GT 2) -AND ($CandidateDir.Substring(2).Contains(':') -EQ $true)) {
                    Throw [ArgumentException]::new('Path contains illegal characters.')
                }

                $NewResolvedDir = [Path]::GetFullPath($CandidateDir)
                $NewStoredDir   = $NewResolvedDir
            } Catch {
                $this.OptionsModal.SetError("Invalid download path: $($_.Exception.Message)")

                Return
            }
        }

        [StringComparison]$PathCmp = ($Global:IsLinux -EQ $true) ? [StringComparison]::Ordinal : [StringComparison]::OrdinalIgnoreCase
        [Boolean]$DirChanged       = ([String]::Equals($OldResolvedDir.TrimEnd('\', '/'), $NewResolvedDir.TrimEnd('\', '/'), $PathCmp) -EQ $false)

        If(($DirChanged -EQ $true) -AND ($RelocationAction -EQ 'Prompt')) {
            [List[Hashtable]]$ManagedFiles = $this.PodcastService.GetManagedDownloadsInDirectory($OldResolvedDir)

            If($ManagedFiles.Count -GT 0) {
                [Boolean]$ActiveDownloadInProgress = $this.PodcastService.HasActiveDownload()
                [Boolean]$PlayingFromOldDir        = ($this.IsPlayingPodcast -EQ $true) -AND ($null -NE $this.ActivePodcastEpisode) -AND ($this.MediaPlayer.IsStopped() -EQ $false) -AND ([MMPodcastCacheService]::IsPathInsideDirectory($this.ActivePodcastEpisode.LocalFilePath, $OldResolvedDir) -EQ $true)
                [Boolean]$WillInterrupt            = ($ActiveDownloadInProgress -EQ $true) -OR ($PlayingFromOldDir -EQ $true)

                $this.OptionsModal.EnterRelocationPrompt($Draft, $OldResolvedDir, $NewResolvedDir, $ManagedFiles.Count, $WillInterrupt, $Context)

                Return
            }
        }

        If($DirChanged -EQ $true) {
            Try {
                If([Directory]::Exists($NewResolvedDir) -EQ $false) {
                    $null = [Directory]::CreateDirectory($NewResolvedDir)
                }
            } Catch {
                $this.OptionsModal.SetError("Invalid download path: $($_.Exception.Message)")

                Return
            }
        }

        [Hashtable]$NotifRes       = $this.NotificationService.SetEnabled([Boolean]$Draft.BurntToastEnabled, $this.GetCurrentPlayingPath())
        [Boolean]$PrevShowDotfiles = $this.ConfigService.GeneralShowDotfiles
        [Boolean]$NewShowDotfiles  = ($Draft.ContainsKey('ShowDotfiles') -EQ $true) ? [Boolean]$Draft.ShowDotfiles : $PrevShowDotfiles

        $this.ConfigService.SetGeneralPromptToQuit([Boolean]$Draft.PromptToQuit)
        $this.ConfigService.SetGeneralShowDotfiles($NewShowDotfiles)
        $this.DirectoryService.SetShowDotfiles($NewShowDotfiles)
        $this.RadioDirectoryService.SetShowDotfiles($NewShowDotfiles)
        $this.ConfigService.SetPodcastRefreshOnStartup([Boolean]$Draft.RefreshOnStartup)
        $this.ConfigService.SetPodcastCompletedRetentionDays([Int]$Draft.CompletedRetentionDays)
        $this.ConfigService.SetPodcastDownloadDirectory($NewStoredDir)

        If($Draft.ContainsKey('RadioPort') -EQ $true) {
            $this.ConfigService.SetRadioSection(
                [Boolean]$Draft.RadioAllowLanConnections,
                [Int]$Draft.RadioPort,
                [Int]$Draft.RadioBitrateKbps,
                [Int]$Draft.RadioMaxListeners,
                [String]$Draft.RadioMountPath,
                [String]$Draft.RadioStationName,
                [Boolean]$Draft.RadioEnableWebPlayer
            )
        }

        If($Draft.ContainsKey('VisualizersEnableSpring') -EQ $true) {
            $this.ConfigService.SetVisualizersSection(
                [Boolean]$Draft.VisualizersEnableSpring,
                [Boolean]$Draft.VisualizersEnableSummer,
                [Boolean]$Draft.VisualizersEnableFall,
                [Boolean]$Draft.VisualizersEnableChristmas
            )
        }

        $this.EnsureActiveVisualizerEnabled()

        $null = $this.ConfigService.Save()

        [Boolean]$RadioRestartNeeded = $false

        If(($null -NE $this.RadioService) -AND ($this.RadioService.IsOnAir() -EQ $true)) {
            $RadioRestartNeeded = $this.RadioService.CheckConfigDrift()
        }

        [Int]$MovedCount    = 0
        [Int]$FailedCount   = 0
        [Int]$DetachedCount = 0

        If($DirChanged -EQ $true) {
            If($RelocationAction -EQ 'Move') {
                If($this.PodcastService.HasActiveDownload() -EQ $true) {
                    $this.PodcastService.CancelActiveDownload()
                }

                If(($this.IsPlayingPodcast -EQ $true) -AND ($null -NE $this.ActivePodcastEpisode) -AND ($this.MediaPlayer.IsStopped() -EQ $false) -AND ([MMPodcastCacheService]::IsPathInsideDirectory($this.ActivePodcastEpisode.LocalFilePath, $OldResolvedDir) -EQ $true)) {
                    $this.StopPlayback()
                }

                [Hashtable]$RelocRes = $this.PodcastService.RelocateManagedDownloads($OldResolvedDir, $NewResolvedDir)
                $MovedCount          = [Int]$RelocRes.MovedCount
                $FailedCount         = [Int]$RelocRes.FailedCount
            } Elseif($RelocationAction -EQ 'Leave') {
                $DetachedCount = $this.PodcastService.DetachManagedDownloadsInDirectory($OldResolvedDir)
            }

            $this.RefreshAllEpisodeDownloadPaths()
        }

        [String]$ActiveGuid = (($this.IsPlayingPodcast -EQ $true) -AND ($null -NE $this.ActivePodcastEpisode) -AND ($this.MediaPlayer.IsStopped() -EQ $false)) ? $this.ActivePodcastEpisode.Guid : ''
        [Int]$PrunedCount   = $this.PodcastService.CleanupExpiredCompletedDownloads($ActiveGuid)

        If(($DirChanged -EQ $true) -OR ($PrunedCount -GT 0)) {
            $this.SyncPodcastPanelsFromState('')
        }

        If($NewShowDotfiles -NE $PrevShowDotfiles) {
            $null = $this.DirectoryService.Refresh()
            $this.DirectoryPanel.SyncFromService($this.DirectoryService, $this.GetCurrentPlayingPath())
        }

        [List[String]]$StatusParts = [List[String]]::new()
        $StatusParts.Add('Options saved')

        If(($Draft.BurntToastEnabled -EQ $true) -AND ($this.NotificationService.IsModuleLoaded -EQ $false)) {
            [String]$MissingNotifMsg = ($Global:IsWindows -EQ $true) ? 'BurntToast unavailable in session' : (($Global:IsLinux -EQ $true) ? 'notify-send not found on PATH' : 'Notifications unavailable')
            $StatusParts.Add($MissingNotifMsg)
        } Elseif($NotifRes.Changed -EQ $true) {
            $StatusParts.Add($NotifRes.Message)
        }

        If($MovedCount -GT 0) {
            $StatusParts.Add("moved $($MovedCount) podcast file(s)")
        }

        If($FailedCount -GT 0) {
            $StatusParts.Add("$($FailedCount) move failure(s)")
        }

        If($DetachedCount -GT 0) {
            $StatusParts.Add("orphaned $($DetachedCount) podcast file(s)")
        }

        If($PrunedCount -GT 0) {
            $StatusParts.Add("removed $($PrunedCount) expired download(s)")
        }

        If($RadioRestartNeeded -EQ $true) {
            $StatusParts.Add('Radio is On-Air: restart broadcast to apply stream setting changes')
        }

        $this.FooterPanel.SetStatus(($StatusParts -join '; '))
        $this.TriggerCloseModal('CloseOptions', [Context]::new(@{ [SMState]::ContextBoomboxCore = $this }))
    }

    [Void]ToggleNotifications() {
        [Hashtable]$Result = $this.NotificationService.ToggleEnabled($this.GetCurrentPlayingPath())

        $this.FooterPanel.SetStatus($Result.Message)
    }

    [Void]ToggleEqualizer() {
        [Boolean]$Enabled = $this.EqualizerService.ToggleEnabled()

        $this.EqualizerModal.SyncFromService($this.EqualizerService)
        $this.FooterPanel.SetStatus(($Enabled -EQ $true) ? "Equalizer: On ($($this.EqualizerService.ActivePresetName))" : 'Equalizer: Off')
    }

    [Void]CycleEqualizerPreset(
        [Int]$Direction
    ) {
        [String]$NewPreset = $this.EqualizerService.CyclePreset($Direction)

        $this.EqualizerModal.SyncFromService($this.EqualizerService)
        $this.FooterPanel.SetStatus("Equalizer preset: $($NewPreset)")
    }

    [Void]SetEqualizerPreamp(
        [Int]$GainDb
    ) {
        $this.EqualizerService.SetPreampDb($GainDb)

        $this.EqualizerModal.SyncFromService($this.EqualizerService)
        $this.FooterPanel.SetStatus("Equalizer Preamp: $($this.EqualizerService.PreampDb) dB (Custom)")
    }

    [Void]SetEqualizerBand(
        [Int]$BandIndex,
        [Int]$GainDb
    ) {
        $this.EqualizerService.SetBandGainDb($BandIndex, $GainDb)

        [String]$Label = [MMEqualizerService]::BandLabels[$BandIndex]

        $this.EqualizerModal.SyncFromService($this.EqualizerService)
        $this.FooterPanel.SetStatus("Equalizer $($Label) Hz: $($this.EqualizerService.BandGainsDb[$BandIndex]) dB (Custom)")
    }

    [Hashtable]SaveEqualizerUserPreset(
        [String]$PresetName
    ) {
        [Hashtable]$SaveResult = $this.EqualizerService.SaveUserPreset($PresetName)

        If($SaveResult.Success -EQ $true) {
            $this.FooterPanel.SetStatus($SaveResult.Message)
        } Else {
            $this.FooterPanel.SetError($SaveResult.Message)
        }

        Return $SaveResult
    }

    [Void]DeleteActiveEqualizerPreset() {
        [Hashtable]$DelResult = $this.EqualizerService.DeleteUserPreset($this.EqualizerService.ActivePresetName)

        If($DelResult.Success -EQ $true) {
            $this.EqualizerModal.SyncFromService($this.EqualizerService)
            $this.FooterPanel.SetStatus($DelResult.Message)
        } Else {
            $this.FooterPanel.SetStatus($DelResult.Message)
        }
    }

    [Void]ResetEqualizerFlat() {
        $this.EqualizerService.ResetToFlat()

        $this.EqualizerModal.SyncFromService($this.EqualizerService)
        $this.FooterPanel.SetStatus('Equalizer reset to Flat')
    }

    [Void]ActivateSelectedDirectoryEntry() {
        [MMDirectoryEntry]$Entry = $this.DirectoryPanel.GetSelectedEntry()

        If($null -EQ $Entry) {
            Return
        }

        Switch($Entry.EntryType) {
            ([DirectoryEntryType]::ParentDirectory) {
                $this.NavigateDirectory($Entry.FullPath)

                Break
            }

            ([DirectoryEntryType]::Directory) {
                $this.NavigateDirectory($Entry.FullPath)

                Break
            }

            ([DirectoryEntryType]::PlaylistFile) {
                $this.LoadPlaylistFile($Entry.FullPath)

                Break
            }

            Default {
                [MMTrackInfo]$Track = [MMTrackInfo]::new($Entry.FullPath)
                [Int]$ExistingIdx  = $this.Playlist.FindTrackIndexByPath($Track.FullPath)

                If($ExistingIdx -GE 0) {
                    $null = $this.Playlist.SelectIndex($ExistingIdx)
                } Else {
                    $this.Playlist.AddTrack($Track)
                    $null = $this.Playlist.SelectIndex($this.Playlist.Tracks.Count - 1)
                }

                $this.PlaylistPanel.SyncFromPlaylist($this.Playlist, $this.Playlist.CurrentIndex)
                $this.PlayTrack($Track)

                Break
            }
        }
    }

    [Void]NavigateDirectory(
        [String]$TargetPath
    ) {
        If($this.DirectoryService.LoadDirectory($TargetPath) -EQ $true) {
            $this.DirectoryPanel.SyncFromService($this.DirectoryService, $this.GetCurrentPlayingPath())
            $this.FooterPanel.SetStatus("Directory: $($this.DirectoryService.CurrentPath)")
        } Else {
            $this.FooterPanel.SetError($this.DirectoryService.LastError)
        }
    }

    [Void]NavigateDirectoryUp() {
        If($this.DirectoryService.NavigateUp() -EQ $true) {
            $this.DirectoryPanel.SyncFromService($this.DirectoryService, $this.GetCurrentPlayingPath())
            $this.FooterPanel.SetStatus("Directory: $($this.DirectoryService.CurrentPath)")
        } Else {
            $this.FooterPanel.SetError($this.DirectoryService.LastError)
        }
    }

    [Boolean]OpenSelectedDirectoryPlaylistInRadioMode(
        [Context]$Context
    ) {
        [MMDirectoryEntry]$Entry = $this.DirectoryPanel.GetSelectedEntry()

        If(($null -EQ $Entry) -OR ($Entry.EntryType -NE [DirectoryEntryType]::PlaylistFile)) {
            $this.FooterPanel.SetStatus('Select a playlist file (.m3u, .m3u8, .pls, .wpl) to open in Radio Mode.')

            Return $false
        }

        If($this.RadioService.LoadPlaylist($Entry.FullPath) -EQ $false) {
            Return $false
        }

        $this.SyncRadioPanelsFromState()
        $this.RadioPlaylistPanel.SyncFromPlaylist($this.RadioService.Playlist, 0)
        $this.AppState.Trigger('OpenRadioMode', $Context)

        Return $true
    }

    [Void]AddSelectedDirectoryTrackToPlaylist() {
        [MMDirectoryEntry]$Entry = $this.DirectoryPanel.GetSelectedEntry()

        If($null -EQ $Entry) {
            $this.FooterPanel.SetStatus('Select an audio file or directory to add to the playlist.')

            Return
        }

        If($Entry.EntryType -EQ [DirectoryEntryType]::Directory) {
            [List[MMTrackInfo]]$SubDirTracks = $this.DirectoryService.GetMediaTracksInDirectory($Entry.FullPath)

            If($this.DirectoryService.LastError.Length -GT 0) {
                $this.FooterPanel.SetError($this.DirectoryService.LastError)

                Return
            }

            If($SubDirTracks.Count -EQ 0) {
                $this.FooterPanel.SetStatus("No supported media files in `"$($Entry.Name)`".")

                Return
            }

            $this.Playlist.AddTracks($SubDirTracks)
            $this.PlaylistPanel.SyncFromPlaylist($this.Playlist, ($this.Playlist.Tracks.Count - 1))

            [String]$TrackWord = ($SubDirTracks.Count -EQ 1) ? 'track' : 'tracks'

            $this.FooterPanel.SetStatus("Added $($SubDirTracks.Count) $($TrackWord) from `"$($Entry.Name)`"")

            Return
        }

        If($Entry.EntryType -NE [DirectoryEntryType]::MediaFile) {
            $this.FooterPanel.SetStatus('Select an audio file or directory to add to the playlist.')

            Return
        }

        [MMTrackInfo]$Track = [MMTrackInfo]::new($Entry.FullPath)
        $this.Playlist.AddTrack($Track)
        $this.PlaylistPanel.SyncFromPlaylist($this.Playlist, ($this.Playlist.Tracks.Count - 1))
        $this.FooterPanel.SetStatus("Added `"$($Track.DisplayName)`" to playlist")
    }

    [Void]LoadPlaylistFile(
        [String]$PlaylistPath
    ) {
        [Hashtable]$LoadResult = [MMPlaylistFileService]::LoadPlaylist($PlaylistPath)

        If($LoadResult.Success -EQ $false) {
            $this.FooterPanel.SetError($LoadResult.ErrorMessage)

            Return
        }

        $this.Playlist.LoadTracks($LoadResult.Tracks, $LoadResult.PlaylistName, $LoadResult.SourcePath)
        $this.PlaylistPanel.SyncFromPlaylist($this.Playlist, 0)
        $this.SyncAllPanelsFromState()

        [String]$StatusMsg = "Loaded '$($LoadResult.PlaylistName)' ($($LoadResult.Tracks.Count) tracks)"

        If($LoadResult.SkippedCount -GT 0) {
            $StatusMsg += ", skipped $($LoadResult.SkippedCount) missing"
        }

        $this.FooterPanel.SetStatus($StatusMsg)
    }

    [Void]RemoveSelectedPlaylistTrack() {
        [Int]$Idx = $this.PlaylistPanel.GetSelectedTrackIndex()

        If($Idx -LT 0) {
            Return
        }

        [Boolean]$WasPlaying = ($Idx -EQ $this.Playlist.CurrentIndex)
        [String]$RemovedName = $this.Playlist.Tracks[$Idx].DisplayName

        If($this.Playlist.RemoveAt($Idx) -EQ $true) {
            If($WasPlaying -EQ $true) {
                $this.MediaPlayer.Stop()
                $this.NotificationService.DismissNotification()
            }

            [Int]$NextSelection = [Math]::Min($Idx, ($this.Playlist.Tracks.Count - 1))

            $this.PlaylistPanel.SyncFromPlaylist($this.Playlist, $NextSelection)
            $this.SyncAllPanelsFromState()
            $this.FooterPanel.SetStatus("Removed `"$($RemovedName)`"")
        }
    }

    [Void]MoveSelectedPlaylistTrackUp() {
        [Int]$Idx = $this.PlaylistPanel.GetSelectedTrackIndex()

        If($Idx -LE 0) {
            Return
        }

        [Int]$NewIdx = $this.Playlist.MoveUp($Idx)

        $this.PlaylistPanel.SyncFromPlaylist($this.Playlist, $NewIdx)
        $this.FooterPanel.SetStatus('Moved track up')
    }

    [Void]MoveSelectedPlaylistTrackDown() {
        [Int]$Idx = $this.PlaylistPanel.GetSelectedTrackIndex()

        If(($Idx -LT 0) -OR ($Idx -GE ($this.Playlist.Tracks.Count - 1))) {
            Return
        }

        [Int]$NewIdx = $this.Playlist.MoveDown($Idx)

        $this.PlaylistPanel.SyncFromPlaylist($this.Playlist, $NewIdx)
        $this.FooterPanel.SetStatus('Moved track down')
    }

    [Void]ClearPlaylist() {
        $this.MediaPlayer.Stop()
        $this.NotificationService.DismissNotification()
        $this.Playlist.Clear()
        $this.PlaylistPanel.SyncFromPlaylist($this.Playlist, -1)
        $this.SyncAllPanelsFromState()
        $this.FooterPanel.SetStatus('Cleared playlist')
    }

    [Boolean]IsVisualizerEnabled(
        [UIVisualizerBase]$Visualizer
    ) {
        If($null -EQ $Visualizer) {
            Return $false
        }

        [String]$Cat = ($null -NE $Visualizer.Category) ? $Visualizer.Category : 'Default'

        Switch($Cat) {
            'Spring'    { Return ($this.ConfigService.VisualizersEnableSpring -EQ $true) }
            'Summer'    { Return ($this.ConfigService.VisualizersEnableSummer -EQ $true) }
            'Fall'      { Return ($this.ConfigService.VisualizersEnableFall -EQ $true) }
            'Christmas' { Return ($this.ConfigService.VisualizersEnableChristmas -EQ $true) }
            Default     { Return $true }
        }

        Return $true
    }

    [List[UIVisualizerBase]]GetEnabledVisualizers() {
        [List[UIVisualizerBase]]$Enabled = [List[UIVisualizerBase]]::new()

        Foreach($Viz in $this.Visualizers) {
            If($this.IsVisualizerEnabled($Viz) -EQ $true) {
                $Enabled.Add($Viz)
            }
        }

        Return $Enabled
    }

    [Void]EnsureActiveVisualizerEnabled() {
        If($this.Visualizers.Count -EQ 0) {
            Return
        }

        [UIVisualizerBase]$Current = $this.GetActiveVisualizer()

        If(($null -NE $Current) -AND ($this.IsVisualizerEnabled($Current) -EQ $true)) {
            Return
        }

        For([Int]$Idx = 0; $Idx -LT $this.Visualizers.Count; $Idx++) {
            If($this.IsVisualizerEnabled($this.Visualizers[$Idx]) -EQ $true) {
                $this.ActiveVisualizerIndex = $Idx

                Return
            }
        }

        $this.ActiveVisualizerIndex = 0
    }

    [UIVisualizerBase]GetActiveVisualizer() {
        If(($this.Visualizers.Count -EQ 0) -OR ($this.ActiveVisualizerIndex -LT 0) -OR ($this.ActiveVisualizerIndex -GE $this.Visualizers.Count)) {
            Return $null
        }

        Return $this.Visualizers[$this.ActiveVisualizerIndex]
    }

    [Void]CycleVisualizerForward() {
        If($this.Visualizers.Count -EQ 0) {
            Return
        }

        [Int]$Total = $this.Visualizers.Count

        For([Int]$Step = 1; $Step -LE $Total; $Step++) {
            [Int]$CandidateIdx = ($this.ActiveVisualizerIndex + $Step) % $Total

            If($this.IsVisualizerEnabled($this.Visualizers[$CandidateIdx]) -EQ $true) {
                $this.ActiveVisualizerIndex = $CandidateIdx

                Break
            }
        }

        $this.VisualizerCanvas.InvalidateAll()

        [UIVisualizerBase]$ActiveViz = $this.GetActiveVisualizer()

        If($null -NE $ActiveViz) {
            $ActiveViz.Reset()
        }
    }

    [Void]SyncVisualizerTrackLabel() {
        [MMTrackInfo]$Track = $this.MediaPlayer.CurrentTrack
        [String]$TrackTitle = ($null -NE $Track) ? $Track.DisplayName : ''

        If($this.VisualizerTrackLabel.UserData.TrimEnd() -NE (Format-TruncatedText $TrackTitle $this.VisualizerTrackLabel.MaxWidth)) {
            $this.VisualizerTrackLabel.SetText($TrackTitle)
        }
    }

    [Void]OpenMidiVisualizerNotice(
        [Context]$Context,
        [String]$TransitionName
    ) {
        $this.NoticeModal.Configure(
            'Visualizer Unavailable',
            @(
                'Visualizer Mode cannot be used during MIDI playback.',
                'MIDI files are synthesized via Windows MCI and do not',
                'produce decodable PCM audio buffers.'
            ),
            'OK'
        )
        $this.AppState.Trigger($TransitionName, $Context)
    }

    [Void]ConfigureBurntToastMissingNotice() {
        If($Global:IsLinux -EQ $true) {
            $this.NoticeModal.Configure(
                'notify-send Not Found',
                @(
                    'Desktop notifications are enabled in config, but',
                    'notify-send (libnotify) is not installed on PATH.',
                    'Press [Q] to quit, or Enter to disable & continue.'
                ),
                'Continue'
            )
        } Else {
            $this.NoticeModal.Configure(
                'BurntToast Not Loaded',
                @(
                    'BurntToast notifications are enabled in config,',
                    'but BurntToast is not installed or loaded in this session.',
                    'Press [Q] to quit & relaunch, or Enter to continue.'
                ),
                'Continue'
            )
        }

        [BoomboxCore]$SelfCore           = $this
        $this.NoticeModal.AllowQuit      = $true
        $this.NoticeModal.OnAfterDismiss = {
            Param(
                [Context]$DismissContext
            )

            $SelfCore.NotificationService.DisablePersistedSetting()
        }.GetNewClosure()
    }

    [Void]OpenBurntToastMissingNotice(
        [Context]$Context
    ) {
        $this.ConfigureBurntToastMissingNotice()
        $this.AppState.Trigger('OpenNoticeModal', $Context)
    }

    [Void]ConfigureFfmpegMissingNotice() {
        $this.NoticeModal.Configure(
            'FFmpeg Required for Audio',
            @(
                'FFmpeg not found on PATH (needed for audio playback):',
                'macOS: brew install ffmpeg | Deb/Ubuntu: sudo apt install ffmpeg',
                'Fedora/RHEL: sudo dnf install ffmpeg / sudo yum install ffmpeg'
            ),
            'Continue'
        )

        $this.NoticeModal.AllowQuit      = $true
        $this.NoticeModal.OnAfterDismiss = $null
    }

    [Void]OpenFfmpegMissingNotice(
        [Context]$Context
    ) {
        $this.ConfigureFfmpegMissingNotice()
        $this.AppState.Trigger('OpenNoticeModal', $Context)
    }

    [Void]SetPodcastFocusZone(
        [PodcastFocusZone]$Zone,
        [Context]$Context
    ) {
        $this.PlaybackPanel.UnfocusAllElements($Context)
        $this.PodcastListPanel.UnfocusAllElements($Context)
        $this.PodcastEpisodePanel.UnfocusAllElements($Context)

        $this.PlaybackPanel.SetFocusedBorderHighlight($false)
        $this.PodcastListPanel.SetFocusedBorderHighlight($false)
        $this.PodcastEpisodePanel.SetFocusedBorderHighlight($false)

        $this.ActivePodcastFocusZone = $Zone

        Switch($Zone) {
            ([PodcastFocusZone]::Subscriptions) {
                $this.PodcastListPanel.SetFocusedBorderHighlight($true)
                $this.PodcastListPanel.FocusFirst($Context)

                Break
            }

            ([PodcastFocusZone]::Episodes) {
                $this.PodcastEpisodePanel.SetFocusedBorderHighlight($true)
                $this.PodcastEpisodePanel.FocusFirst($Context)

                Break
            }

            ([PodcastFocusZone]::PlaybackControls) {
                $this.PlaybackPanel.SetFocusedBorderHighlight($true)
                $this.PlaybackPanel.FocusElementByKey(12, $Context)

                Break
            }
        }
    }

    [Void]CyclePodcastFocusZone(
        [Boolean]$Reverse,
        [Context]$Context
    ) {
        [PodcastFocusZone]$NextZone = [PodcastFocusZone]::Subscriptions

        If($Reverse -EQ $false) {
            Switch($this.ActivePodcastFocusZone) {
                ([PodcastFocusZone]::Subscriptions) {
                    $NextZone = [PodcastFocusZone]::Episodes

                    Break
                }

                ([PodcastFocusZone]::Episodes) {
                    $NextZone = [PodcastFocusZone]::PlaybackControls

                    Break
                }

                Default {
                    $NextZone = [PodcastFocusZone]::Subscriptions

                    Break
                }
            }
        } Else {
            Switch($this.ActivePodcastFocusZone) {
                ([PodcastFocusZone]::Subscriptions) {
                    $NextZone = [PodcastFocusZone]::PlaybackControls

                    Break
                }

                ([PodcastFocusZone]::PlaybackControls) {
                    $NextZone = [PodcastFocusZone]::Episodes

                    Break
                }

                Default {
                    $NextZone = [PodcastFocusZone]::Subscriptions

                    Break
                }
            }
        }

        $this.SetPodcastFocusZone($NextZone, $Context)
    }

    [Void]RefreshAllEpisodeDownloadPaths() {
        If($null -EQ $this.PodcastService) {
            Return
        }

        Foreach($Feed in $this.PodcastService.Subscriptions) {
            Foreach($Ep in $Feed.Episodes) {
                $this.PodcastService.HydrateEpisodeRuntimeFields($Ep)
            }
        }

        $this.PodcastPanelsSyncDirty = $true
    }

    [Void]SyncPodcastPanelsFromState(
        [String]$PreferredFeedId
    ) {
        If($null -EQ $this.PodcastService) {
            Return
        }

        [String]$TargetFeedId = $PreferredFeedId

        If([String]::IsNullOrWhiteSpace($TargetFeedId) -EQ $true) {
            [MMPodcastFeed]$CurSel = $this.PodcastListPanel.GetSelectedFeed()
            $TargetFeedId          = ($null -NE $CurSel) ? $CurSel.Id : ''
        }

        [String]$PlayingFeedId = ($this.IsPlayingPodcast -EQ $true -AND $null -NE $this.ActivePodcastEpisode) ? $this.ActivePodcastEpisode.FeedId : ''

        $this.SuppressPodcastSelectionSync = $true

        Try {
            $this.PodcastListPanel.SyncFromService($this.PodcastService, $TargetFeedId, $PlayingFeedId)
        } Finally {
            $this.SuppressPodcastSelectionSync = $false
        }

        $this.SyncPodcastEpisodesFromSelection()
        $this.PodcastPanelsSyncDirty = $false
    }

    [Void]SyncPodcastPanelsFromState() {
        $this.SyncPodcastPanelsFromState('')
    }

    [Void]SyncPodcastEpisodesFromSelection() {
        [MMPodcastFeed]$Feed   = $this.PodcastListPanel.GetSelectedFeed()
        [String]$PlayingEpGuid = ($this.IsPlayingPodcast -EQ $true -AND $null -NE $this.ActivePodcastEpisode) ? $this.ActivePodcastEpisode.Guid : ''

        If(($null -NE $Feed) -AND ($Feed.ArtworkUrl.Length -GT 0) -AND ($this.PodcastService.CacheService.GetValidCachedArtworkPath($Feed.ArtworkUrl, $Feed.ArtworkCacheFile, $Feed.ArtworkCachedUtc, [MMPodcastCacheService]::ArtworkMaxAgeDays).Length -EQ 0)) {
            $this.PodcastService.StartFetchArtworkAsync($Feed.Id, $Feed.ArtworkUrl, $false)
        }

        $this.PodcastEpisodePanel.SyncFromFeed($Feed, $PlayingEpGuid, 0)
    }

    [Void]StartPodcastEpisodePlayback(
        [MMPodcastEpisode]$Episode,
        [String]$MediaSource,
        [Boolean]$IsLocalFile
    ) {
        If($null -EQ $Episode) {
            Return
        }

        If($this.IsPlayingPodcast -EQ $true) {
            $this.FlushCurrentPodcastProgress($true)
        }

        $this.ActivePodcastEpisode = $Episode
        $this.IsPlayingPodcast     = $true

        [MMTrackInfo]$Track = $Episode.ToTrackInfo($MediaSource)

        If($this.MediaPlayer.LoadAndPlay($Track) -EQ $true) {
            If(($Episode.DurationMs -LE 0) -AND ($this.MediaPlayer.DurationMs -GT 0)) {
                $Episode.DurationMs = $this.MediaPlayer.DurationMs
            }

            # AUTO-RESUME FROM SAVED POSITION IF UNFINISHED
            If(($Episode.Played -EQ $false) -AND ($Episode.PositionMs -GT 2000) -AND (($Episode.DurationMs -EQ 0) -OR ($Episode.PositionMs -LT ($Episode.DurationMs - 5000)))) {
                $null = $this.MediaPlayer.Seek($Episode.PositionMs)
            }

            [String]$SrcTag = ($IsLocalFile -EQ $true) ? 'Local' : 'Stream'
            $this.FooterPanel.SetStatus("Playing [$($SrcTag)] `"$($Episode.Title)`"")
            $this.NotificationService.NotifyTrackChange($Track)
        } Else {
            $this.IsPlayingPodcast = $false
        }

        $this.SyncAllPanelsFromState()
    }

    [Void]PlaySelectedPodcastEpisode() {
        [MMPodcastEpisode]$Ep = $this.PodcastEpisodePanel.GetSelectedEpisode()

        If($null -EQ $Ep) {
            $this.FooterPanel.SetStatus('Select a podcast episode first (press A to subscribe).')

            Return
        }

        [String]$LocalPath = $this.PodcastService.CacheService.ResolveLocalDownloadPath($Ep)

        If($LocalPath.Length -GT 0) {
            $Ep.LocalFilePath = $LocalPath
            $this.StartPodcastEpisodePlayback($Ep, $LocalPath, $true)
        } Else {
            $this.FooterPanel.SetStatus("Buffering stream for `"$($Ep.Title)`"...")
            $this.PodcastService.StartResolveStreamAsync($Ep)
        }
    }

    [Void]PlayAdjacentPodcastEpisode(
        [Int]$Step
    ) {
        If($null -EQ $this.ActivePodcastEpisode) {
            Return
        }

        [MMPodcastFeed]$Feed = $this.PodcastService.FindFeedById($this.ActivePodcastEpisode.FeedId)

        If(($null -EQ $Feed) -OR ($Feed.Episodes.Count -EQ 0)) {
            Return
        }

        [Int]$CurIdx  = $Feed.Episodes.IndexOf($this.ActivePodcastEpisode)
        [Int]$NextIdx = $CurIdx + $Step

        If(($CurIdx -LT 0) -OR ($NextIdx -LT 0) -OR ($NextIdx -GE $Feed.Episodes.Count)) {
            $this.FooterPanel.SetStatus('No more episodes in feed')

            Return
        }

        [MMPodcastEpisode]$TargetEp = $Feed.Episodes[$NextIdx]
        $this.PodcastEpisodePanel.EpisodeList.SelectIndex($NextIdx)
        [String]$LocalPath = $this.PodcastService.CacheService.ResolveLocalDownloadPath($TargetEp)

        If($LocalPath.Length -GT 0) {
            $this.StartPodcastEpisodePlayback($TargetEp, $LocalPath, $true)
        } Else {
            $this.StartPodcastEpisodePlayback($TargetEp, $TargetEp.AudioUrl, $false)
        }
    }

    [Void]DownloadSelectedPodcastEpisode() {
        If($this.PodcastService.HasActiveDownload() -EQ $true) {
            $this.PodcastService.CancelActiveDownload()
            $this.FooterPanel.SetStatus('Active podcast download cancelled')

            Return
        }

        [MMPodcastEpisode]$Ep = $this.PodcastEpisodePanel.GetSelectedEpisode()

        If($null -EQ $Ep) {
            $this.FooterPanel.SetStatus('Select an episode to download.')

            Return
        }

        [String]$ExistingPath = $this.PodcastService.CacheService.ResolveLocalDownloadPath($Ep)

        If($ExistingPath.Length -GT 0) {
            $this.FooterPanel.SetStatus("Already downloaded: $($ExistingPath)")

            Return
        }

        $this.FooterPanel.SetStatus("Starting download for `"$($Ep.Title)`"...")
        $this.PodcastService.StartDownloadEpisodeAsync($Ep)
    }

    [Void]DeleteSelectedPodcastEpisodeDownload() {
        [MMPodcastEpisode]$Ep = $this.PodcastEpisodePanel.GetSelectedEpisode()

        If($null -EQ $Ep) {
            Return
        }

        [String]$LocalPath = $this.PodcastService.CacheService.ResolveLocalDownloadPath($Ep)

        If($LocalPath.Length -EQ 0) {
            $this.FooterPanel.SetStatus('Selected episode is not downloaded locally.')

            Return
        }

        If(($this.IsPlayingPodcast -EQ $true) -AND ($null -NE $this.ActivePodcastEpisode) -AND ($this.ActivePodcastEpisode.Guid -EQ $Ep.Guid) -AND ($this.MediaPlayer.IsStopped() -EQ $false)) {
            $this.StopPlayback()
        }

        If($this.PodcastService.CacheService.DeleteDownloadedEpisode($LocalPath) -EQ $true) {
            $Ep.LocalFilePath = ''
            $null = $this.PodcastService.Save()
            $this.SyncPodcastEpisodesFromSelection()
            $this.FooterPanel.SetStatus("Deleted local download for `"$($Ep.Title)`"")
        } Else {
            $this.FooterPanel.SetError("Failed to delete local download: $($LocalPath)")
        }
    }

    [Void]UnsubscribeSelectedPodcast() {
        [MMPodcastFeed]$Feed = $this.PodcastListPanel.GetSelectedFeed()

        If($null -EQ $Feed) {
            Return
        }

        If(($this.IsPlayingPodcast -EQ $true) -AND ($null -NE $this.ActivePodcastEpisode) -AND ($this.ActivePodcastEpisode.FeedId -EQ $Feed.Id)) {
            $this.StopPlayback()
            $this.IsPlayingPodcast     = $false
            $this.ActivePodcastEpisode = $null
        }

        [String]$Title = $Feed.Title

        If($this.PodcastService.UnsubscribeFeed($Feed.Id) -EQ $true) {
            $this.SyncPodcastPanelsFromState('')
            $this.FooterPanel.SetStatus("Unsubscribed from '$($Title)'")
        }
    }

    [Void]RefreshSelectedPodcastFeed() {
        [MMPodcastFeed]$Feed = $this.PodcastListPanel.GetSelectedFeed()

        If($null -EQ $Feed) {
            $this.FooterPanel.SetStatus('No podcast subscription selected to refresh.')

            Return
        }

        $this.FooterPanel.SetStatus("Refreshing '$($Feed.Title)'...")
        $this.PodcastService.StartSubscribeOrRefreshFeedAsync($Feed.FeedUrl, $true)
    }

    [Void]RefreshAllPodcastFeeds() {
        If($this.PodcastService.Subscriptions.Count -EQ 0) {
            $this.FooterPanel.SetStatus('No subscribed podcasts to refresh.')

            Return
        }

        $this.FooterPanel.SetStatus('Refreshing all subscribed podcasts...')
        $this.PodcastService.StartRefreshAllAsync()
    }

    [Void]SortPodcastSubscriptionsAscending() {
        If(($null -EQ $this.PodcastService) -OR ($this.PodcastService.Subscriptions.Count -EQ 0)) {
            $this.FooterPanel.SetStatus('No subscribed podcasts to sort.')

            Return
        }

        [MMPodcastFeed]$CurFeed = $this.PodcastListPanel.GetSelectedFeed()
        [String]$SelectedId     = ($null -NE $CurFeed) ? $CurFeed.Id : ''

        $null = $this.PodcastService.SortSubscriptionsAscending()
        $this.SyncPodcastPanelsFromState($SelectedId)
        $this.FooterPanel.SetStatus('Podcasts sorted alphabetically (A-Z)')
    }

    [Void]ToggleSelectedPodcastEpisodePlayed() {
        [MMPodcastEpisode]$Ep = $this.PodcastEpisodePanel.GetSelectedEpisode()

        If($null -EQ $Ep) {
            Return
        }

        [Boolean]$NowPlayed = $this.PodcastService.ToggleEpisodePlayed($Ep)
        [Int]$PrunedCount   = 0

        If($NowPlayed -EQ $true) {
            [String]$ActiveGuid = (($this.IsPlayingPodcast -EQ $true) -AND ($null -NE $this.ActivePodcastEpisode) -AND ($this.MediaPlayer.IsStopped() -EQ $false)) ? $this.ActivePodcastEpisode.Guid : ''
            $PrunedCount        = $this.PodcastService.CleanupExpiredCompletedDownloads($ActiveGuid)
        }

        $this.SyncPodcastPanelsFromState('')

        If($PrunedCount -GT 0) {
            $this.FooterPanel.SetStatus("Marked '$($Ep.Title)' as played (removed $($PrunedCount) expired download(s))")
        } Else {
            $this.FooterPanel.SetStatus(($NowPlayed -EQ $true) ? "Marked '$($Ep.Title)' as played" : "Marked '$($Ep.Title)' as unplayed")
        }
    }

    [Void]SeekPodcastRelative(
        [Int]$DeltaMs
    ) {
        $this.SeekRelative($DeltaMs)

        If(($this.IsPlayingPodcast -EQ $true) -AND ($null -NE $this.ActivePodcastEpisode)) {
            $this.PodcastService.UpdatePlaybackProgress($this.ActivePodcastEpisode, $this.MediaPlayer.PositionMs, $this.MediaPlayer.DurationMs)
        }
    }

    [Void]FlushCurrentPodcastProgress(
        [Boolean]$SaveToDisk
    ) {
        If(($this.IsPlayingPodcast -EQ $false) -OR ($null -EQ $this.ActivePodcastEpisode) -OR ($null -EQ $this.PodcastService)) {
            Return
        }

        If($this.MediaPlayer.IsStopped() -EQ $false) {
            $this.PodcastService.UpdatePlaybackProgress($this.ActivePodcastEpisode, $this.MediaPlayer.PositionMs, $this.MediaPlayer.DurationMs)
        }

        If($SaveToDisk -EQ $true) {
            $null = $this.PodcastService.Save()
        }
    }

    [Void]UpdateActivePodcastProgress(
        [Double]$DeltaTime
    ) {
        If(($this.IsPlayingPodcast -EQ $false) -OR ($null -EQ $this.ActivePodcastEpisode) -OR ($this.MediaPlayer.IsPlaying() -EQ $false)) {
            Return
        }

        $this.PodcastService.UpdatePlaybackProgress($this.ActivePodcastEpisode, $this.MediaPlayer.PositionMs, $this.MediaPlayer.DurationMs)
        $this.PodcastProgressSaveTimer += $DeltaTime

        If($this.PodcastProgressSaveTimer -GE [MMPodcastService]::ProgressSaveInterval) {
            $this.PodcastProgressSaveTimer = 0.0
            $null                          = $this.PodcastService.Save()
        }
    }

    [MMPodcastEpisode]GetFullscreenPodcastEpisode() {
        If(($this.IsPlayingPodcast -EQ $true) -AND ($null -NE $this.ActivePodcastEpisode)) {
            Return $this.ActivePodcastEpisode
        }

        Return $this.PodcastEpisodePanel.GetSelectedEpisode()
    }

    [Void]SyncPodcastFullscreenFromState() {
        [MMPodcastEpisode]$TargetEp = $this.GetFullscreenPodcastEpisode()
        [String]$ArtPath            = $this.PodcastService.GetCachedArtworkPathForEpisode($TargetEp)

        $this.PodcastFullscreenPanel.SetEpisode($TargetEp, $ArtPath)
        $this.PodcastFullscreenPanel.SyncFromPlayer($this.MediaPlayer)
    }

    [Void]TryOpenPodcastFullscreen(
        [Context]$Context
    ) {
        [MMPodcastEpisode]$TargetEp = $this.GetFullscreenPodcastEpisode()

        If($null -EQ $TargetEp) {
            $this.FooterPanel.SetStatus('Select or play a podcast episode to enter Fullscreen Mode.')

            Return
        }

        [MMPodcastFeed]$TargetFeed = $this.PodcastService.FindFeedById($TargetEp.FeedId)

        If(($null -NE $TargetFeed) -AND ($TargetFeed.ArtworkUrl.Length -GT 0) -AND ($this.PodcastService.GetCachedArtworkPathForEpisode($TargetEp).Length -EQ 0)) {
            $this.PodcastService.StartFetchArtworkAsync($TargetFeed.Id, $TargetFeed.ArtworkUrl, $false)
        }

        $this.AppState.Trigger('OpenPodcastFullscreen', $Context)
    }

    [Void]TryOpenVisualizer(
        [Context]$Context
    ) {
        If($this.MediaPlayer.IsPlaying() -EQ $false) {
            $this.FooterPanel.SetStatus('Start playing an audio track to enter Visualizer Mode.')

            Return
        }

        If($this.MediaPlayer.IsEqualizerBypassedForCurrentTrack() -EQ $true) {
            $this.OpenMidiVisualizerNotice($Context, 'OpenNoticeModal')

            Return
        }

        $this.AppState.Trigger('OpenVisualizer', $Context)
    }

    [Void]SyncRadioPanelsFromState() {
        If($null -EQ $this.RadioService) {
            Return
        }

        $this.RadioPlaybackPanel.SyncFromRadio($this.RadioService)
        $this.RadioBroadcastPanel.SyncFromRadio($this.RadioService)
        $this.RadioEqualizerPanel.SyncFromService($this.RadioService.EqualizerService)

        If($this.RadioPlaylistPanel.PlaylistList.Items.Count -NE $this.RadioService.Playlist.Tracks.Count) {
            $this.RadioPlaylistPanel.SyncFromPlaylist($this.RadioService.Playlist, -1)
        } Else {
            $this.RadioPlaylistPanel.UpdatePlayingIndex($this.RadioService.Playlist.CurrentIndex)
        }
    }

    [Void]SetRadioFocusZone(
        [RadioFocusZone]$Zone,
        [Context]$Context
    ) {
        $this.RadioPlaybackPanel.UnfocusAllElements($Context)
        $this.RadioBroadcastPanel.UnfocusAllElements($Context)
        $this.RadioPlaylistPanel.UnfocusAllElements($Context)
        $this.RadioEqualizerPanel.UnfocusAllElements($Context)

        $this.RadioPlaybackPanel.SetFocusedBorderHighlight($false)
        $this.RadioBroadcastPanel.SetFocusedBorderHighlight($false)
        $this.RadioPlaylistPanel.SetFocusedBorderHighlight($false)
        $this.RadioEqualizerPanel.SetFocusedBorderHighlight($false)

        $this.ActiveRadioFocusZone = $Zone

        Switch($Zone) {
            ([RadioFocusZone]::PlaybackControls) {
                $this.RadioPlaybackPanel.SetFocusedBorderHighlight($true)
                $this.RadioPlaybackPanel.FocusElementByKey(12, $Context)

                Break
            }

            ([RadioFocusZone]::BroadcastInfo) {
                $this.RadioBroadcastPanel.SetFocusedBorderHighlight($true)
                $this.RadioBroadcastPanel.FocusElementByKey(10, $Context)

                Break
            }

            ([RadioFocusZone]::Playlist) {
                $this.RadioPlaylistPanel.SetFocusedBorderHighlight($true)
                $this.RadioPlaylistPanel.FocusFirst($Context)

                Break
            }

            ([RadioFocusZone]::Equalizer) {
                $this.RadioEqualizerPanel.SetFocusedBorderHighlight($true)
                $this.RadioEqualizerPanel.FocusDefaultEntry($Context)

                Break
            }
        }
    }

    [Void]CycleRadioFocusZone(
        [Boolean]$Reverse,
        [Context]$Context
    ) {
        [RadioFocusZone[]]$Order = @(
            [RadioFocusZone]::BroadcastInfo,
            [RadioFocusZone]::Playlist,
            [RadioFocusZone]::Equalizer,
            [RadioFocusZone]::PlaybackControls
        )
        [Int]$CurIdx = [Array]::IndexOf($Order, $this.ActiveRadioFocusZone)

        If($CurIdx -LT 0) {
            $CurIdx = 0
        } Else {
            [Int]$Step = ($Reverse -EQ $true) ? -1 : 1
            $CurIdx    = ($CurIdx + $Step + $Order.Length) % $Order.Length
        }

        $this.SetRadioFocusZone($Order[$CurIdx], $Context)
    }

    [Void]OpenRadioPlaylistPrompt(
        [Context]$Context
    ) {
        $this.RadioPlaylistPromptReturnState = ($this.ActivePrimaryMode -EQ 'PBStateRadioPlayer') ? 'PBStateRadioPlayer' : (($this.ActivePrimaryMode -EQ 'PBStatePodcastPlayer') ? 'PBStatePodcastPlayer' : 'PBStateMainPlayer')
        $this.AppState.Trigger('OpenRadioPlaylistPrompt', $Context)
    }

    [Void]PlaySelectedRadioPlaylistItem() {
        [Int]$SelectedIdx = $this.RadioPlaylistPanel.GetSelectedTrackIndex()

        If($SelectedIdx -LT 0) {
            Return
        }

        $null = $this.RadioService.PlayTrackAtIndex($SelectedIdx)
        $this.SyncRadioPanelsFromState()
    }

    [Void]ToggleRadioBroadcast() {
        $null = $this.RadioService.ToggleBroadcast()
        $this.UpdateOnAirIndicators()
        $this.SyncRadioPanelsFromState()
    }

    [Void]ToggleRadioEqualizer() {
        [Boolean]$Enabled = $this.RadioService.EqualizerService.ToggleEnabled()

        $this.RadioEqualizerPanel.InlineStatusOverride = ''
        $this.RadioEqualizerPanel.SyncFromService($this.RadioService.EqualizerService)
        $this.RadioPlaybackPanel.SyncFromRadio($this.RadioService)
        $this.FooterPanel.SetStatus(($Enabled -EQ $true) ? "Radio EQ: On ($($this.RadioService.EqualizerService.ActivePresetName))" : 'Radio EQ: Off')
    }

    [Void]CycleRadioEqualizerPreset(
        [Int]$Direction
    ) {
        [String]$NewPreset = $this.RadioService.EqualizerService.CyclePreset($Direction)

        $this.RadioEqualizerPanel.InlineStatusOverride = ''
        $this.RadioEqualizerPanel.SyncFromService($this.RadioService.EqualizerService)
        $this.RadioPlaybackPanel.SyncFromRadio($this.RadioService)
        $this.FooterPanel.SetStatus("Radio EQ preset: $($NewPreset)")
    }

    [Void]SetRadioEqualizerPreamp(
        [Int]$GainDb
    ) {
        $this.RadioService.EqualizerService.SetPreampDb($GainDb)

        $this.RadioEqualizerPanel.InlineStatusOverride = ''
        $this.RadioEqualizerPanel.SyncFromService($this.RadioService.EqualizerService)
        $this.RadioPlaybackPanel.SyncFromRadio($this.RadioService)
        $this.FooterPanel.SetStatus("Radio EQ Preamp: $($this.RadioService.EqualizerService.PreampDb) dB (Custom)")
    }

    [Void]SetRadioEqualizerBand(
        [Int]$BandIndex,
        [Int]$GainDb
    ) {
        $this.RadioService.EqualizerService.SetBandGainDb($BandIndex, $GainDb)

        [String]$Label = [MMEqualizerService]::BandLabels[$BandIndex]

        $this.RadioEqualizerPanel.InlineStatusOverride = ''
        $this.RadioEqualizerPanel.SyncFromService($this.RadioService.EqualizerService)
        $this.RadioPlaybackPanel.SyncFromRadio($this.RadioService)
        $this.FooterPanel.SetStatus("Radio EQ $($Label) Hz: $($this.RadioService.EqualizerService.BandGainsDb[$BandIndex]) dB (Custom)")
    }

    [Hashtable]SaveRadioEqualizerUserPreset(
        [String]$PresetName
    ) {
        [Hashtable]$SaveResult = $this.RadioService.EqualizerService.SaveUserPreset($PresetName)

        If($SaveResult.Success -EQ $true) {
            $this.FooterPanel.SetStatus("Radio: $($SaveResult.Message)")
        } Else {
            $this.FooterPanel.SetError($SaveResult.Message)
        }

        Return $SaveResult
    }

    [Void]DeleteActiveRadioEqualizerPreset() {
        [Hashtable]$DelResult = $this.RadioService.EqualizerService.DeleteUserPreset($this.RadioService.EqualizerService.ActivePresetName)

        If($DelResult.Success -EQ $true) {
            $this.RadioEqualizerPanel.SetInlineStatus($DelResult.Message, $false)
            $this.RadioEqualizerPanel.SyncFromService($this.RadioService.EqualizerService)
            $this.RadioPlaybackPanel.SyncFromRadio($this.RadioService)
            $this.FooterPanel.SetStatus("Radio: $($DelResult.Message)")
        } Else {
            $this.RadioEqualizerPanel.SetInlineStatus($DelResult.Message, $true)
            $this.FooterPanel.SetStatus($DelResult.Message)
        }
    }

    [Void]ResetRadioEqualizerFlat() {
        $this.RadioService.EqualizerService.ResetToFlat()

        $this.RadioEqualizerPanel.InlineStatusOverride = ''
        $this.RadioEqualizerPanel.SyncFromService($this.RadioService.EqualizerService)
        $this.RadioPlaybackPanel.SyncFromRadio($this.RadioService)
        $this.FooterPanel.SetStatus('Radio EQ reset to Flat')
    }

    [Void]Cleanup() {
        $this.FlushCurrentPodcastProgress($true)

        If($null -NE $this.RadioService) {
            $this.RadioService.Dispose()
        }

        If($null -NE $this.PodcastService) {
            $this.PodcastService.Cleanup()
        }

        If($null -NE $this.NotificationService) {
            $this.NotificationService.Dispose()
        }

        If($null -NE $this.MediaPlayer) {
            $this.MediaPlayer.Dispose()
        }

        ([AppCore]$this).Cleanup()
    }

    [String]TruncateDisplayText(
        [String]$Text,
        [Int]$MaxWidth
    ) {
        Return Format-TruncatedText $Text $MaxWidth
    }
}
