using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# PB STATE RADIO PLAYER
#
# DEDICATED TWO-ROW RADIO BROADCAST SCREEN WITH TOP RADIO PLAYBACK CONTROLS,
# UPPER-LEFT BROADCAST TELEMETRY, UPPER-RIGHT RADIO PLAYLIST, AND FULL-WIDTH
# EMBEDDED RADIO EQUALIZER.
#
###############################################################################

Class PBStateRadioPlayer : SMState {
    PBStateRadioPlayer() : base('PBStateRadioPlayer') {
        $this.OnEnter = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [AppCore]$Core             = $Context.References[[SMState]::ContextBoomboxCore]
            $Core.ActivePrimaryMode    = 'PBStateRadioPlayer'
            $Core.IsSuspendedForResize = $false
            $Core.PendingScreenClear   = $true

            $Core.EnterAlternateScreen()

            If($Core.RadioPlaybackPanel.IsActive() -EQ $false) {
                $Core.RadioPlaybackPanel.Activate($Context)
            }

            If($Core.RadioBroadcastPanel.IsActive() -EQ $false) {
                $Core.RadioBroadcastPanel.Activate($Context)
            }

            If($Core.RadioPlaylistPanel.IsActive() -EQ $false) {
                $Core.RadioPlaylistPanel.Activate($Context)
            }

            If($Core.RadioEqualizerPanel.IsActive() -EQ $false) {
                $Core.RadioEqualizerPanel.Activate($Context)
            }

            If($Core.FooterPanel.IsActive() -EQ $false) {
                $Core.FooterPanel.Activate($Context)
            }

            $Core.SyncRadioPanelsFromState()

            If($Core.RadioService.HasPlaylist() -EQ $false) {
                $Core.FooterPanel.SetStatus('Radio Mode ready (press O or select [Load Playlist] to load a playlist)')
            }

            $Core.RadioPlaybackPanel.SetAllElementsDirty()
            $Core.RadioBroadcastPanel.SetAllElementsDirty()
            $Core.RadioPlaylistPanel.SetAllElementsDirty()
            $Core.RadioEqualizerPanel.SetAllElementsDirty()
            $Core.FooterPanel.SetAllElementsDirty()

            $Core.SetRadioFocusZone($Core.ActiveRadioFocusZone, $Context)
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

            [PBStateRadioPlayer]$SelfState     = $Context.References[[SMState]::ContextSelfState]
            [AppCore]$Core                     = $Context.References[[SMState]::ContextBoomboxCore]
            [Double]$DeltaTime                 = $Context.References[[SMState]::ContextDeltaTime]
            [List[ConsoleKeyInfo]]$KeysPressed = $Context.References[[SMState]::ContextKeysPressed]
            [List[ConsoleKeyInfo]]$ChildKeys   = [List[ConsoleKeyInfo]]::new()
            [Boolean]$DidTransition            = $false

            If($null -NE $KeysPressed) {
                Foreach($KeyInfo in $KeysPressed) {
                    If(($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::Equalizer) -AND ($Core.RadioEqualizerPanel.IsNamingPreset -EQ $true)) {
                        $null = $Core.RadioEqualizerPanel.HandlePanelKey($KeyInfo, $Context, $Core.RadioService.EqualizerService)

                        Continue
                    }

                    If(($KeyInfo.Key -EQ [ConsoleKey]::Q) -OR ($KeyInfo.Key -EQ [ConsoleKey]::Escape)) {
                        $Core.RequestQuit($Context)
                        $DidTransition = $true

                        Break
                    }

                    If([PBConfigService]::IsModeCycleHotkey($KeyInfo) -EQ $true) {
                        $Core.AppState.Trigger('OpenMainPlayer', $Context)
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

                    If($KeyInfo.Key -EQ [ConsoleKey]::T) {
                        $Core.AppState.Trigger('OpenThemeSelector', $Context)
                        $DidTransition = $true

                        Break
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::O) {
                        $Core.OpenRadioPlaylistPrompt($Context)
                        $DidTransition = $true

                        Break
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::B) {
                        $Core.ToggleRadioBroadcast()

                        Continue
                    }

                    # E AND V ARE EXPLICITLY DISABLED IN RADIO MODE
                    If(($KeyInfo.Key -EQ [ConsoleKey]::E) -OR ($KeyInfo.Key -EQ [ConsoleKey]::V)) {
                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Tab) {
                        [Boolean]$Reverse = (($KeyInfo.Modifiers -BAND [ConsoleModifiers]::Shift) -EQ [ConsoleModifiers]::Shift)
                        $Core.CycleRadioFocusZone($Reverse, $Context)

                        Continue
                    }

                    If(($KeyInfo.Key -EQ [ConsoleKey]::Add) -OR ($KeyInfo.Key -EQ [ConsoleKey]::OemPlus)) {
                        $Core.RadioService.AdjustVolume(5)

                        Continue
                    }

                    If(($KeyInfo.Key -EQ [ConsoleKey]::Subtract) -OR ($KeyInfo.Key -EQ [ConsoleKey]::OemMinus)) {
                        $Core.RadioService.AdjustVolume(-5)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::M) {
                        $null = $Core.RadioService.ToggleMute()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::N) {
                        $null = $Core.RadioService.PlayNext($true)
                        $Core.SyncRadioPanelsFromState()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::P) {
                        $null = $Core.RadioService.PlayPrevious()
                        $Core.SyncRadioPanelsFromState()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::S) {
                        $Core.RadioService.Stop()
                        $Core.SyncRadioPanelsFromState()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::R) {
                        $null = $Core.RadioService.CycleRepeatMode()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::H) {
                        $null = $Core.RadioService.ToggleShuffle()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Spacebar) {
                        If($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::PlaybackControls) {
                            [UIBase]$FocusedCtrl = $Core.RadioPlaybackPanel.GetFocusedElement()

                            If($FocusedCtrl -IS [UIButton]) {
                                $ChildKeys.Add($KeyInfo)
                            } Else {
                                $null = $Core.RadioService.PlayOrTogglePause()
                            }
                        } Elseif($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::BroadcastInfo) {
                            [UIBase]$FocusedBcast = $Core.RadioBroadcastPanel.GetFocusedElement()

                            If($FocusedBcast -IS [UIButton]) {
                                $ChildKeys.Add($KeyInfo)
                            } Else {
                                $null = $Core.RadioService.PlayOrTogglePause()
                            }
                        } Elseif($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::Equalizer) {
                            [UIBase]$FocusedEq = $Core.RadioEqualizerPanel.GetFocusedElement()

                            If($FocusedEq -IS [UIButton]) {
                                $null = $Core.RadioEqualizerPanel.HandlePanelKey($KeyInfo, $Context, $Core.RadioService.EqualizerService)
                            } Else {
                                $null = $Core.RadioService.PlayOrTogglePause()
                            }
                        } Else {
                            $null = $Core.RadioService.PlayOrTogglePause()
                        }

                        Continue
                    }

                    If($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::PlaybackControls) {
                        If($Core.RadioPlaybackPanel.HandleZoneNavigationKey($KeyInfo, $Context) -EQ $false) {
                            $ChildKeys.Add($KeyInfo)
                        }

                        Continue
                    }

                    If($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::BroadcastInfo) {
                        If($Core.RadioBroadcastPanel.HandleZoneNavigationKey($KeyInfo, $Context) -EQ $false) {
                            $ChildKeys.Add($KeyInfo)
                        }

                        Continue
                    }

                    If($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::Playlist) {
                        If($KeyInfo.Key -EQ [ConsoleKey]::Enter) {
                            $Core.PlaySelectedRadioPlaylistItem()

                            Continue
                        }

                        $ChildKeys.Add($KeyInfo)

                        Continue
                    }

                    If($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::Equalizer) {
                        $null = $Core.RadioEqualizerPanel.HandlePanelKey($KeyInfo, $Context, $Core.RadioService.EqualizerService)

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
            $Core.SyncRadioPanelsFromState()

            [List[ConsoleKeyInfo]]$EmptyKeys = [List[ConsoleKeyInfo]]::new()

            If($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::PlaybackControls) {
                $Context.References[[SMState]::ContextKeysPressed] = $ChildKeys
                $Core.RadioPlaybackPanel.Update($Context)
            } Else {
                $Context.References[[SMState]::ContextKeysPressed] = $EmptyKeys
                $Core.RadioPlaybackPanel.Update($Context)
            }

            If($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::BroadcastInfo) {
                $Context.References[[SMState]::ContextKeysPressed] = $ChildKeys
                $Core.RadioBroadcastPanel.Update($Context)
            } Else {
                $Context.References[[SMState]::ContextKeysPressed] = $EmptyKeys
                $Core.RadioBroadcastPanel.Update($Context)
            }

            If($Core.ActiveRadioFocusZone -EQ [RadioFocusZone]::Playlist) {
                $Context.References[[SMState]::ContextKeysPressed] = $ChildKeys
                $Core.RadioPlaylistPanel.Update($Context)
            } Else {
                $Context.References[[SMState]::ContextKeysPressed] = $EmptyKeys
                $Core.RadioPlaylistPanel.Update($Context)
            }

            $Context.References[[SMState]::ContextKeysPressed] = $EmptyKeys
            $Core.RadioEqualizerPanel.Update($Context)
            $Core.FooterPanel.Update($Context)

            If($null -NE $KeysPressed) {
                $Context.References[[SMState]::ContextKeysPressed] = $KeysPressed
            }

            If($Core.AppState.CurrentState -NE 'PBStateRadioPlayer') {
                Return
            }

            Write-Host "$([ATControlSequences]::DrawOptimizeOn)" -NoNewline

            If($Core.PendingScreenClear -EQ $true) {
                If([Console]::IsOutputRedirected -EQ $false) {
                    Write-Host "$([ATControlSequences]::GenerateThemeClearScreenString())" -NoNewline
                }

                $Core.PendingScreenClear = $false
            }

            $Core.DrawPrimaryPanels()
            $Core.FooterPanel.Draw()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline
        }
    }
}