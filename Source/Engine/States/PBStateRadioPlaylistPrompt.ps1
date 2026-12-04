using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# PB STATE RADIO PLAYLIST PROMPT
#
# MODAL PATH PROMPT FOR LOADING A RADIO MODE PLAYLIST (.M3U/.M3U8/.PLS/.WPL).
# CANCELLING RETURNS TO PBSTATERADIOPLAYER CLEANLY.
#
###############################################################################

Class PBStateRadioPlaylistPrompt : SMState {
    PBStateRadioPlaylistPrompt() : base('PBStateRadioPlaylistPrompt') {
        $this.OnEnter = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [AppCore]$Core = $Context.References[[SMState]::ContextBoomboxCore]

            If($Core.IsSuspendedForResize -EQ $true) {
                $Core.IsSuspendedForResize         = $false
                $Core.PendingScreenClear           = $true
                $Core.PathModal.InteriorClearDirty = $true

                $Core.SetPrimaryPanelsDirty()
                $Core.FooterPanel.SetAllElementsDirty()
                $Core.PathModal.SetAllElementsDirty()

                Return
            }

            $Core.EnterAlternateScreen()
            $Core.PreparePrimaryPanelsForModal($Context, $true)

            If($Core.FooterPanel.IsActive() -EQ $false) {
                $Core.FooterPanel.Activate($Context)
            }

            [String]$DefaultPath = ($Core.RadioService.LoadedPlaylistPath.Length -GT 0) ? $Core.RadioService.LoadedPlaylistPath : ''

            $Core.PathModal.Configure(
                'Load Radio Playlist',
                'Enter playlist file (.m3u, .m3u8, .pls, .wpl) (Esc to cancel):',
                $DefaultPath,
                'Load'
            )

            $Core.PathModal.OnConfirm = {
                Param(
                    [String]$EnteredPath,
                    [Context]$ConfirmContext
                )

                If($Core.RadioService.LoadPlaylist($EnteredPath) -EQ $true) {
                    $Core.SyncRadioPanelsFromState()
                    $Core.RadioPlaylistPanel.SyncFromPlaylist($Core.RadioService.Playlist, 0)
                    $Core.AppState.Trigger('CloseRadioPlaylistPromptToRadio', [Context]::new(@{ [SMState]::ContextBoomboxCore = $Core }))
                } Else {
                    $Core.PathModal.SetError($Core.RadioService.LastError)
                }
            }.GetNewClosure()

            $Core.PathModal.OnCancel = {
                Param(
                    [Context]$CancelContext
                )

                $Core.FooterPanel.SetStatus('Radio playlist selection cancelled')
                $Core.AppState.Trigger('CloseRadioPlaylistPromptToRadio', [Context]::new(@{ [SMState]::ContextBoomboxCore = $Core }))
            }.GetNewClosure()

            Write-Host "$([ATControlSequences]::DrawOptimizeOn)" -NoNewline

            If($Core.PendingScreenClear -EQ $true) {
                If([Console]::IsOutputRedirected -EQ $false) {
                    Write-Host "$([ATControlSequences]::GenerateThemeClearScreenString())" -NoNewline
                }

                $Core.PendingScreenClear = $false
            }

            $Core.DrawPrimaryPanels()
            $Core.PathModal.ClearInterior()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $Core.PathModal.Activate($Context)
            $Core.PathModal.FocusElementByKey(1, $Context)
            $Core.FooterPanel.SetStatus('Enter playlist file path for Radio Mode and press Enter')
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

            $Core.PathModal.UnfocusAllElements($Context)
            $Core.PathModal.Deactivate($Context)
            $Core.PathModal.ClearBoundingBox()

            $Core.PendingScreenClear = $true
            $Core.SetPrimaryPanelsDirty()
            $Core.FooterPanel.SetAllElementsDirty()
        }

        $this.OnUpdate = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [PBStateRadioPlaylistPrompt]$SelfState = $Context.References[[SMState]::ContextSelfState]
            [AppCore]$Core                         = $Context.References[[SMState]::ContextBoomboxCore]
            [Double]$DeltaTime                     = $Context.References[[SMState]::ContextDeltaTime]
            [List[ConsoleKeyInfo]]$KeysPressed     = $Context.References[[SMState]::ContextKeysPressed]
            [List[ConsoleKeyInfo]]$ModalKeys       = [List[ConsoleKeyInfo]]::new()

            If($null -NE $KeysPressed) {
                Foreach($KeyInfo in $KeysPressed) {
                    If($KeyInfo.Key -EQ [ConsoleKey]::Escape) {
                        If($null -NE $Core.PathModal.OnCancel) {
                            $Core.PathModal.OnCancel.Invoke($Context)
                        }

                        Return
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Tab) {
                        If(($KeyInfo.Modifiers -BAND [ConsoleModifiers]::Shift) -EQ [ConsoleModifiers]::Shift) {
                            $Core.PathModal.FocusPrevious($Context)
                        } Else {
                            $Core.PathModal.FocusNext($Context)
                        }

                        Continue
                    }

                    $ModalKeys.Add($KeyInfo)
                }
            }

            $Core.MediaPlayer.Update($DeltaTime)
            $Core.UpdateActivePodcastProgress($DeltaTime)
            $Core.PodcastService.PollAsyncOperations()

            $Context.References[[SMState]::ContextKeysPressed] = $ModalKeys
            $Core.PathModal.Update($Context)

            [List[ConsoleKeyInfo]]$EmptyKeys                  = [List[ConsoleKeyInfo]]::new()
            $Context.References[[SMState]::ContextKeysPressed] = $EmptyKeys
            $Core.FooterPanel.Update($Context)

            If($null -NE $KeysPressed) {
                $Context.References[[SMState]::ContextKeysPressed] = $KeysPressed
            }

            If($Core.AppState.CurrentState -NE 'PBStateRadioPlaylistPrompt') {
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
            $Core.PathModal.Draw()
            $Core.FooterPanel.Draw()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline
        }
    }
}