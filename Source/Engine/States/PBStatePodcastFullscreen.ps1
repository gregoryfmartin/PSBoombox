using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# PB STATE PODCAST FULLSCREEN
#
# FULLSCREEN PODCAST NOW-PLAYING VIEW RENDERING ALBUM ARTWORK AND SCROLLABLE
# EPISODE METADATA/SHOW NOTES WHILE KEEPING GLOBAL PLAYBACK CONTROLS ACTIVE.
#
###############################################################################

Class PBStatePodcastFullscreen : SMState {
    PBStatePodcastFullscreen() : base('PBStatePodcastFullscreen') {
        $this.OnEnter = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [AppCore]$Core = $Context.References[[SMState]::ContextBoomboxCore]

            If($Core.IsSuspendedForResize -EQ $true) {
                $Core.IsSuspendedForResize = $false
                $Core.PendingScreenClear   = $true
                $Core.PodcastFullscreenPanel.Dirty = $true

                Return
            }

            $Core.PlaybackPanel.UnfocusAllElements($Context)
            $Core.PodcastListPanel.UnfocusAllElements($Context)
            $Core.PodcastEpisodePanel.UnfocusAllElements($Context)

            $Core.PlaybackPanel.Deactivate($Context)
            $Core.PodcastListPanel.Deactivate($Context)
            $Core.PodcastEpisodePanel.Deactivate($Context)
            $Core.FooterPanel.Deactivate($Context)

            $Core.PendingScreenClear = $true
            $Core.SyncPodcastFullscreenFromState()
            $Core.PodcastFullscreenPanel.Dirty = $true
        }

        $this.OnExit = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [AppCore]$Core = $Context.References[[SMState]::ContextBoomboxCore]

            If($null -NE $Core.ArtworkRenderer) {
                [String]$ClearSeq = $Core.ArtworkRenderer.BuildClearSequence()

                If(($ClearSeq.Length -GT 0) -AND ([Console]::IsOutputRedirected -EQ $false)) {
                    Write-Host $ClearSeq -NoNewline
                }
            }

            If($Core.IsSuspendedForResize -EQ $true) {
                Return
            }

            $Core.PendingScreenClear = $true
            $Core.PlaybackPanel.SetAllElementsDirty()
            $Core.PodcastListPanel.SetAllElementsDirty()
            $Core.PodcastEpisodePanel.SetAllElementsDirty()
            $Core.FooterPanel.SetAllElementsDirty()
        }

        $this.OnUpdate = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [PBStatePodcastFullscreen]$SelfState = $Context.References[[SMState]::ContextSelfState]
            [AppCore]$Core                       = $Context.References[[SMState]::ContextBoomboxCore]
            [Double]$DeltaTime                   = $Context.References[[SMState]::ContextDeltaTime]
            [List[ConsoleKeyInfo]]$KeysPressed   = $Context.References[[SMState]::ContextKeysPressed]
            [Boolean]$DidTransition              = $false

            If($null -NE $KeysPressed) {
                Foreach($KeyInfo in $KeysPressed) {
                    If($KeyInfo.Key -EQ [ConsoleKey]::Q) {
                        $Core.AppState.Trigger('Quit', $Context)
                        $DidTransition = $true

                        Break
                    }

                    If(($KeyInfo.Key -EQ [ConsoleKey]::V) -OR ($KeyInfo.Key -EQ [ConsoleKey]::Escape)) {
                        $Core.FooterPanel.SetStatus('Returned to Podcast Mode')
                        $Core.AppState.Trigger('ClosePodcastFullscreen', $Context)
                        $DidTransition = $true

                        Break
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::UpArrow) {
                        $Core.PodcastFullscreenPanel.ScrollNotes(-1)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::DownArrow) {
                        $Core.PodcastFullscreenPanel.ScrollNotes(1)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::PageUp) {
                        $Core.PodcastFullscreenPanel.ScrollNotes(-$Core.PodcastFullscreenPanel.NotesVisibleRows)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::PageDown) {
                        $Core.PodcastFullscreenPanel.ScrollNotes($Core.PodcastFullscreenPanel.NotesVisibleRows)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Home) {
                        $Core.PodcastFullscreenPanel.JumpNotesTo(0)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::End) {
                        $Core.PodcastFullscreenPanel.JumpNotesTo($Core.PodcastFullscreenPanel.WrappedNotes.Count)

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Spacebar) {
                        $Core.TogglePlayPause()

                        Continue
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::S) {
                        $Core.StopPlayback()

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

                    If($KeyInfo.Key -EQ [ConsoleKey]::B) {
                        $Core.ToggleNotifications()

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

            If($Core.AppState.CurrentState -NE 'PBStatePodcastFullscreen') {
                Return
            }

            $Core.SyncPodcastFullscreenFromState()

            Write-Host "$([ATControlSequences]::DrawOptimizeOn)" -NoNewline

            If($Core.PendingScreenClear -EQ $true) {
                If([Console]::IsOutputRedirected -EQ $false) {
                    Write-Host "$([ATControlSequences]::GenerateThemeClearScreenString())" -NoNewline
                }

                $Core.PendingScreenClear           = $false
                $Core.PodcastFullscreenPanel.Dirty = $true
            }

            [MMPodcastEpisode]$TargetEp = $Core.GetFullscreenPodcastEpisode()
            [MMPodcastFeed]$TargetFeed  = ($null -NE $TargetEp) ? $Core.PodcastService.FindFeedById($TargetEp.FeedId) : $Core.PodcastListPanel.GetSelectedFeed()

            $Core.PodcastFullscreenPanel.Draw($Core.MediaPlayer, $TargetFeed)
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $null = $SelfState
        }
    }
}
