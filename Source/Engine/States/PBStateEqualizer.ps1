using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# PB STATE EQUALIZER
#
# MODAL STATE FOR TUNING THE 10-BAND ISO EQUALIZER, PREAMP, BUILT-IN PRESETS,
# AND CUSTOM USER PRESETS.
#
###############################################################################

Class PBStateEqualizer : SMState {
    PBStateEqualizer() : base('PBStateEqualizer') {
        $this.OnEnter = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [AppCore]$Core = $Context.References[[SMState]::ContextBoomboxCore]

            If($Core.IsSuspendedForResize -EQ $true) {
                $Core.IsSuspendedForResize               = $false
                $Core.PendingScreenClear                 = $true
                $Core.EqualizerModal.InteriorClearDirty  = $true
                $Core.EqualizerModal.NamingRowClearDirty = $true

                $Core.SetPrimaryPanelsDirty()
                $Core.EqualizerModal.SyncFromService($Core.EqualizerService)
                $Core.EqualizerModal.SetAllElementsDirty()

                Return
            }

            $Core.PreparePrimaryPanelsForModal($Context, $true)

            Write-Host "$([ATControlSequences]::DrawOptimizeOn)" -NoNewline

            If($Core.PendingScreenClear -EQ $true) {
                If([Console]::IsOutputRedirected -EQ $false) {
                    Write-Host "$([ATControlSequences]::GenerateThemeClearScreenString())" -NoNewline
                }

                $Core.PendingScreenClear = $false
            }

            $Core.DrawPrimaryPanels()
            $Core.EqualizerModal.ClearInterior()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $Core.EqualizerModal.InlineStatusOverride = ''
            $Core.EqualizerModal.IsNamingPreset       = $false
            $Core.EqualizerModal.SyncFromService($Core.EqualizerService)
            $Core.EqualizerModal.Activate($Context)
            $Core.EqualizerModal.SetAllElementsDirty()
            $Core.EqualizerModal.FocusElementByKey(11, $Context)
            $Core.FooterPanel.SetStatus('Equalizer')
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

            If($Core.EqualizerModal.IsNamingPreset -EQ $true) {
                $Core.EqualizerModal.IsNamingPreset = $false

                If($Core.EqualizerModal.PresetNameInput.IsFocused() -EQ $true) {
                    $Core.EqualizerModal.PresetNameInput.Unfocus($Context)
                }

                If($Core.EqualizerModal.ConfirmSaveButton.IsFocused() -EQ $true) {
                    $Core.EqualizerModal.ConfirmSaveButton.Unfocus($Context)
                }

                If($Core.EqualizerModal.CancelSaveButton.IsFocused() -EQ $true) {
                    $Core.EqualizerModal.CancelSaveButton.Unfocus($Context)
                }

                If($Core.EqualizerModal.SavePromptLabel.IsActive() -EQ $true) {
                    $Core.EqualizerModal.SavePromptLabel.Deactivate($Context)
                }

                If($Core.EqualizerModal.PresetNameInput.IsActive() -EQ $true) {
                    $Core.EqualizerModal.PresetNameInput.Deactivate($Context)
                }

                If($Core.EqualizerModal.ConfirmSaveButton.IsActive() -EQ $true) {
                    $Core.EqualizerModal.ConfirmSaveButton.Deactivate($Context)
                }

                If($Core.EqualizerModal.CancelSaveButton.IsActive() -EQ $true) {
                    $Core.EqualizerModal.CancelSaveButton.Deactivate($Context)
                }
            }

            $Core.EqualizerModal.UnfocusAllElements($Context)
            $Core.EqualizerModal.Deactivate($Context)
            $Core.EqualizerModal.ClearBoundingBox()

            $Core.SetPrimaryPanelsDirty()
            $Core.SyncAllPanelsFromState()
        }

        $this.OnUpdate = {
            Param(
                [Context]$Context
            )

            Confirm-Context $Context

            [PBStateEqualizer]$SelfState       = $Context.References[[SMState]::ContextSelfState]
            [AppCore]$Core                     = $Context.References[[SMState]::ContextBoomboxCore]
            [Double]$DeltaTime                 = $Context.References[[SMState]::ContextDeltaTime]
            [List[ConsoleKeyInfo]]$KeysPressed = $Context.References[[SMState]::ContextKeysPressed]

            If($null -NE $KeysPressed) {
                Foreach($KeyInfo in $KeysPressed) {
                    [Boolean]$StayOpen = $Core.EqualizerModal.HandleModalKey($KeyInfo, $Context, $Core.EqualizerService)

                    If(($StayOpen -EQ $false) -OR ($Core.AppState.CurrentState -NE 'PBStateEqualizer')) {
                        Return
                    }
                }
            }

            $Core.MediaPlayer.Update($DeltaTime)
            $Core.UpdateActivePodcastProgress($DeltaTime)
            $Core.PodcastService.PollAsyncOperations()
            $Core.EqualizerModal.SyncFromService($Core.EqualizerService)

            [List[ConsoleKeyInfo]]$EmptyKeys                  = [List[ConsoleKeyInfo]]::new()
            $Context.References[[SMState]::ContextKeysPressed] = $EmptyKeys

            $Core.EqualizerModal.Update($Context)
            $Core.FooterPanel.Update($Context)

            If($null -NE $KeysPressed) {
                $Context.References[[SMState]::ContextKeysPressed] = $KeysPressed
            }

            If($Core.AppState.CurrentState -NE 'PBStateEqualizer') {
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
            $Core.EqualizerModal.Draw()
            $Core.FooterPanel.Draw()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline
        }
    }
}
