using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# PB STATE OPTIONS
#
# MODAL STATE DISPLAYING THE TABBED OPTIONS DIALOG (GENERAL / PODCASTS) OVER
# THE ACTIVE PRIMARY PLAYER SCREEN WHILE PLAYBACK CONTINUES SMOOTHLY.
#
###############################################################################

Class PBStateOptions : SMState {
    PBStateOptions() : base('PBStateOptions') {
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
                $Core.OptionsModal.MarkAllDirtyForThemeChange()

                Return
            }

            $Core.PreparePrimaryPanelsForModal($Context, $false)

            $Core.PendingScreenClear = $true

            $Core.OptionsModal.OpenFromConfig($Core.ConfigService, $Core.NotificationService, $Context)
            $Core.FooterPanel.SetStatus('Options: Tab to navigate, Space/Enter to toggle, Esc to cancel')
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

            $Core.OptionsModal.Deactivate($Context)
            $Core.OptionsModal.ClearBoundingBox()

            $Core.PendingScreenClear = $true

            $Core.SetPrimaryPanelsDirty()
            $Core.SyncAllPanelsFromState()
        }

        $this.OnUpdate = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [PBStateOptions]$SelfState         = $Context.References[[SMState]::ContextSelfState]
            [AppCore]$Core                     = $Context.References[[SMState]::ContextBoomboxCore]
            [Double]$DeltaTime                 = $Context.References[[SMState]::ContextDeltaTime]
            [List[ConsoleKeyInfo]]$KeysPressed = $Context.References[[SMState]::ContextKeysPressed]

            If($null -NE $KeysPressed) {
                Foreach($KeyInfo in $KeysPressed) {
                    [Boolean]$StayOpen = $Core.OptionsModal.HandleModalKey($KeyInfo, $Context)

                    If(($StayOpen -EQ $false) -OR ($Core.AppState.CurrentState -NE 'PBStateOptions')) {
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

            $Core.OptionsModal.Update($Context)
            $Core.FooterPanel.Update($Context)

            If($null -NE $KeysPressed) {
                $Context.References[[SMState]::ContextKeysPressed] = $KeysPressed
            }

            If($Core.AppState.CurrentState -NE 'PBStateOptions') {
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
            $Core.OptionsModal.Draw()
            $Core.FooterPanel.Draw()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $null = $SelfState
        }
    }
}
