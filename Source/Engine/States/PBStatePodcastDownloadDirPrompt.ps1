using namespace System
using namespace System.Collections.Generic
using namespace System.IO

Set-StrictMode -Version Latest





###############################################################################
#
# PB STATE PODCAST DOWNLOAD DIR PROMPT
#
# MODAL STATE CONFIGURING THE GLOBAL PODCAST DOWNLOAD DIRECTORY (STORED IN
# CONFIG.JSON; BLANK INPUT RESETS TO %USERPROFILE%\MUSIC\PSBOOMBOX\PODCASTS).
#
###############################################################################

Class PBStatePodcastDownloadDirPrompt : SMState {
    PBStatePodcastDownloadDirPrompt() : base('PBStatePodcastDownloadDirPrompt') {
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

                $Core.PlaybackPanel.SetAllElementsDirty()
                $Core.PodcastListPanel.SetAllElementsDirty()
                $Core.PodcastEpisodePanel.SetAllElementsDirty()
                $Core.FooterPanel.SetAllElementsDirty()
                $Core.PathModal.SetAllElementsDirty()

                Return
            }

            $Core.PlaybackPanel.UnfocusAllElements($Context)
            $Core.PodcastListPanel.UnfocusAllElements($Context)
            $Core.PodcastEpisodePanel.UnfocusAllElements($Context)

            $Core.PlaybackPanel.Deactivate($Context)
            $Core.PodcastListPanel.Deactivate($Context)
            $Core.PodcastEpisodePanel.Deactivate($Context)

            $Core.PathModal.Configure(
                'Podcast Download Folder',
                'Download directory (clear for default):',
                $Core.ConfigService.GetResolvedPodcastDownloadDirectory(),
                'Save'
            )

            $Core.PathModal.OnConfirm = {
                Param(
                    [String]$EnteredPath,
                    [Context]$ConfirmContext
                )

                [String]$Trimmed = ($null -NE $EnteredPath) ? $EnteredPath.Trim() : ''

                If($Trimmed.Length -EQ 0) {
                    $Core.ConfigService.SetPodcastDownloadDirectory('')
                    $null = $Core.ConfigService.Save()
                    $Core.RefreshAllEpisodeDownloadPaths()
                    [String]$DefDir = $Core.ConfigService.GetResolvedPodcastDownloadDirectory()
                    $Core.FooterPanel.SetStatus("Podcast download folder reset to default: $($DefDir)")
                    $Core.AppState.Trigger('ClosePodcastDownloadDirPrompt', [Context]::new(@{ [SMState]::ContextBoomboxCore = $Core }))

                    Return
                }

                Try {
                    [String]$FullTarget = [Path]::GetFullPath($Trimmed)

                    If([Directory]::Exists($FullTarget) -EQ $false) {
                        $null = [Directory]::CreateDirectory($FullTarget)
                    }

                    $Core.ConfigService.SetPodcastDownloadDirectory($FullTarget)
                    $null = $Core.ConfigService.Save()
                    $Core.RefreshAllEpisodeDownloadPaths()
                    $Core.FooterPanel.SetStatus("Podcast download folder: $($FullTarget)")
                    $Core.AppState.Trigger('ClosePodcastDownloadDirPrompt', [Context]::new(@{ [SMState]::ContextBoomboxCore = $Core }))
                } Catch {
                    $Core.PathModal.SetError("Invalid download path: $($_.Exception.Message)")
                }
            }.GetNewClosure()

            $Core.PathModal.OnCancel = {
                Param(
                    [Context]$CancelContext
                )

                $Core.FooterPanel.SetStatus('Podcast download folder unchanged')
                $Core.AppState.Trigger('ClosePodcastDownloadDirPrompt', [Context]::new(@{ [SMState]::ContextBoomboxCore = $Core }))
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
            $Core.PathModal.ClearInterior()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $Core.PathModal.Activate($Context)
            $Core.PathModal.FocusElementByKey(1, $Context)
            $Core.FooterPanel.SetStatus('Enter global podcast download directory and press Enter')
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

            [PBStatePodcastDownloadDirPrompt]$SelfState = $Context.References[[SMState]::ContextSelfState]
            [AppCore]$Core                             = $Context.References[[SMState]::ContextBoomboxCore]
            [Double]$DeltaTime                         = $Context.References[[SMState]::ContextDeltaTime]
            [List[ConsoleKeyInfo]]$KeysPressed         = $Context.References[[SMState]::ContextKeysPressed]
            [List[ConsoleKeyInfo]]$ModalKeys           = [List[ConsoleKeyInfo]]::new()

            If($null -NE $KeysPressed) {
                Foreach($KeyInfo in $KeysPressed) {
                    If($KeyInfo.Key -EQ [ConsoleKey]::Escape) {
                        $Core.FooterPanel.SetStatus('Podcast download folder unchanged')
                        $Core.AppState.Trigger('ClosePodcastDownloadDirPrompt', $Context)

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
            $Core.PlaybackPanel.SyncFromPlayer($Core.MediaPlayer, $Core.Playlist)

            [Boolean]$IsModalUpdated                           = $false
            $Context.References[[SMState]::ContextKeysPressed] = $ModalKeys

            $Core.PathModal.Update($Context)
            $Core.FooterPanel.Update($Context)

            $Context.References[[SMState]::ContextKeysPressed] = $KeysPressed

            If($Core.AppState.CurrentState -NE 'PBStatePodcastDownloadDirPrompt') {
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
            $Core.PathModal.Draw()
            $Core.FooterPanel.Draw()
            Write-Host "$([ATControlSequences]::DrawOptimizeOff)" -NoNewline

            $null = $SelfState
            $null = $IsModalUpdated
        }
    }
}
