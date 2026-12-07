using namespace System
using namespace System.Diagnostics
using namespace System.IO
using namespace System.Management.Automation
using namespace System.Management.Automation.Runspaces
using namespace System.Threading

Set-StrictMode -Version Latest





###############################################################################
#
# MM NOTIFICATION SERVICE
#
# OPTIONAL, OPT-IN CROSS-PLATFORM DESKTOP NOTIFICATION SERVICE (BURNTTOAST ON
# WINDOWS, OSASCRIPT ON MACOS, NOTIFY-SEND ON LINUX) USING AN UP-FRONT
# DEDICATED BACKGROUND RUNSPACE WITH LATEST-WINS DEBOUNCE COALESCING.
#
###############################################################################

Class MMNotificationService {
    Static [String]$DefaultIconPath                 = ''
    Static [String]$UniqueIdentifier                = 'PSBoombox_NowPlaying'
    Static [Int]$DefaultDebounceMs                  = 200
    Static [Boolean]$SuppressModuleDiscoveryForTest = $false

    [Boolean]$IsModuleLoaded
    [String]$LoadedModulePath
    [String]$ProviderType
    [Boolean]$IsEnabled
    [Boolean]$IsHeadless
    [Boolean]$IsInitialized
    [Boolean]$IsDisposed
    [Boolean]$NeedsMissingModuleNotice
    [String]$IconPath
    [Int]$DebounceMs
    [String]$LastNotifiedTrackPath
    [PBConfigService]$ConfigService
    [Object]$SyncLock
    [Hashtable]$SharedState
    [AutoResetEvent]$WakeEvent
    [Runspace]$WorkerRunspace
    [PowerShell]$WorkerPowerShell
    [IAsyncResult]$WorkerAsyncResult
    [ScriptBlock]$DispatchOverride

    MMNotificationService() {
        $this.InitDefaults($null)
    }

    MMNotificationService(
        [PBConfigService]$ConfigService
    ) {
        $this.InitDefaults($ConfigService)
    }

    [Void]InitDefaults(
        [PBConfigService]$ConfigService
    ) {
        $this.IsModuleLoaded           = $false
        $this.LoadedModulePath         = ''
        $this.ProviderType             = 'None'
        $this.IsEnabled                = $false
        $this.IsHeadless               = $false
        $this.IsInitialized            = $false
        $this.IsDisposed               = $false
        $this.NeedsMissingModuleNotice = $false
        $this.IconPath                 = [MMNotificationService]::DefaultIconPath
        $this.DebounceMs               = [MMNotificationService]::DefaultDebounceMs
        $this.LastNotifiedTrackPath    = ''
        $this.ConfigService            = $ConfigService
        $this.SyncLock                 = [Object]::new()
        $this.SharedState              = $null
        $this.WakeEvent                = $null
        $this.WorkerRunspace           = $null
        $this.WorkerPowerShell         = $null
        $this.WorkerAsyncResult        = $null
        $this.DispatchOverride         = $null
    }

    [Void]Initialize(
        [Boolean]$IsHeadlessMode
    ) {
        [String]$ResolvedPath = ''

        If([MMNotificationService]::SuppressModuleDiscoveryForTest -EQ $false) {
            If($Global:IsWindows -EQ $true) {
                [PSModuleInfo]$LoadedModule = Get-Module -Name 'BurntToast' | Select-Object -First 1

                If($null -EQ $LoadedModule) {
                    $LoadedModule = Get-Module -ListAvailable -Name 'BurntToast' | Sort-Object -Property Version -Descending | Select-Object -First 1
                }

                If($null -NE $LoadedModule) {
                    If(($null -NE $LoadedModule.Path) -AND ($LoadedModule.Path.Length -GT 0) -AND ([File]::Exists($LoadedModule.Path) -EQ $true)) {
                        $ResolvedPath = $LoadedModule.Path
                    } Elseif(($null -NE $LoadedModule.ModuleBase) -AND ($LoadedModule.ModuleBase.Length -GT 0)) {
                        [String]$ManifestCandidate = [Path]::Combine($LoadedModule.ModuleBase, 'BurntToast.psd1')

                        If([File]::Exists($ManifestCandidate) -EQ $true) {
                            $ResolvedPath = $ManifestCandidate
                        } Else {
                            $ResolvedPath = $LoadedModule.ModuleBase
                        }
                    }

                    If($ResolvedPath.Length -GT 0) {
                        $this.ProviderType = 'BurntToast'
                    }
                }
            } Elseif($Global:IsMacOS -EQ $true) {
                $this.ProviderType = 'MacOS'
                $ResolvedPath      = '/usr/bin/osascript'
            } Elseif($Global:IsLinux -EQ $true) {
                [CommandInfo]$NotifyCmd = Get-Command -Name 'notify-send' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1

                If(($null -NE $NotifyCmd) -AND ($null -NE $NotifyCmd.Source) -AND ($NotifyCmd.Source.Length -GT 0)) {
                    $this.ProviderType = 'Linux'
                    $ResolvedPath      = $NotifyCmd.Source
                }
            }
        }

        $this.InitializeWithModulePath($ResolvedPath, $IsHeadlessMode)
    }

    [Void]InitializeWithModulePath(
        [String]$ModulePath,
        [Boolean]$IsHeadlessMode
    ) {
        If($this.IsInitialized -EQ $true) {
            Return
        }

        $this.IsHeadless    = $IsHeadlessMode
        $this.IsInitialized = $true

        If($this.IconPath.Length -EQ 0) {
            $this.IconPath = [MMNotificationService]::DefaultIconPath
        }

        [Boolean]$PersistedEnabled = ($null -NE $this.ConfigService) ? $this.ConfigService.BurntToastEnabled : $false

        If(($null -EQ $ModulePath) -OR ($ModulePath.Trim().Length -EQ 0)) {
            $this.IsModuleLoaded           = $false
            $this.LoadedModulePath         = ''
            $this.ProviderType             = 'None'
            $this.IsEnabled                = $false
            $this.NeedsMissingModuleNotice = $PersistedEnabled

            Return
        }

        If(($null -EQ $this.ProviderType) -OR ($this.ProviderType -EQ 'None') -OR ($this.ProviderType.Length -EQ 0)) {
            $this.ProviderType = 'BurntToast'
        }

        $this.IsModuleLoaded           = $true
        $this.LoadedModulePath         = $ModulePath.Trim()
        $this.NeedsMissingModuleNotice = $false
        $this.IsEnabled                = $PersistedEnabled

        If(($IsHeadlessMode -EQ $true) -OR ($null -NE $this.DispatchOverride)) {
            Return
        }

        $this.StartWorkerRunspace()
    }

    [Void]StartWorkerRunspace() {
        $this.WakeEvent   = [AutoResetEvent]::new($false)
        $this.SharedState = [Hashtable]::Synchronized(@{
            PendingAction           = 'None'
            PendingTrackName        = ''
            PendingLine2            = 'Now Playing'
            PendingLine3            = ''
            PendingSequence         = [Int64]0
            HasPendingOrActiveToast = $false
            HasActiveToast          = $false
            DebounceMs              = $this.DebounceMs
            IconPath                = $this.IconPath
            UniqueId                = [MMNotificationService]::UniqueIdentifier
            ModulePath              = $this.LoadedModulePath
            ProviderType            = $this.ProviderType
            WorkerReady             = $false
            WorkerFailed            = $false
        })

        $this.WorkerRunspace = [RunspaceFactory]::CreateRunspace()
        $this.WorkerRunspace.Open()
        $this.WorkerRunspace.SessionStateProxy.SetVariable('SharedState', $this.SharedState)
        $this.WorkerRunspace.SessionStateProxy.SetVariable('SyncLock', $this.SyncLock)
        $this.WorkerRunspace.SessionStateProxy.SetVariable('WakeEvent', $this.WakeEvent)

        $this.WorkerPowerShell          = [PowerShell]::Create()
        $this.WorkerPowerShell.Runspace = $this.WorkerRunspace

        $null = $this.WorkerPowerShell.AddScript({
            Set-StrictMode -Version Latest

            $WarningPreference     = 'SilentlyContinue'
            $VerbosePreference     = 'SilentlyContinue'
            $DebugPreference       = 'SilentlyContinue'
            $InformationPreference = 'SilentlyContinue'
            $ProgressPreference    = 'SilentlyContinue'
            $ErrorActionPreference = 'SilentlyContinue'

            [String]$ModPath  = [String]$SharedState['ModulePath']
            [String]$UniqueId = [String]$SharedState['UniqueId']
            [String]$Provider = [String]$SharedState['ProviderType']

            If($Provider -EQ 'BurntToast') {
                Try {
                    Import-Module -Name $ModPath -DisableNameChecking -ErrorAction Stop 3>$null 4>$null 5>$null 6>$null
                    $SharedState['WorkerReady'] = $true
                } Catch {
                    $SharedState['WorkerFailed'] = $true

                    Return
                }
            } Elseif(($Provider -EQ 'MacOS') -OR ($Provider -EQ 'Linux')) {
                $SharedState['WorkerReady'] = $true
            } Else {
                $SharedState['WorkerFailed'] = $true

                Return
            }

            [ScriptBlock]$RemoveActiveToast = {
                Param(
                    [String]$TargetId
                )

                Try {
                    [System.Management.Automation.CommandInfo]$RemoveCmd = Get-Command -Name 'Remove-BTNotification' -ErrorAction SilentlyContinue

                    If($null -NE $RemoveCmd) {
                        If($RemoveCmd.Parameters.ContainsKey('UniqueIdentifier') -EQ $true) {
                            Remove-BTNotification -UniqueIdentifier $TargetId -ErrorAction SilentlyContinue 3>$null 4>$null 5>$null 6>$null
                        } Elseif(($RemoveCmd.Parameters.ContainsKey('Tag') -EQ $true) -AND ($RemoveCmd.Parameters.ContainsKey('Group') -EQ $true)) {
                            Remove-BTNotification -Tag $TargetId -Group $TargetId -ErrorAction SilentlyContinue 3>$null 4>$null 5>$null 6>$null
                        } Else {
                            Remove-BTNotification -ErrorAction SilentlyContinue 3>$null 4>$null 5>$null 6>$null
                        }
                    } Else {
                        [Type]$CompatType = 'Microsoft.Toolkit.Uwp.Notifications.ToastNotificationManagerCompat' -AS [Type]

                        If($null -NE $CompatType) {
                            $CompatType::History.Remove($TargetId, $TargetId)
                        }
                    }
                } Catch {
                    # IGNORE TOAST REMOVAL ERRORS
                }
            }

            While($true) {
                [String]$Action    = 'None'
                [Int64]$Seq        = 0
                [String]$TrackName = ''
                [String]$Line2     = 'Now Playing'
                [String]$Line3     = ''

                [System.Threading.Monitor]::Enter($SyncLock)

                Try {
                    $Action    = [String]$SharedState['PendingAction']
                    $Seq       = [Int64]$SharedState['PendingSequence']
                    $TrackName = [String]$SharedState['PendingTrackName']
                    $Line2     = [String]$SharedState['PendingLine2']
                    $Line3     = [String]$SharedState['PendingLine3']
                } Finally {
                    [System.Threading.Monitor]::Exit($SyncLock)
                }

                If($Action -EQ 'None') {
                    $null = $WakeEvent.WaitOne()

                    Continue
                }

                If($Action -EQ 'Shutdown') {
                    If([Boolean]$SharedState['HasActiveToast'] -EQ $true) {
                        If($Provider -EQ 'BurntToast') {
                            & $RemoveActiveToast $UniqueId
                        }

                        $SharedState['HasActiveToast'] = $false
                    }

                    Break
                }

                If($Action -EQ 'Dismiss') {
                    [System.Threading.Monitor]::Enter($SyncLock)

                    Try {
                        If([Int64]$SharedState['PendingSequence'] -EQ $Seq) {
                            $SharedState['PendingAction']           = 'None'
                            $SharedState['HasPendingOrActiveToast'] = $false
                        }
                    } Finally {
                        [System.Threading.Monitor]::Exit($SyncLock)
                    }

                    If([Boolean]$SharedState['HasActiveToast'] -EQ $true) {
                        If($Provider -EQ 'BurntToast') {
                            & $RemoveActiveToast $UniqueId
                        }

                        $SharedState['HasActiveToast'] = $false
                    }

                    Continue
                }

                If($Action -EQ 'Notify') {
                    [Int]$WaitMs = [Int]$SharedState['DebounceMs']

                    While($WaitMs -GT 0) {
                        $null = $WakeEvent.WaitOne($WaitMs)

                        [String]$CurAction = 'None'
                        [Int64]$CurSeq     = 0
                        [String]$CurTrack  = ''
                        [String]$CurLine2  = 'Now Playing'
                        [String]$CurLine3  = ''

                        [System.Threading.Monitor]::Enter($SyncLock)

                        Try {
                            $CurAction = [String]$SharedState['PendingAction']
                            $CurSeq    = [Int64]$SharedState['PendingSequence']
                            $CurTrack  = [String]$SharedState['PendingTrackName']
                            $CurLine2  = [String]$SharedState['PendingLine2']
                            $CurLine3  = [String]$SharedState['PendingLine3']
                        } Finally {
                            [System.Threading.Monitor]::Exit($SyncLock)
                        }

                        If($CurAction -NE 'Notify') {
                            $Action = $CurAction

                            Break
                        }

                        If($CurSeq -EQ $Seq) {
                            Break
                        }

                        $Seq       = $CurSeq
                        $TrackName = $CurTrack
                        $Line2     = $CurLine2
                        $Line3     = $CurLine3
                    }

                    If($Action -NE 'Notify') {
                        Continue
                    }

                    [Boolean]$ShouldDispatch = $false

                    [System.Threading.Monitor]::Enter($SyncLock)

                    Try {
                        If(([String]$SharedState['PendingAction'] -EQ 'Notify') -AND ([Int64]$SharedState['PendingSequence'] -EQ $Seq)) {
                            $SharedState['PendingAction'] = 'None'
                            $ShouldDispatch               = $true
                        }
                    } Finally {
                        [System.Threading.Monitor]::Exit($SyncLock)
                    }

                    If($ShouldDispatch -EQ $false) {
                        Continue
                    }

                    [String]$ResolvedLine2  = ($Line2.Length -GT 0) ? $Line2 : 'Now Playing'
                    [String]$ResolvedLine3  = ($Line3.Length -GT 0) ? $Line3 : $TrackName
                    [String]$IconFile       = [String]$SharedState['IconPath']

                    If($Provider -EQ 'BurntToast') {
                        [Hashtable]$ToastParams = @{
                            Text             = @('PSBoombox', $ResolvedLine2, $ResolvedLine3)
                            Silent           = $true
                            UniqueIdentifier = $UniqueId
                        }

                        If(($IconFile.Length -GT 0) -AND ([System.IO.File]::Exists($IconFile) -EQ $true)) {
                            $ToastParams['AppLogo'] = $IconFile
                        }

                        Try {
                            New-BurntToastNotification @ToastParams -ErrorAction Stop 3>$null 4>$null 5>$null 6>$null
                            $SharedState['HasActiveToast'] = $true
                        } Catch {
                            # IGNORE TOAST DISPATCH ERRORS
                        }
                    } Elseif($Provider -EQ 'MacOS') {
                        Try {
                            [System.Diagnostics.ProcessStartInfo]$Psi = [System.Diagnostics.ProcessStartInfo]::new()
                            $Psi.FileName               = ($ModPath.Length -GT 0) ? $ModPath : '/usr/bin/osascript'
                            $Psi.UseShellExecute        = $false
                            $Psi.CreateNoWindow         = $true
                            $Psi.RedirectStandardOutput = $true
                            $Psi.RedirectStandardError  = $true
                            $null = $Psi.ArgumentList.Add('-e')
                            $null = $Psi.ArgumentList.Add('on run argv')
                            $null = $Psi.ArgumentList.Add('-e')
                            $null = $Psi.ArgumentList.Add('display notification (item 2 of argv) with title "PSBoombox" subtitle (item 1 of argv)')
                            $null = $Psi.ArgumentList.Add('-e')
                            $null = $Psi.ArgumentList.Add('end run')
                            $null = $Psi.ArgumentList.Add('--')
                            $null = $Psi.ArgumentList.Add($ResolvedLine2)
                            $null = $Psi.ArgumentList.Add($ResolvedLine3)

                            [System.Diagnostics.Process]$Proc = [System.Diagnostics.Process]::Start($Psi)

                            If($null -NE $Proc) {
                                $null = $Proc.WaitForExit(3000)
                                $Proc.Dispose()
                                $SharedState['HasActiveToast'] = $true
                            }
                        } Catch {
                            # IGNORE MACOS NOTIFICATION DISPATCH ERRORS
                        }
                    } Elseif($Provider -EQ 'Linux') {
                        Try {
                            [System.Diagnostics.ProcessStartInfo]$Psi = [System.Diagnostics.ProcessStartInfo]::new()
                            $Psi.FileName               = ($ModPath.Length -GT 0) ? $ModPath : 'notify-send'
                            $Psi.UseShellExecute        = $false
                            $Psi.CreateNoWindow         = $true
                            $Psi.RedirectStandardOutput = $true
                            $Psi.RedirectStandardError  = $true
                            $null = $Psi.ArgumentList.Add('--app-name=PSBoombox')

                            If(($IconFile.Length -GT 0) -AND ([System.IO.File]::Exists($IconFile) -EQ $true)) {
                                $null = $Psi.ArgumentList.Add('-i')
                                $null = $Psi.ArgumentList.Add($IconFile)
                            }

                            $null = $Psi.ArgumentList.Add('-h')
                            $null = $Psi.ArgumentList.Add('string:x-canonical-private-synchronous:psboombox')
                            $null = $Psi.ArgumentList.Add($ResolvedLine2)
                            $null = $Psi.ArgumentList.Add($ResolvedLine3)

                            [System.Diagnostics.Process]$Proc = [System.Diagnostics.Process]::Start($Psi)

                            If($null -NE $Proc) {
                                $null = $Proc.WaitForExit(3000)
                                $Proc.Dispose()
                                $SharedState['HasActiveToast'] = $true
                            }
                        } Catch {
                            # IGNORE LINUX NOTIFICATION DISPATCH ERRORS
                        }
                    }
                }
            }
        })

        $this.WorkerAsyncResult = $this.WorkerPowerShell.BeginInvoke()
    }

    [Hashtable]SetEnabled(
        [Boolean]$Enabled,
        [String]$CurrentPlayingPath
    ) {
        If($this.IsModuleLoaded -EQ $false) {
            $this.IsEnabled = $false

            [String]$UnavailableMsg = ($Global:IsWindows -EQ $true) ? 'BurntToast notifications unavailable (module not installed/loaded)' : (($Global:IsLinux -EQ $true) ? 'Desktop notifications unavailable (notify-send not found on PATH)' : 'Desktop notifications unavailable')

            Return @{
                Changed = $false
                Enabled = $false
                Message = $UnavailableMsg
            }
        }

        [Boolean]$DidChange = ($this.IsEnabled -NE $Enabled)
        $this.IsEnabled     = $Enabled

        If($null -NE $this.ConfigService) {
            $this.ConfigService.SetBurntToastEnabled($this.IsEnabled)
            $null = $this.ConfigService.Save()
        }

        [String]$LabelPrefix = ($Global:IsWindows -EQ $true) ? 'BurntToast notifications' : 'Desktop notifications'

        If($this.IsEnabled -EQ $true) {
            $this.LastNotifiedTrackPath = ($null -EQ $CurrentPlayingPath) ? '' : $CurrentPlayingPath

            Return @{
                Changed = $DidChange
                Enabled = $true
                Message = "$($LabelPrefix): On"
            }
        } Else {
            $this.DismissNotification()

            Return @{
                Changed = $DidChange
                Enabled = $false
                Message = "$($LabelPrefix): Off"
            }
        }
    }

    [Hashtable]ToggleEnabled(
        [String]$CurrentPlayingPath
    ) {
        Return $this.SetEnabled((-NOT $this.IsEnabled), $CurrentPlayingPath)
    }

    [Void]DisablePersistedSetting() {
        $this.NeedsMissingModuleNotice = $false
        $this.IsEnabled                = $false

        If($null -NE $this.ConfigService) {
            $this.ConfigService.SetBurntToastEnabled($false)
            $null = $this.ConfigService.Save()
        }
    }

    [String[]]BuildNotificationLines(
        [MMTrackInfo]$Track
    ) {
        If($null -EQ $Track) {
            Return [String[]]@('PSBoombox', 'Now Playing', '')
        }

        If($Track.HasFullNotificationMetadata() -EQ $true) {
            [String]$ArtistAlbumLine = "$($Track.Artist.Trim()) - $($Track.Album.Trim())"
            [String]$TitleLine       = $Track.Title.Trim()

            Return [String[]]@('PSBoombox', $ArtistAlbumLine, $TitleLine)
        }

        [String]$FallbackName = ($Track.IsPodcastTrack -EQ $true) ? $Track.DisplayName.Trim() : $Track.FileName.Trim()

        If($FallbackName.Length -EQ 0) {
            $FallbackName = ($null -NE $Track.DisplayName) ? $Track.DisplayName.Trim() : ''
        }

        Return [String[]]@('PSBoombox', 'Now Playing', $FallbackName)
    }

    [Void]NotifyTrackChange(
        [MMTrackInfo]$Track
    ) {
        If(($null -EQ $Track) -OR ($this.IsEnabled -EQ $false) -OR ($this.IsModuleLoaded -EQ $false) -OR ($this.IsDisposed -EQ $true)) {
            Return
        }

        [String]$TrackPath         = ($null -EQ $Track.FullPath) ? '' : $Track.FullPath
        [StringComparison]$PathCmp = ($Global:IsLinux -EQ $true) ? [StringComparison]::Ordinal : [StringComparison]::OrdinalIgnoreCase

        If(($TrackPath.Length -GT 0) -AND ($this.LastNotifiedTrackPath.Length -GT 0) -AND ([String]::Equals($TrackPath, $this.LastNotifiedTrackPath, $PathCmp) -EQ $true)) {
            Return
        }

        $this.LastNotifiedTrackPath = $TrackPath

        [MMMetadataService]::PopulateTrackMetadata($Track)

        [String[]]$ToastLines = $this.BuildNotificationLines($Track)
        [String]$Line2        = $ToastLines[1]
        [String]$Line3        = $ToastLines[2]

        If($null -NE $this.DispatchOverride) {
            $null = $this.DispatchOverride.Invoke(
                'Notify',
                $Line3,
                @{
                    UniqueIdentifier = [MMNotificationService]::UniqueIdentifier
                    Silent           = $true
                    IconPath         = $this.IconPath
                    Lines            = $ToastLines
                }
            )

            Return
        }

        If(($null -EQ $this.SharedState) -OR ($null -EQ $this.WakeEvent)) {
            Return
        }

        [Monitor]::Enter($this.SyncLock)

        Try {
            $this.SharedState['PendingAction']           = 'Notify'
            $this.SharedState['PendingTrackName']        = $Line3
            $this.SharedState['PendingLine2']            = $Line2
            $this.SharedState['PendingLine3']            = $Line3
            $this.SharedState['PendingSequence']         = ([Int64]$this.SharedState['PendingSequence']) + 1
            $this.SharedState['HasPendingOrActiveToast'] = $true
        } Finally {
            [Monitor]::Exit($this.SyncLock)
        }

        $null = $this.WakeEvent.Set()
    }

    [Void]DismissNotification() {
        $this.LastNotifiedTrackPath = ''

        If($this.IsDisposed -EQ $true) {
            Return
        }

        If($null -NE $this.DispatchOverride) {
            $null = $this.DispatchOverride.Invoke(
                'Dismiss',
                '',
                @{
                    UniqueIdentifier = [MMNotificationService]::UniqueIdentifier
                }
            )

            Return
        }

        If(($null -EQ $this.SharedState) -OR ($null -EQ $this.WakeEvent)) {
            Return
        }

        [Boolean]$ShouldSignal = $false

        [Monitor]::Enter($this.SyncLock)

        Try {
            If(([Boolean]$this.SharedState['HasPendingOrActiveToast'] -EQ $true) -OR ([Boolean]$this.SharedState['HasActiveToast'] -EQ $true) -OR ([String]$this.SharedState['PendingAction'] -EQ 'Notify')) {
                $this.SharedState['PendingAction']    = 'Dismiss'
                $this.SharedState['PendingTrackName'] = ''
                $this.SharedState['PendingLine2']     = 'Now Playing'
                $this.SharedState['PendingLine3']     = ''
                $this.SharedState['PendingSequence']  = ([Int64]$this.SharedState['PendingSequence']) + 1
                $ShouldSignal                         = $true
            }
        } Finally {
            [Monitor]::Exit($this.SyncLock)
        }

        If($ShouldSignal -EQ $true) {
            $null = $this.WakeEvent.Set()
        }
    }

    [Void]Dispose() {
        If($this.IsDisposed -EQ $true) {
            Return
        }

        $this.IsDisposed            = $true
        $this.IsEnabled             = $false
        $this.LastNotifiedTrackPath = ''

        If($null -NE $this.DispatchOverride) {
            $null = $this.DispatchOverride.Invoke(
                'Dispose',
                '',
                @{
                    UniqueIdentifier = [MMNotificationService]::UniqueIdentifier
                }
            )
        }

        If(($null -NE $this.SharedState) -AND ($null -NE $this.WakeEvent)) {
            [Monitor]::Enter($this.SyncLock)

            Try {
                $this.SharedState['PendingAction']    = 'Shutdown'
                $this.SharedState['PendingTrackName'] = ''
                $this.SharedState['PendingLine2']     = 'Now Playing'
                $this.SharedState['PendingLine3']     = ''
                $this.SharedState['PendingSequence']  = ([Int64]$this.SharedState['PendingSequence']) + 1
            } Finally {
                [Monitor]::Exit($this.SyncLock)
            }

            $null = $this.WakeEvent.Set()
        }

        If(($null -NE $this.WorkerAsyncResult) -AND ($null -NE $this.WorkerAsyncResult.AsyncWaitHandle)) {
            Try {
                $null = $this.WorkerAsyncResult.AsyncWaitHandle.WaitOne(1500)
            } Catch {
                # IGNORE WAIT ERRORS ON SHUTDOWN
            }
        }

        If($null -NE $this.WorkerPowerShell) {
            Try {
                $this.WorkerPowerShell.Stop()
            } Catch {
                # IGNORE STOP ERRORS ON DISPOSE
            }

            Try {
                $this.WorkerPowerShell.Dispose()
            } Catch {
                # IGNORE DISPOSE ERRORS ON DISPOSE
            }

            $this.WorkerPowerShell = $null
        }

        If($null -NE $this.WorkerRunspace) {
            Try {
                $this.WorkerRunspace.Close()
            } Catch {
                # IGNORE CLOSE ERRORS ON DISPOSE
            }

            Try {
                $this.WorkerRunspace.Dispose()
            } Catch {
                # IGNORE DISPOSE ERRORS ON DISPOSE
            }

            $this.WorkerRunspace = $null
        }

        If($null -NE $this.WakeEvent) {
            Try {
                $this.WakeEvent.Dispose()
            } Catch {
                # IGNORE WAKE EVENT DISPOSE ERRORS
            }

            $this.WakeEvent = $null
        }

        $this.WorkerAsyncResult = $null
        $this.SharedState       = $null
    }
}
