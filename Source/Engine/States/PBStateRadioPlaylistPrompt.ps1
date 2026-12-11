using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# PB STATE RADIO PLAYLIST PROMPT
#
# MODAL FILE PICKER PROMPT STARTING IN CWD FOR LOADING A FILTERED RADIO MODE
# PLAYLIST (.M3U/.M3U8/.PLS/.WPL). CANCELLING RETURNS TO PBSTATERADIOPLAYER
# CLEANLY.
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
                $Core.IsSuspendedForResize                      = $false
                $Core.PendingScreenClear                        = $true
                $Core.RadioPlaylistPickerModal.InteriorClearDirty = $true

                $Core.SetPrimaryPanelsDirty()
                $Core.FooterPanel.SetAllElementsDirty()
                $Core.RadioPlaylistPickerModal.SetAllElementsDirty()

                Return
            }

            $Core.EnterAlternateScreen()
            $Core.PreparePrimaryPanelsForModal($Context, $true)

            If($Core.FooterPanel.IsActive() -EQ $false) {
                $Core.FooterPanel.Activate($Context)
            }

            $Core.RadioDirectoryService.SetPlaylistsOnly($true)
            $Core.RadioDirectoryService.SetShowDotfiles($Core.ConfigService.GeneralShowDotfiles)

            [String]$StartDir    = Get-FileSystemLocation
            [Boolean]$DirLoaded  = $Core.RadioDirectoryService.LoadDirectory($StartDir)
            $Core.RadioPlaylistPickerModal.SyncFromService($Core.RadioDirectoryService)

            If($DirLoaded -EQ $false) {
                $Core.RadioPlaylistPickerModal.SetError($Core.RadioDirectoryService.LastError)
            }

            $Core.RadioPlaylistPickerModal.OnEntryActivated = {
                Param(
                    [MMDirectoryEntry]$Entry,
                    [Context]$ActivateContext
                )

                If($null -EQ $Entry) {
                    Return
                }

                If(($Entry.EntryType -EQ [DirectoryEntryType]::ParentDirectory) -OR ($Entry.EntryType -EQ [DirectoryEntryType]::Directory)) {
                    If($Core.RadioDirectoryService.LoadDirectory($Entry.FullPath) -EQ $true) {
                        $Core.RadioPlaylistPickerModal.SyncFromService($Core.RadioDirectoryService)
                        $Core.FooterPanel.SetStatus("Browsing: $($Core.RadioDirectoryService.CurrentPath)")
                    } Else {
                        $Core.RadioPlaylistPickerModal.SetError($Core.RadioDirectoryService.LastError)
                    }

                    Return
                }

                If($Entry.EntryType -EQ [DirectoryEntryType]::PlaylistFile) {
                    If($Core.RadioService.LoadPlaylist($Entry.FullPath) -EQ $true) {
                        $Core.SyncRadioPanelsFromState()
                        $Core.RadioPlaylistPanel.SyncFromPlaylist($Core.RadioService.Playlist, 0)
                        $Core.AppState.Trigger('CloseRadioPlaylistPromptToRadio', [Context]::new(@{ [SMState]::ContextBoomboxCore = $Core }))
                    } Else {
                        $Core.RadioPlaylistPickerModal.SetError($Core.RadioService.LastError)
                    }
                }
            }.GetNewClosure()

            $Core.RadioPlaylistPickerModal.OnCancel = {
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
            $Core.RadioPlaylistPickerModal.ClearInterior()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $Core.RadioPlaylistPickerModal.Activate($Context)
            $Core.RadioPlaylistPickerModal.FocusElementByKey(1, $Context)
            $Core.FooterPanel.SetStatus('Select a Radio playlist (.m3u, .m3u8, .pls, .wpl) - Enter: Open/Load, Backspace: Up, Esc: Cancel')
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

            $Core.RadioPlaylistPickerModal.UnfocusAllElements($Context)
            $Core.RadioPlaylistPickerModal.Deactivate($Context)
            $Core.RadioPlaylistPickerModal.ClearBoundingBox()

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
                        If($null -NE $Core.RadioPlaylistPickerModal.OnCancel) {
                            $Core.RadioPlaylistPickerModal.OnCancel.Invoke($Context)
                        }

                        Return
                    }

                    If($KeyInfo.Key -EQ [ConsoleKey]::Backspace) {
                        If($Core.RadioDirectoryService.NavigateUp() -EQ $true) {
                            $Core.RadioPlaylistPickerModal.SyncFromService($Core.RadioDirectoryService)
                            $Core.FooterPanel.SetStatus("Browsing: $($Core.RadioDirectoryService.CurrentPath)")
                        } Elseif($Core.RadioDirectoryService.LastError.Length -GT 0) {
                            $Core.RadioPlaylistPickerModal.SetError($Core.RadioDirectoryService.LastError)
                        }

                        Continue
                    }

                    $ModalKeys.Add($KeyInfo)
                }
            }

            $Core.MediaPlayer.Update($DeltaTime)
            $Core.UpdateActivePodcastProgress($DeltaTime)
            $Core.PodcastService.PollAsyncOperations()
            $Core.RadioService.Poll($DeltaTime)

            $Context.References[[SMState]::ContextKeysPressed] = $ModalKeys
            $Core.RadioPlaylistPickerModal.Update($Context)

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
            $Core.RadioPlaylistPickerModal.Draw()
            $Core.FooterPanel.Draw()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline
        }
    }
}