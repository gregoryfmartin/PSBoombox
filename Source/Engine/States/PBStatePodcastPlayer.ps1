using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# PB STATE PODCAST PLAYER
#
# DEDICATED PODCAST MODE SCREEN WITH SUBSCRIPTIONS PANE (LEFT), EPISODE LIST
# (RIGHT), SHARED TOP PLAYBACK CONTROLS, AND DOWNLOAD/STREAMING ACTIONS.
#
###############################################################################

Class PBStatePodcastPlayer : SMState {
    PBStatePodcastPlayer() : base('PBStatePodcastPlayer') {
        $this.OnEnter = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [AppCore]$Core            = $Context.References[[SMState]::ContextBoomboxCore]
            $Core.ActivePrimaryMode   = 'PBStatePodcastPlayer'
            $Core.IsSuspendedForResize = $false
            $Core.PendingScreenClear   = $true

            $Core.EnterAlternateScreen()

            If($Core.PlaybackPanel.IsActive() -EQ $false) {
                $Core.PlaybackPanel.Activate($Context)
            }

            If($Core.PodcastListPanel.IsActive() -EQ $false) {
                $Core.PodcastListPanel.Activate($Context)
            }

            If($Core.PodcastEpisodePanel.IsActive() -EQ $false) {
                $Core.PodcastEpisodePanel.Activate($Context)
            }

            If($Core.FooterPanel.IsActive() -EQ $false) {
                $Core.FooterPanel.Activate($Context)
            }

            If($Core.PodcastPanelsSyncDirty -EQ $true) {
                $Core.SyncPodcastPanelsFromState()
            } Else {
                $Core.SyncAllPanelsFromState()
            }

            $Core.PlaybackPanel.SetAllElementsDirty()
            $Core.PodcastListPanel.SetAllElementsDirty()
            $Core.PodcastEpisodePanel.SetAllElementsDirty()
            $Core.FooterPanel.SetAllElementsDirty()

            $Core.SetPodcastFocusZone($Core.ActivePodcastFocusZone, $Context)
        }

        $this.OnExit = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context
        }

        $this.OnUpdate = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [PBStatePodcastPlayer]$SelfState   = $Context.References[[SMState]::ContextSelfState]
            [AppCore]$Core                     = $Context.References[[SMState]::ContextBoomboxCore]
            [Double]$DeltaTime                 = $Context.References[[SMState]::ContextDeltaTime]
            [List[ConsoleKeyInfo]]$KeysPressed = $Context.References[[SMState]::ContextKeysPressed]
            [List[ConsoleKeyInfo]]$ChildKeys   = [List[ConsoleKeyInfo]]::new()
            [Boolean]$DidTransition            = $false

            If($null -NE $KeysPressed) {
                Foreach($KeyInfo in $KeysPressed) {
                    If(($KeyInfo.Key -EQ [ConsoleKey]::Q) -OR ($KeyInfo.Key -EQ [ConsoleKey]::Escape)) {
                        $Core.RequestQuit($Context)
                        $DidTransition = $true

                        Break
                    }

                    If([PBConfigService]::IsModeCycleHotkey($KeyInfo) -EQ $true) {
                        $Core.AppState.Trigger('OpenRadioMode', $Context)
                        $DidTransition = $true

                        Break
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::A) {
                        $Core.AppState.Trigger('OpenPodcastSubscribe', $Context)
                        $DidTransition = $true

                        Break
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::E) {
                        $Core.AppState.Trigger('OpenEqualizer', $Context)
                        $DidTransition = $true

                        Break
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::T) {
                        $Core.AppState.Trigger('OpenThemeSelector', $Context)
                        $DidTransition = $true

                        Break
                    }

                    If([PBConfigService]::IsHelpHotkey($KeyInfo) -EQ $true) {
                        $Core.AppState.Trigger('OpenHelp', $Context)
                        $DidTransition = $true

                        Break
                    }

                    If([PBConfigService]::IsOptionsHotkey($KeyInfo) -EQ $true) {
                        $Core.AppState.Trigger('OpenOptions', $Context)
                        $DidTransition = $true

                        Break
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::V) {
                        $Core.TryOpenPodcastFullscreen($Context)

                        If($Core.AppState.CurrentState -NE 'PBStatePodcastPlayer') {
                            $DidTransition = $true

                            Break
                        }

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Tab) {
                        [Boolean]$Reverse = (($KeyInfo.Modifiers -BAND [ConsoleModifiers]::Shift) -EQ [ConsoleModifiers]::Shift)
                        $Core.CyclePodcastFocusZone($Reverse, $Context)

                        Continue
                    }

                    If(($KeyInfo.Key -EQ [ConsoleKey]::Add) -OR ($KeyInfo.Key -EQ [ConsoleKey]::OemPlus)) {
                        $Core.AdjustVolume(5)

                        Continue
                    }

                    If(($KeyInfo.Key -EQ [ConsoleKey]::Subtract) -OR ($KeyInfo.Key -EQ [ConsoleKey]::OemMinus)) {
                        $Core.AdjustVolume(-5)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::M) {
                        $Core.ToggleMute()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::S) {
                        $Core.StopPlayback()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::N) {
                        $Core.PlayNextTrack($true)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::P) {
                        $Core.PlayPreviousTrack()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Oem4) {
                        $Core.SeekPodcastRelative(-15000)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Oem6) {
                        $Core.SeekPodcastRelative(30000)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::F5) {
                        If(($KeyInfo.Modifiers -BAND [ConsoleModifiers]::Shift) -EQ [ConsoleModifiers]::Shift) {
                            $Core.RefreshAllPodcastFeeds()
                        } Else {
                            $Core.RefreshSelectedPodcastFeed()
                        }

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::U) {
                        $Core.RefreshSelectedPodcastFeed()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::L) {
                        $Core.SortPodcastSubscriptionsAscending()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Spacebar) {
                        [UIBase]$FocusedControl = $Core.PlaybackPanel.GetFocusedElement()

                        If(($Core.ActivePodcastFocusZone -EQ [PodcastFocusZone]::PlaybackControls) -AND ($FocusedControl -IS [UIButton])) {
                            $ChildKeys.Add($KeyInfo)
                        } Else {
                            $Core.TogglePlayPause()
                        }

                        Continue
                    }

                    If($Core.ActivePodcastFocusZone -EQ [PodcastFocusZone]::Subscriptions) {
                        If(($KeyInfo.Key -EQ [ConsoleKey]::Delete) -OR ($KeyInfo.Key -EQ [ConsoleKey]::X)) {
                            $Core.UnsubscribeSelectedPodcast()

                            Continue
                        }

                        If($KeyInfo.Key -EQ [ConsoleKey]::Enter) {
                            $Core.SetPodcastFocusZone([PodcastFocusZone]::Episodes, $Context)

                            Continue
                        }

                        $ChildKeys.Add($KeyInfo)

                        Continue
                    }

                    If($Core.ActivePodcastFocusZone -EQ [PodcastFocusZone]::Episodes) {
                        If($KeyInfo.Key -EQ [ConsoleKey]::Enter) {
                            $Core.PlaySelectedPodcastEpisode()

                            Continue
                        }

                        If($KeyInfo.Key -EQ [ConsoleKey]::D) {
                            $Core.DownloadSelectedPodcastEpisode()

                            Continue
                        }

                        If(($KeyInfo.Key -EQ [ConsoleKey]::Delete) -OR ($KeyInfo.Key -EQ [ConsoleKey]::X)) {
                            $Core.DeleteSelectedPodcastEpisodeDownload()

                            Continue
                        }

                        If($KeyInfo.Key -EQ [ConsoleKey]::K) {
                            $Core.ToggleSelectedPodcastEpisodePlayed()

                            Continue
                        }

                        $ChildKeys.Add($KeyInfo)

                        Continue
                    }

                    If($Core.ActivePodcastFocusZone -EQ [PodcastFocusZone]::PlaybackControls) {
                        If($Core.PlaybackPanel.HandleZoneNavigationKey($KeyInfo, $Context) -EQ $false) {
                            $ChildKeys.Add($KeyInfo)
                        }

                        Continue
                    }
                }
            }

            If($DidTransition -EQ $true) {
                Return
            }

            $Core.MediaPlayer.Update($DeltaTime)
            $Core.UpdateActivePodcastProgress($DeltaTime)
            $Core.PodcastService.PollAsyncOperations()
            $Core.PlaybackPanel.SyncFromPlayer($Core.MediaPlayer, $Core.Playlist)

            [List[ConsoleKeyInfo]]$EmptyKeys = [List[ConsoleKeyInfo]]::new()

            If($Core.ActivePodcastFocusZone -EQ [PodcastFocusZone]::PlaybackControls) {
                $Context.References[[SMState]::ContextKeysPressed] = $ChildKeys
                $Core.PlaybackPanel.Update($Context)
                $Context.References[[SMState]::ContextKeysPressed] = $EmptyKeys
                $Core.PodcastListPanel.Update($Context)
                $Core.PodcastEpisodePanel.Update($Context)
            } Elseif($Core.ActivePodcastFocusZone -EQ [PodcastFocusZone]::Subscriptions) {
                $Context.References[[SMState]::ContextKeysPressed] = $ChildKeys
                $Core.PodcastListPanel.Update($Context)
                $Context.References[[SMState]::ContextKeysPressed] = $EmptyKeys
                $Core.PlaybackPanel.Update($Context)
                $Core.PodcastEpisodePanel.Update($Context)
            } Else {
                $Context.References[[SMState]::ContextKeysPressed] = $ChildKeys
                $Core.PodcastEpisodePanel.Update($Context)
                $Context.References[[SMState]::ContextKeysPressed] = $EmptyKeys
                $Core.PlaybackPanel.Update($Context)
                $Core.PodcastListPanel.Update($Context)
            }

            $Core.FooterPanel.Update($Context)

            If($null -NE $KeysPressed) {
                $Context.References[[SMState]::ContextKeysPressed] = $KeysPressed
            }

            Write-Host "$([ATControlSequences]::DrawOptimizeOn)" -NoNewline

            If($Core.PendingScreenClear -EQ $true) {
                If([Console]::IsOutputRedirected -EQ $false) {
                    Write-Host "$([ATControlSequences]::GenerateThemeClearScreenString())" -NoNewline
                }

                $Core.PendingScreenClear = $false
            }

            $Core.PlaybackPanel.Draw()
            $Core.PodcastListPanel.Draw()
            $Core.PodcastEpisodePanel.Draw()
            $Core.FooterPanel.Draw()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $null = $SelfState
        }
    }
}
