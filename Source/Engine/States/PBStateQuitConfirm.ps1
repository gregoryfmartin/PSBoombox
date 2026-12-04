using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# PB STATE QUIT CONFIRM
#
# MODAL CONFIRMATION STATE INTERCEPTING QUIT REQUESTS WHEN PROMPTTOQUIT IS
# ENABLED, RETURNING TO THE ORIGINATING SCREEN ON CANCEL.
#
###############################################################################

Class PBStateQuitConfirm : SMState {
    PBStateQuitConfirm() : base('PBStateQuitConfirm') {
        $this.OnEnter = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [AppCore]$Core = $Context.References[[SMState]::ContextBoomboxCore]

            If($Core.IsSuspendedForResize -EQ $true) {
                $Core.IsSuspendedForResize = $false
                $Core.PendingScreenClear   = $true

                $Core.SetPrimaryPanelsDirty()
                $Core.QuitConfirmModal.MarkAllDirtyForThemeChange()

                Return
            }

            $Core.EnterAlternateScreen()
            $Core.PreparePrimaryPanelsForModal($Context, $false)

            If($Core.FooterPanel.IsActive() -EQ $false) {
                $Core.FooterPanel.Activate($Context)
            }

            $Core.PendingScreenClear = $true

            $Core.QuitConfirmModal.OpenPrompt($Context, $Core.RadioService.IsOnAir(), $Core.RadioService.GetActiveListenerCount())
            $Core.FooterPanel.SetStatus('Quit? [Y] Quit, [N/Esc] Cancel, Left/Right/Tab to choose')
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

            $Core.QuitConfirmModal.UnfocusAllElements($Context)
            $Core.QuitConfirmModal.Deactivate($Context)
            $Core.QuitConfirmModal.ClearBoundingBox()

            $Core.PendingScreenClear = $true

            $Core.SetPrimaryPanelsDirty()
            $Core.SyncAllPanelsFromState()
        }

        $this.OnUpdate = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [PBStateQuitConfirm]$SelfState     = $Context.References[[SMState]::ContextSelfState]
            [AppCore]$Core                     = $Context.References[[SMState]::ContextBoomboxCore]
            [Double]$DeltaTime                 = $Context.References[[SMState]::ContextDeltaTime]
            [List[ConsoleKeyInfo]]$KeysPressed = $Context.References[[SMState]::ContextKeysPressed]

            If($null -NE $KeysPressed) {
                Foreach($KeyInfo in $KeysPressed) {
                    [Boolean]$StayOpen = $Core.QuitConfirmModal.HandleModalKey($KeyInfo, $Context)

                    If(($StayOpen -EQ $false) -OR ($Core.AppState.CurrentState -NE 'PBStateQuitConfirm')) {
                        Return
                    }
                }
            }

            $Core.MediaPlayer.Update($DeltaTime)
            $Core.UpdateActivePodcastProgress($DeltaTime)
            $Core.PodcastService.PollAsyncOperations()
            $Core.PlaybackPanel.SyncFromPlayer($Core.MediaPlayer, $Core.Playlist)

            [List[ConsoleKeyInfo]]$EmptyKeys                  = [List[ConsoleKeyInfo]]::new()
            $Context.References[[SMState]::ContextKeysPressed] = $EmptyKeys

            $Core.QuitConfirmModal.Update($Context)
            $Core.FooterPanel.Update($Context)

            If($null -NE $KeysPressed) {
                $Context.References[[SMState]::ContextKeysPressed] = $KeysPressed
            }

            If($Core.AppState.CurrentState -NE 'PBStateQuitConfirm') {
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
            $Core.QuitConfirmModal.Draw()
            $Core.FooterPanel.Draw()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $null = $SelfState
        }
    }
}
