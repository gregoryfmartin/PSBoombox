using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# PB STATE PODCAST SUBSCRIBE
#
# MODAL STATE FOR SUBSCRIBING VIA DIRECT RSS 2.0 URL OR LIVE ITUNES SEARCH.
#
###############################################################################

Class PBStatePodcastSubscribe : SMState {
    PBStatePodcastSubscribe() : base('PBStatePodcastSubscribe') {
        $this.OnEnter = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [AppCore]$Core = $Context.References[[SMState]::ContextBoomboxCore]

            If($Core.IsSuspendedForResize -EQ $true) {
                $Core.IsSuspendedForResize                    = $false
                $Core.PendingScreenClear                      = $true
                $Core.PodcastSubscribeModal.InteriorClearDirty = $true

                $Core.PlaybackPanel.SetAllElementsDirty()
                $Core.PodcastListPanel.SetAllElementsDirty()
                $Core.PodcastEpisodePanel.SetAllElementsDirty()
                $Core.FooterPanel.SetAllElementsDirty()
                $Core.PodcastSubscribeModal.SetAllElementsDirty()

                Return
            }

            $Core.PlaybackPanel.UnfocusAllElements($Context)
            $Core.PodcastListPanel.UnfocusAllElements($Context)
            $Core.PodcastEpisodePanel.UnfocusAllElements($Context)

            $Core.PlaybackPanel.Deactivate($Context)
            $Core.PodcastListPanel.Deactivate($Context)
            $Core.PodcastEpisodePanel.Deactivate($Context)

            $Core.PodcastSubscribeModal.ResetModal()

            $Core.PodcastSubscribeModal.OnSubmitQuery = {
                Param(
                    [String]$QueryText,
                    [Context]$SubmitContext
                )

                [String]$Clean = ($null -NE $QueryText) ? $QueryText.Trim() : ''

                If($Clean.Length -EQ 0) {
                    $Core.PodcastSubscribeModal.SetErrorStatus('Enter an RSS feed URL or search keywords.')

                    Return
                }

                If(($Clean.StartsWith('http://', [StringComparison]::OrdinalIgnoreCase) -EQ $true) -OR ($Clean.StartsWith('https://', [StringComparison]::OrdinalIgnoreCase) -EQ $true)) {
                    $Core.PodcastSubscribeModal.SetInfoStatus("Fetching RSS feed: $($Clean)...")
                    $Core.PodcastService.StartSubscribeOrRefreshFeedAsync($Clean, $false)
                } Else {
                    $Core.PodcastSubscribeModal.SetInfoStatus("Searching podcasts for '$($Clean)'...")
                    $Core.PodcastService.StartSearchAsync($Clean)
                }
            }.GetNewClosure()

            $Core.PodcastSubscribeModal.OnSelectResult = {
                Param(
                    [MMPodcastSearchResult]$ChosenResult,
                    [Context]$SelectContext
                )

                If(($null -NE $ChosenResult) -AND ($ChosenResult.FeedUrl.Length -GT 0)) {
                    $Core.PodcastSubscribeModal.SetInfoStatus("Subscribing to '$($ChosenResult.Title)'...")
                    $Core.PodcastService.StartSubscribeOrRefreshFeedAsync($ChosenResult.FeedUrl, $false)
                }
            }.GetNewClosure()

            $Core.PodcastSubscribeModal.OnCancel = {
                Param(
                    [Context]$CancelContext
                )

                $Core.AppState.Trigger('ClosePodcastSubscribe', [Context]::new(@{ [SMState]::ContextBoomboxCore = $Core }))
            }.GetNewClosure()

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
            $Core.PodcastSubscribeModal.ClearInterior()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $Core.PodcastSubscribeModal.Activate($Context)
            $Core.PodcastSubscribeModal.FocusElementByKey(1, $Context)
            $Core.FooterPanel.SetStatus('Subscribe: enter RSS URL or podcast search keywords')
        }

        $this.OnExit = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [AppCore]$Core = $Context.References[[SMState]::ContextBoomboxCore]

            If($Core.IsSuspendedForResize -EQ $true) {
                Return
            }

            $Core.PodcastSubscribeModal.UnfocusAllElements($Context)
            $Core.PodcastSubscribeModal.Deactivate($Context)
            $Core.PodcastSubscribeModal.ClearBoundingBox()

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

            [PBStatePodcastSubscribe]$SelfState  = $Context.References[[SMState]::ContextSelfState]
            [AppCore]$Core                      = $Context.References[[SMState]::ContextBoomboxCore]
            [Double]$DeltaTime                  = $Context.References[[SMState]::ContextDeltaTime]
            [List[ConsoleKeyInfo]]$KeysPressed  = $Context.References[[SMState]::ContextKeysPressed]
            [List[ConsoleKeyInfo]]$ModalKeys    = [List[ConsoleKeyInfo]]::new()

            If($null -NE $KeysPressed) {
                Foreach($KeyInfo in $KeysPressed) {
                    If($KeyInfo.Key -EQ [ConsoleKey]::Escape) {
                        $Core.FooterPanel.SetStatus('Podcast subscribe cancelled')
                        $Core.AppState.Trigger('ClosePodcastSubscribe', $Context)

                        Return
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Tab) {
                        [Int]$CurKey  = $Core.PodcastSubscribeModal.ActiveIndex
                        [Int]$NextKey = ($CurKey -EQ 1) ? 2 : 1
                        $Core.PodcastSubscribeModal.FocusElementByKey($NextKey, $Context)

                        Continue
                    }

                    If(($Core.PodcastSubscribeModal.ActiveIndex -EQ 1) -AND ($KeyInfo.Key -EQ [ConsoleKey]::DownArrow) -AND ($Core.PodcastSubscribeModal.ResultsList.Items.Count -GT 0)) {
                        $Core.PodcastSubscribeModal.FocusElementByKey(2, $Context)

                        Continue
                    }

                    If(($Core.PodcastSubscribeModal.ActiveIndex -EQ 2) -AND ($KeyInfo.Key -EQ [ConsoleKey]::UpArrow) -AND ($Core.PodcastSubscribeModal.ResultsList.SelectedIndex -EQ 0)) {
                        $Core.PodcastSubscribeModal.FocusElementByKey(1, $Context)

                        Continue
                    }

                    $ModalKeys.Add($KeyInfo)
                }
            }

            $Core.MediaPlayer.Update($DeltaTime)
            $Core.UpdateActivePodcastProgress($DeltaTime)
            $Core.PodcastService.PollAsyncOperations()

            If($Core.AppState.CurrentState -NE 'PBStatePodcastSubscribe') {
                Return
            }

            $Core.PlaybackPanel.SyncFromPlayer($Core.MediaPlayer, $Core.Playlist)

            $Context.References[[SMState]::ContextKeysPressed] = $ModalKeys

            $Core.PodcastSubscribeModal.Update($Context)
            $Core.FooterPanel.Update($Context)

            $Context.References[[SMState]::ContextKeysPressed] = $KeysPressed

            If($Core.AppState.CurrentState -NE 'PBStatePodcastSubscribe') {
                Return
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
            $Core.PodcastSubscribeModal.Draw()
            $Core.FooterPanel.Draw()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $null = $SelfState
        }
    }
}
