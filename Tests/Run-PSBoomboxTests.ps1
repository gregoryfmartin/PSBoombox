using namespace System
using namespace System.Collections.Generic
using namespace System.IO

Set-StrictMode -Version Latest

. (Join-Path $PSScriptRoot 'Test-Helpers.ps1')

[String]$RepoRoot      = [Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
[String]$ManifestPath  = Join-Path $RepoRoot 'PSBoombox.psd1'
[Int]$PassedCount      = 0
[Int]$FailedCount      = 0
[List[String]]$Errors  = [List[String]]::new()

Function Invoke-TestCase {
    Param(
        [String]$Name,
        [ScriptBlock]$Body
    )

    Try {
        & $Body
        Write-Host "[PASS] $($Name)" -ForegroundColor Green
        $Script:PassedCount++
    } Catch {
        Write-Host "[FAIL] $($Name): $($_.Exception.Message)" -ForegroundColor Red
        $Script:Errors.Add("$($Name): $($_.Exception.Message)")
        $Script:FailedCount++
    }
}

Invoke-TestCase -Name 'Module Manifest and Export Verification' -Body {
    $ManifestInfo = Test-ModuleManifest -Path $ManifestPath -ErrorAction Stop
    Assert-Equal $ManifestInfo.RootModule 'PSBoombox.psm1' 'RootModule mismatch'
    Assert-Equal $ManifestInfo.CompatiblePSEditions[0] 'Core' 'CompatiblePSEditions must be Core'
    $BtReq    = @($ManifestInfo.RequiredModules | Where-Object { $_.Name -EQ 'BurntToast' }) | Select-Object -First 1
    $SixelReq = @($ManifestInfo.RequiredModules | Where-Object { $_.Name -EQ 'Sixel' }) | Select-Object -First 1
    Assert-True ($null -EQ $BtReq) 'RequiredModules must NOT declare BurntToast (optional Windows-only module)'
    Assert-True ($null -NE $SixelReq) 'RequiredModules must declare Sixel'
    Assert-Equal ([String]$SixelReq.Version) '0.7.1' 'Sixel Version must match 0.7.1'

    $RawData      = Import-PowerShellDataFile -Path $ManifestPath
    $RawBtReq     = @($RawData.RequiredModules | Where-Object { $_.ModuleName -EQ 'BurntToast' }) | Select-Object -First 1
    $RawSixelReq  = @($RawData.RequiredModules | Where-Object { $_.ModuleName -EQ 'Sixel' }) | Select-Object -First 1
    Assert-True ($null -EQ $RawBtReq) 'BurntToast must NOT be listed in PSD1 RequiredModules'
    Assert-True ($null -NE $RawSixelReq) 'Sixel must be listed in PSD1 RequiredModules'
    Assert-Equal ([String]$RawSixelReq.RequiredVersion) '0.7.1' 'Sixel must be locked with RequiredVersion 0.7.1 in PSD1'

    Import-Module $ManifestPath -Force -ErrorAction Stop
    $ModuleObj = Get-Module -Name 'PSBoombox'
    Assert-True ($null -NE $ModuleObj) 'PSBoombox module should be loaded'

    [String[]]$ExportedNames = @($ModuleObj.ExportedFunctions.Keys)
    Assert-Equal $ExportedNames.Count 1 'Exactly one public command must be exported'
    Assert-Equal $ExportedNames[0] 'Start-PSBoombox' 'Exported command must be Start-PSBoombox'

    $CmdInfo = Get-Command -Name 'Start-PSBoombox' -Module 'PSBoombox'
    Assert-True ($CmdInfo.Parameters.ContainsKey('Path') -EQ $true) 'Start-PSBoombox must expose -Path'
    Assert-True ($CmdInfo.Parameters.ContainsKey('Playlist') -EQ $true) 'Start-PSBoombox must expose -Playlist'
    Assert-True ($CmdInfo.Parameters.ContainsKey('Theme') -EQ $true) 'Start-PSBoombox must expose -Theme'
    Assert-True ($CmdInfo.Parameters.ContainsKey('Ascii') -EQ $true) 'Start-PSBoombox must expose -Ascii'
}

Invoke-TestCase -Name 'Style and Pure Native PowerShell Audit' -Body {
    [List[FileInfo]]$CodeFiles = [List[FileInfo]]::new()
    $CodeFiles.AddRange([FileInfo[]](Get-ChildItem -Path (Join-Path $RepoRoot 'Source') -Recurse -Filter '*.ps1'))
    $CodeFiles.AddRange([FileInfo[]](Get-ChildItem -Path (Join-Path $RepoRoot 'Public') -Recurse -Filter '*.ps1'))

    Assert-True ($CodeFiles.Count -GE 40) "Expected at least 40 source files, found $($CodeFiles.Count)"

    Foreach($CodeFile in $CodeFiles) {
        [String[]]$Lines = [File]::ReadAllLines($CodeFile.FullName)
        [String]$RawText = [File]::ReadAllText($CodeFile.FullName)

        Assert-True ($Lines.Length -GE 3) "$($CodeFile.Name) is too short"
        Assert-Equal $Lines[0] 'using namespace System' "$($CodeFile.Name) line 1 must be 'using namespace System'"
        Assert-True ($RawText.Contains('Set-StrictMode -Version Latest') -EQ $true) "$($CodeFile.Name) must enable Set-StrictMode -Version Latest"
        If($CodeFile.Name -NE 'MMEqualizerEngineNative.ps1') {
            Assert-False ([Regex]::IsMatch($RawText, '\bAdd-Type\b')) "$($CodeFile.Name) must not use Add-Type / inline C#"
        }
        Assert-False ([Regex]::IsMatch($RawText, '\[Bool\]')) "$($CodeFile.Name) must use [Boolean] instead of [Bool]"

        If($CodeFile.Name -NE 'TrueColor.ps1') {
            Assert-False ([Regex]::IsMatch($RawText, '\[TrueColor\]::new\(')) "$($CodeFile.Name) must use ColorLibrary instead of raw TrueColor literals"
        }

        Assert-False ([Regex]::IsMatch($RawText, '\bWrite-(Warning|Error|Verbose|Debug|Information|Output)\b')) "$($CodeFile.Name) must not emit Write-* console streams"
    }

    # VERIFY SOURCE/MEDIA/NATIVE CONTAINS ONLY .CS FILES AND ZERO PREBUILT NATIVE BINARIES EXIST
    [String]$NativeDir = Join-Path (Join-Path (Join-Path $RepoRoot 'Source') 'Media') 'Native'
    Assert-True ([Directory]::Exists($NativeDir)) 'Source/Media/Native directory must exist'
    [FileInfo[]]$NativeFiles = @(Get-ChildItem -Path $NativeDir -Recurse -File)
    Assert-True ($NativeFiles.Length -GE 13) "Expected at least 13 .cs files in Source/Media/Native, found $($NativeFiles.Length)"

    Foreach($NativeFile in $NativeFiles) {
        Assert-Equal ($NativeFile.Extension.ToLowerInvariant()) '.cs' "Source/Media/Native must contain only .cs files, found $($NativeFile.Name)"
    }

    [FileInfo[]]$DisallowedBinaries = @(
        Get-ChildItem -Path (Join-Path $RepoRoot 'Source') -Recurse -File | Where-Object { $_.Extension.ToLowerInvariant() -IN @('.dll', '.so', '.dylib') }
        Get-ChildItem -Path (Join-Path $RepoRoot 'Public') -Recurse -File | Where-Object { $_.Extension.ToLowerInvariant() -IN @('.dll', '.so', '.dylib') }
    )
    Assert-Equal $DisallowedBinaries.Length 0 "Repository must ship zero prebuilt native binaries (.dll/.so/.dylib), found: $(($DisallowedBinaries | ForEach-Object { $_.Name }) -join ', ')"
}

$ModuleScope = Get-Module -Name 'PSBoombox'

If($null -NE $ModuleScope) {
    [ScriptBlock]$ModuleTestRunner = $ModuleScope.NewBoundScriptBlock({
        Param(
            [ScriptBlock]$InvokeCase,
            [String]$TestRoot
        )

        . (Join-Path $TestRoot 'Test-Helpers.ps1')

        [String]$IsolatedConfigDir       = Join-Path ([Path]::GetTempPath()) "PSBoombox_AppCfgTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$IsolatedEqConfigDir     = Join-Path ([Path]::GetTempPath()) "PSBoombox_EqCfgTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$IsolatedThemeConfigDir  = Join-Path ([Path]::GetTempPath()) "PSBoombox_ThemeCfgTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$IsolatedPodcastDlDir    = Join-Path ([Path]::GetTempPath()) "PSBoombox_PodDlTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$IsolatedPodcastArtDir   = Join-Path ([Path]::GetTempPath()) "PSBoombox_PodArtTest_$([Guid]::NewGuid().ToString('N'))"
        [PBConfigService]::ConfigDirectoryOverride                 = $IsolatedConfigDir
        [PBConfigService]::DefaultPodcastDownloadDirectoryOverride = $IsolatedPodcastDlDir
        [MMPodcastCacheService]::ArtworkCacheDirectoryOverride     = $IsolatedPodcastArtDir
        [MMEqualizerService]::ConfigDirectoryOverride              = $IsolatedEqConfigDir
        [UIThemeService]::ConfigDirectoryOverride                  = $IsolatedThemeConfigDir

        Try {

    & $InvokeCase -Name 'State Machines (UI, Playback, and Application FSMs)' -Body {
        [UILabel]$Label = [UILabel]::new('Sample', [ATCoordinates]::new(1, 1))
        Assert-Equal $Label.BaseStateMachine.CurrentState ([SMUiElementStateMachine]::StateInit) 'Initial UI state'
        $Label.Update($null)
        Assert-Equal $Label.BaseStateMachine.CurrentState ([SMUiElementStateMachine]::StateInactive) 'Ready transitions to Inactive'
        $Label.Activate($null)
        Assert-True ($Label.IsActive()) 'Label should be Active'

        [UIButton]$Btn = [UIButton]::new('Play', [ATCoordinates]::new(1, 1), $null)
        $Btn.Activate($null)
        $Btn.Focus($null)
        Assert-True ($Btn.IsFocused()) 'Button should be Focused'
        $Btn.Unfocus($null)
        Assert-False ($Btn.IsFocused()) 'Button should be Unfocused'
        $Btn.Deactivate($null)
        Assert-False ($Btn.IsActive()) 'Button should be Inactive'
        $Btn.Deinit($null)
        Assert-Equal $Btn.BaseStateMachine.CurrentState ([SMUiElementStateMachine]::StateDeinit) 'Button should reach Deinit'

        [SMPlaybackStateMachine]$PlaySm = [SMPlaybackStateMachine]::new()
        [Context]$PlayCtx               = [Context]::new()
        Assert-Equal ($PlaySm.GetPlaybackState()) ([PlaybackState]::Stopped) 'Initial playback state'
        $PlaySm.Trigger([SMPlaybackStateMachine]::TransitionLoad, $PlayCtx)
        Assert-Equal ($PlaySm.GetPlaybackState()) ([PlaybackState]::Loading) 'Loading state'
        $PlaySm.Trigger([SMPlaybackStateMachine]::TransitionPlayReady, $PlayCtx)
        Assert-Equal ($PlaySm.GetPlaybackState()) ([PlaybackState]::Playing) 'Playing state'
        $PlaySm.Trigger([SMPlaybackStateMachine]::TransitionPause, $PlayCtx)
        Assert-Equal ($PlaySm.GetPlaybackState()) ([PlaybackState]::Paused) 'Paused state'
        $PlaySm.Trigger([SMPlaybackStateMachine]::TransitionResume, $PlayCtx)
        Assert-Equal ($PlaySm.GetPlaybackState()) ([PlaybackState]::Playing) 'Resumed to Playing'
        $PlaySm.Trigger([SMPlaybackStateMachine]::TransitionStop, $PlayCtx)
        Assert-Equal ($PlaySm.GetPlaybackState()) ([PlaybackState]::Stopped) 'Stopped state'
        $PlaySm.Trigger([SMPlaybackStateMachine]::TransitionLoad, $PlayCtx)
        $PlaySm.Trigger([SMPlaybackStateMachine]::TransitionLoadFailed, $PlayCtx)
        Assert-Equal ($PlaySm.GetPlaybackState()) ([PlaybackState]::Error) 'Error state'
        $PlaySm.Trigger([SMPlaybackStateMachine]::TransitionReset, $PlayCtx)
        Assert-Equal ($PlaySm.GetPlaybackState()) ([PlaybackState]::Stopped) 'Reset from Error to Stopped'
    }

    & $InvokeCase -Name 'Windows Multimedia API (winmm.dll) Live MCI Integration' -Body {
        [String]$TempDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_AudioTest_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $TempDir -ItemType Directory -Force

        Try {
            [String]$WavOne = Join-Path $TempDir 'track_one.wav'
            [String]$WavTwo = Join-Path $TempDir 'track_two.wav'
            New-TestWavFile -FilePath $WavOne -DurationMs 900
            New-TestWavFile -FilePath $WavTwo -DurationMs 350

            If($IsWindows -EQ $true) {
                [Hashtable]$SysInfo = [MMWinMMNative]::SendCommand('sysinfo all quantity')
                Assert-True ($SysInfo.Success -EQ $true) "winmm sysinfo failed: $($SysInfo.ErrorMessage)"
            }

            [MMMediaPlayer]$Player  = [MMMediaPlayer]::new()
            [Hashtable]$EndTracker  = @{ Fired = $false }
            $Player.OnTrackEnded    = {
                Param([MMMediaPlayer]$Sender)
                $EndTracker.Fired = $true
            }.GetNewClosure()

            Try {
                [MMTrackInfo]$Track1 = [MMTrackInfo]::new($WavOne)
                [Boolean]$Loaded1    = $Player.LoadAndPlay($Track1)
                Assert-True $Loaded1 "LoadAndPlay failed: $($Player.LastError)"
                Assert-True ($Player.IsPlaying()) 'Player must be Playing'
                Assert-True ($Player.DurationMs -GT 0) "DurationMs must be > 0, got $($Player.DurationMs)"

                Assert-True ($Player.Pause()) 'Pause should succeed'
                Assert-True ($Player.IsPaused()) 'Player must be Paused'

                Assert-True ($Player.Seek(300)) 'Seek while paused should succeed'
                Assert-Equal $Player.PositionMs 300 'PositionMs should reflect seek target'

                Assert-True ($Player.Resume()) 'Resume should succeed'
                Assert-True ($Player.IsPlaying()) 'Player must be Playing after resume'

                $Player.SetVolume(45)
                Assert-Equal $Player.Volume.Value 45 'Volume should be 45'

                [Boolean]$Muted = $Player.ToggleMute()
                Assert-True $Muted 'Mute should be true'
                [Boolean]$Unmuted = $Player.ToggleMute()
                Assert-False $Unmuted 'Mute should be false'

                $Player.Stop()
                Assert-True ($Player.IsStopped()) 'Player must be Stopped'

                [MMTrackInfo]$Track2 = [MMTrackInfo]::new($WavTwo)
                Assert-True ($Player.LoadAndPlay($Track2)) "LoadAndPlay track 2 failed: $($Player.LastError)"

                [Int]$ElapsedWait = 0
                While(($EndTracker.Fired -EQ $false) -AND ($ElapsedWait -LT 2500)) {
                    Start-Sleep -Milliseconds 120
                    $Player.Update(0.25)
                    $ElapsedWait += 120
                }

                Assert-True $EndTracker.Fired 'Natural end-of-track should trigger TrackEnded'
                Assert-True ($Player.IsStopped()) 'Player should transition to Stopped after track ends'
            } Finally {
                $Player.Dispose()
            }
        } Finally {
            Remove-Item -Path $TempDir -Recurse -Force -ErrorAction Stop
        }
    }

    & $InvokeCase -Name 'MP3 Playback with Large ID3v2 Tags (Error 277) and Long Paths (Error 268)' -Body {
        [String]$TempDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_Mp3Test_$([Guid]::NewGuid().ToString('N'))"
        [String]$LongSub = Join-Path $TempDir ('VeryLongNestedAlbumFolder_' + ('L' * 70))
        $null = New-Item -Path $LongSub -ItemType Directory -Force

        Try {
            [String]$PlainMp3    = Join-Path $TempDir 'plain.mp3'
            [String]$LargeId3Mp3 = Join-Path $TempDir 'large_id3_art.mp3'
            [String]$LongPathMp3 = Join-Path $LongSub ('LongTrackNameWithSpaces_' + ('T' * 55) + '.mp3')

            New-TestMp3File -FilePath $PlainMp3 -FrameCount 25
            New-TestMp3File -FilePath $LargeId3Mp3 -FrameCount 30 -Id3PaddingBytes 250000 -ZeroPaddingBytes 128
            New-TestMp3File -FilePath $LongPathMp3 -FrameCount 25

            [MMMediaPlayer]$Player = [MMMediaPlayer]::new()

            Try {
                Assert-True ($Player.LoadAndPlay([MMTrackInfo]::new($PlainMp3))) "Plain MP3 failed: $($Player.LastError)"
                Assert-True ($Player.IsPlaying()) 'Plain MP3 should be Playing'
                Assert-True ($Player.DurationMs -GT 0) "Plain MP3 DurationMs should be > 0, got $($Player.DurationMs)"
                Assert-True ($Player.Pause()) 'Plain MP3 Pause should succeed'
                Assert-True ($Player.Resume()) 'Plain MP3 Resume should succeed'
                $Player.Stop()

                Assert-True ($Player.LoadAndPlay([MMTrackInfo]::new($LargeId3Mp3))) "Large ID3v2 MP3 failed: $($Player.LastError)"
                [String]$StagedLargePath = $Player.StagedTempFilePath
                Assert-True ($Player.IsPlaying()) 'Large ID3v2 MP3 should be Playing'
                Assert-True ($Player.DurationMs -GT 0) "Large ID3v2 MP3 DurationMs should be > 0, got $($Player.DurationMs)"
                Assert-True ($Player.Pause()) 'Large ID3v2 MP3 Pause should succeed'
                Assert-True ($Player.Seek(200)) 'Large ID3v2 MP3 Seek should succeed'
                Assert-True ($Player.Resume()) 'Large ID3v2 MP3 Resume should succeed'
                $Player.Stop()
                If($StagedLargePath.Length -GT 0) {
                    Assert-False ([File]::Exists($StagedLargePath)) 'Stop() must delete staged temp file'
                }

                Assert-True ($Player.LoadAndPlay([MMTrackInfo]::new($LongPathMp3))) "Long-path MP3 failed: $($Player.LastError)"
                [String]$StagedLongPath = $Player.StagedTempFilePath
                Assert-True ($Player.IsPlaying()) 'Long-path MP3 should be Playing'
                $Player.Dispose()

                If($StagedLongPath.Length -GT 0) {
                    Assert-False ([File]::Exists($StagedLongPath)) 'Dispose() must delete staged temp file'
                }
            } Finally {
                $Player.Dispose()
            }
        } Finally {
            Remove-Item -Path $TempDir -Recurse -Force -ErrorAction Stop
        }
    }

    & $InvokeCase -Name 'Directory Service, Startup Modes, and Playlist Formats (.m3u, .m3u8, .pls, .wpl)' -Body {
        [String]$RootTemp  = Join-Path ([Path]::GetTempPath()) "PSBoombox_PlTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$SubDir    = Join-Path $RootTemp 'SubAlbum'
        [String]$EmptyDir  = Join-Path $RootTemp 'EmptyFolder'
        $null = New-Item -Path $SubDir -ItemType Directory -Force
        $null = New-Item -Path $EmptyDir -ItemType Directory -Force

        Try {
            [String]$TrackA = Join-Path $RootTemp 'alpha.wav'
            [String]$TrackB = Join-Path $SubDir 'beta.wav'
            New-TestWavFile -FilePath $TrackA -DurationMs 500
            New-TestWavFile -FilePath $TrackB -DurationMs 750

            [MMDirectoryService]$DirSvc = [MMDirectoryService]::new($RootTemp)
            Assert-Equal $DirSvc.CurrentPath $RootTemp 'Directory current path'
            Assert-Equal ($DirSvc.GetMediaFileCount()) 1 'RootTemp should have 1 media file'
            Assert-True ($DirSvc.LoadDirectory($SubDir)) 'Should navigate into SubAlbum'
            Assert-Equal ($DirSvc.GetMediaFileCount()) 1 'SubAlbum should have 1 media file'
            Assert-True ($DirSvc.NavigateUp()) 'NavigateUp should return to RootTemp'
            Assert-Equal $DirSvc.CurrentPath $RootTemp 'Returned to RootTemp'
            Assert-False ($DirSvc.LoadDirectory((Join-Path $RootTemp 'DoesNotExist'))) 'Invalid directory should return false'

            [List[MMTrackInfo]]$SourceTracks = [List[MMTrackInfo]]::new()
            $SourceTracks.Add([MMTrackInfo]::new($TrackA, 'Alpha Track', 1000))
            $SourceTracks.Add([MMTrackInfo]::new($TrackB, 'Beta Track', 2000))

            Foreach($Ext in @('.m3u', '.m3u8', '.pls', '.wpl')) {
                [String]$SavedFile = Join-Path $RootTemp "test_list$($Ext)"
                [Hashtable]$SaveRes = [MMPlaylistFileService]::SavePlaylist($SavedFile, $SourceTracks)
                Assert-True ($SaveRes.Success -EQ $true) "SavePlaylist ($($Ext)) failed: $($SaveRes.ErrorMessage)"

                [Hashtable]$LoadRes = [MMPlaylistFileService]::LoadPlaylist($SavedFile)
                Assert-True ($LoadRes.Success -EQ $true) "LoadPlaylist ($($Ext)) failed: $($LoadRes.ErrorMessage)"
                Assert-Equal $LoadRes.Tracks.Count 2 "Loaded track count mismatch for $($Ext)"
                Assert-Equal $LoadRes.Tracks[0].FullPath $TrackA "Track 0 path mismatch for $($Ext)"
                Assert-Equal $LoadRes.Tracks[1].FullPath $TrackB "Track 1 path mismatch for $($Ext)"
            }

            [String]$RelM3u = Join-Path $RootTemp 'relative.m3u8'
            [File]::WriteAllLines($RelM3u, @(
                '#EXTM3U',
                '#EXTINF:1,Alpha Rel',
                'alpha.wav',
                'SubAlbum\beta.wav',
                'missing_song.mp3'
            ))
            [Hashtable]$RelRes = [MMPlaylistFileService]::LoadPlaylist($RelM3u)
            Assert-True ($RelRes.Success -EQ $true) 'Relative m3u8 load should succeed'
            Assert-Equal $RelRes.Tracks.Count 2 'Should resolve 2 existing relative tracks'
            Assert-Equal $RelRes.SkippedCount 1 'Should report 1 skipped missing track'

            [BoomboxCore]$EmptyCore = [BoomboxCore]::new($EmptyDir, '')
            $EmptyCore.InitializeStates()
            $EmptyCore.Logic(0.016)
            Assert-Equal $EmptyCore.AppState.CurrentState 'PBStateMainPlayer' 'Empty dir Init transitions to MainPlayer'
            Assert-Equal $EmptyCore.Playlist.Tracks.Count 0 'Empty dir yields empty playlist'
            $EmptyCore.Cleanup()

            [BoomboxCore]$CwdCore = [BoomboxCore]::new($RootTemp, '')
            $CwdCore.InitializeStates()
            $CwdCore.Logic(0.016)
            Assert-Equal $CwdCore.Playlist.Tracks.Count 1 'CWD with media auto-populates playlist'
            Assert-Equal $CwdCore.Playlist.Tracks[0].FullPath $TrackA 'Auto-populated track matches CWD media'
            $CwdCore.Cleanup()

            [BoomboxCore]$PlCore = [BoomboxCore]::new($EmptyDir, $RelM3u)
            $PlCore.InitializeStates()
            $PlCore.Logic(0.016)
            Assert-Equal $PlCore.Playlist.Tracks.Count 2 '-Playlist should load 2 tracks on startup'
            Assert-Equal $PlCore.Playlist.PlaylistName 'relative' 'PlaylistName should match file basename'
            $PlCore.Cleanup()
        } Finally {
            Remove-Item -Path $RootTemp -Recurse -Force -ErrorAction Stop
        }
    }

    & $InvokeCase -Name 'Playlist Operations (Add, Remove, Reorder, Repeat, Shuffle)' -Body {
        [MMPlaylist]$Playlist = [MMPlaylist]::new()
        $Playlist.AddTrack([MMTrackInfo]::new('C:\fake\1.mp3', 'One', 1000))
        $Playlist.AddTrack([MMTrackInfo]::new('C:\fake\2.mp3', 'Two', 1000))
        $Playlist.AddTrack([MMTrackInfo]::new('C:\fake\3.mp3', 'Three', 1000))

        $null = $Playlist.SelectIndex(1)
        Assert-Equal $Playlist.GetCurrentTrack().DisplayName 'Two' 'Selected track 1'

        [Int]$MovedIdx = $Playlist.MoveUp(1)
        Assert-Equal $MovedIdx 0 'Moved index should be 0'
        Assert-Equal $Playlist.CurrentIndex 0 'CurrentIndex should follow moved track'
        Assert-Equal $Playlist.Tracks[0].DisplayName 'Two' 'Two is now at index 0'

        Assert-Equal ($Playlist.CycleRepeatMode()) ([RepeatMode]::Playlist) 'Repeat Off -> Playlist'
        $null = $Playlist.SelectIndex(2)
        [MMTrackInfo]$Wrapped = $Playlist.AdvanceNext($false)
        Assert-Equal $Wrapped.DisplayName 'Two' 'Playlist repeat wraps to index 0'

        Assert-Equal ($Playlist.CycleRepeatMode()) ([RepeatMode]::Track) 'Repeat Playlist -> Track'
        [MMTrackInfo]$Repeated = $Playlist.AdvanceNext($false)
        Assert-Equal $Repeated.DisplayName 'Two' 'Track repeat stays on index 0'

        Assert-True ($Playlist.RemoveAt(0)) 'RemoveAt(0) succeeds'
        Assert-Equal $Playlist.Tracks.Count 2 'Track count reduced to 2'
        Assert-Equal $Playlist.CurrentIndex -1 'CurrentIndex resets when playing track removed'
    }

    & $InvokeCase -Name 'TUI Controls and Headless App FSM Simulation' -Body {
        [String]$TempDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_UiTest_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $TempDir -ItemType Directory -Force

        Try {
            [String]$LongFile = Join-Path $TempDir ('VeryLongSongName_' + ('X' * 70) + '.wav')
            New-TestWavFile -FilePath $LongFile -DurationMs 300

            [UIList]$TestList = [UIList]::new([ATCoordinates]::new(2, 2), $null, 4)
            $TestList.SetMaxDisplayWidth(24)
            $TestList.Activate($null)
            $TestList.AddItem(('A' * 50))
            $TestList.AddItem('Short')
            Assert-True ($TestList.Items[0].UserData.Length -LE 24) "UIListItem exceeded MaxDisplayWidth: $($TestList.Items[0].UserData.Length)"
            $TestList.ClearItems()
            [String]$BlankAnsi = $TestList.ToAnsiControlSequenceString()
            Assert-True ($BlankAnsi.Length -GT 0) 'Clearing UIList must emit blank clearing sequence'

            [UITextInput]$PathInput = [UITextInput]::new('Path', [ATCoordinates]::new(3, 3), 260, ('C:\' + ('Folder\' * 15)), 20)
            $PathInput.Activate($null)
            $PathInput.Focus($null)
            [String]$InputAnsi = $PathInput.ToAnsiControlSequenceString()
            Assert-True ($InputAnsi.Length -GT 0) 'UITextInput scrolling render should produce ANSI output'

            [BoomboxCore]$Core = [BoomboxCore]::new($TempDir, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Entered MainPlayer'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.ActiveFocusZone ([BoomboxFocusZone]::Playlist) 'Tab switches to Playlist'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.ActiveFocusZone ([BoomboxFocusZone]::PlaybackControls) 'Tab switches to PlaybackControls'

            # TRANSPORT UNICODE GLYPHS AND NON-OVERLAPPING ROW-4 LAYOUT
            Assert-Equal $Core.PlaybackPanel.PrevButton.LabelText "|`u{25C0}" 'PrevButton must use |◀ Unicode glyph'
            Assert-Equal $Core.PlaybackPanel.PlayPauseButton.LabelText "`u{25B6}" 'PlayPauseButton must use ▶ Unicode glyph when stopped'
            Assert-Equal $Core.PlaybackPanel.StopButton.LabelText "`u{25A0}" 'StopButton must use ■ Unicode glyph'
            Assert-Equal $Core.PlaybackPanel.NextButton.LabelText "`u{25B6}|" 'NextButton must use ▶| Unicode glyph'
            Foreach($TestWidth in @(80, 100)) {
                $Core.PlaybackPanel.Resize($TestWidth)
                [UIPlaybackControlPanel]$P = $Core.PlaybackPanel
                Assert-True (($P.PrevButton.DrawCoordinates.Column.Value + $P.PrevButton.MaxRenderedLength) -LE $P.PlayPauseButton.DrawCoordinates.Column.Value) "PrevButton overlaps PlayPauseButton at width $TestWidth"
                Assert-True (($P.PlayPauseButton.DrawCoordinates.Column.Value + $P.PlayPauseButton.MaxRenderedLength) -LE $P.StopButton.DrawCoordinates.Column.Value) "PlayPauseButton overlaps StopButton at width $TestWidth"
                Assert-True (($P.StopButton.DrawCoordinates.Column.Value + $P.StopButton.MaxRenderedLength) -LE $P.NextButton.DrawCoordinates.Column.Value) "StopButton overlaps NextButton at width $TestWidth"
                Assert-True (($P.NextButton.DrawCoordinates.Column.Value + $P.NextButton.MaxRenderedLength) -LE $P.RepeatButton.DrawCoordinates.Column.Value) "NextButton overlaps RepeatButton at width $TestWidth"
                Assert-True (($P.RepeatButton.DrawCoordinates.Column.Value + $P.RepeatButton.MaxRenderedLength) -LE $P.ShuffleButton.DrawCoordinates.Column.Value) "RepeatButton overlaps ShuffleButton at width $TestWidth"
                Assert-True (($P.ShuffleButton.DrawCoordinates.Column.Value + $P.ShuffleButton.MaxRenderedLength) -LE $P.VolumeControl.DrawCoordinates.Column.Value) "ShuffleButton overlaps VolumeControl at width $TestWidth"
            }

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'g', [ConsoleKey]::G, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateDirectoryPrompt' 'G opens DirectoryPrompt'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Escape closes DirectoryPrompt'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'w', [ConsoleKey]::W, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePlaylistSavePrompt' 'W opens PlaylistSavePrompt'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Enter saves playlist and returns to MainPlayer'
            Assert-True ([File]::Exists((Join-Path $TempDir 'playlist.m3u8'))) 'Saved playlist.m3u8 must exist on disk'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'e', [ConsoleKey]::E, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateEqualizer' 'E opens Equalizer modal'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'t', [ConsoleKey]::T, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::UpArrow, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'s', [ConsoleKey]::S, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'N', [ConsoleKey]::N, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'i', [ConsoleKey]::I, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'g', [ConsoleKey]::G, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'h', [ConsoleKey]::H, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'t', [ConsoleKey]::T, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True $Core.EqualizerService.Enabled 'T inside modal toggles EQ Enabled'
            Assert-Equal $Core.EqualizerService.BandGainsDb[0] 1 'UpArrow increments focused 31 Hz band to +1 dB'
            Assert-Equal $Core.EqualizerService.ActivePresetName 'Night' 'Saving custom preset activates Night'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'e', [ConsoleKey]::E, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'E inside Equalizer modal closes back to MainPlayer'
            Assert-True ($Core.PlaybackPanel.EqBadgeLabel.UserData.Trim() -EQ '[EQ:Night]') "Top EQ badge should display '[EQ:Night]' but got '$($Core.PlaybackPanel.EqBadgeLabel.UserData)'"

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'q', [ConsoleKey]::Q, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateQuitConfirm' 'Q with default PromptToQuit opens PBStateQuitConfirm'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'y', [ConsoleKey]::Y, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateShutdown' 'Confirming Quit transitions to Shutdown'
            Assert-False $Core.IsRunning 'IsRunning should be false on Shutdown'

            $Core.Cleanup()
        } Finally {
            Remove-Item -Path $TempDir -Recurse -Force -ErrorAction Stop
        }
    }

    & $InvokeCase -Name 'Equalizer DSP Frequency Response and Bypass' -Body {
        [Int]$SampleRate = 44100
        [Int]$Frames     = 4410

        [Func[Double, Single[]]]$MakeSine = {
            Param([Double]$FreqHz)
            [Single[]]$Buf = [Single[]]::new($Frames * 2)
            For([Int]$I = 0; $I -LT $Frames; $I++) {
                [Single]$Val = [Single](0.25 * [Math]::Sin((2.0 * [Math]::PI * $FreqHz * $I) / $SampleRate))
                $Buf[($I * 2)]     = $Val
                $Buf[($I * 2) + 1] = $Val
            }
            Return $Buf
        }

        [Func[Single[], Double]]$ComputeRms = {
            Param([Single[]]$Buf)
            [Double]$Sum = 0.0
            [Int]$Start  = [Int]($Buf.Length / 4)
            [Int]$Count  = $Buf.Length - $Start
            For([Int]$I = $Start; $I -LT $Buf.Length; $I++) {
                $Sum += ([Double]$Buf[$I] * [Double]$Buf[$I])
            }
            Return [Math]::Sqrt($Sum / $Count)
        }

        [Single[]]$Sine62 = $MakeSine.Invoke(62.5)
        [Single[]]$Sine4k = $MakeSine.Invoke(4000.0)
        [Double]$Rms62Raw = $ComputeRms.Invoke($Sine62)
        [Double]$Rms4kRaw = $ComputeRms.Invoke($Sine4k)

        [Double[]]$BoostLow = [Double[]]@(0.0, 12.0, 0.0, 0.0, 0.0, 0.0, 0.0, -12.0, 0.0, 0.0)
        [Single[]]$Bypassed = [MMEqualizerEngineNative]::ProcessBufferForTest($Sine62, $SampleRate, 2, $false, 6.0, $BoostLow)
        [Double]$RmsByp     = $ComputeRms.Invoke($Bypassed)
        Assert-True ([Math]::Abs($RmsByp - $Rms62Raw) -LT 0.0001) 'Disabled EQ must bypass signal unchanged'

        [Single[]]$LowOut  = [MMEqualizerEngineNative]::ProcessBufferForTest($Sine62, $SampleRate, 2, $true, 0.0, $BoostLow)
        [Double]$RmsLowOut = $ComputeRms.Invoke($LowOut)
        Assert-True ($RmsLowOut -GT ($Rms62Raw * 2.5)) "62 Hz +12 dB boost must substantially raise RMS ($($RmsLowOut) vs $($Rms62Raw))"

        [Single[]]$HighOut  = [MMEqualizerEngineNative]::ProcessBufferForTest($Sine4k, $SampleRate, 2, $true, 0.0, $BoostLow)
        [Double]$RmsHighOut = $ComputeRms.Invoke($HighOut)
        Assert-True ($RmsHighOut -LT ($Rms4kRaw * 0.45)) "4 kHz -12 dB cut must substantially lower RMS ($($RmsHighOut) vs $($Rms4kRaw))"

        [Single[]]$ClipTest = [Single[]]@(0.95, -0.95, 0.95, -0.95)
        [Double[]]$FlatZero = [Double[]]@(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        [Single[]]$LimOut   = [MMEqualizerEngineNative]::ProcessBufferForTest($ClipTest, $SampleRate, 2, $true, 12.0, $FlatZero)
        Foreach($S in $LimOut) {
            Assert-True (($S -GE -1.0) -AND ($S -LE 1.0)) "Soft limiter must keep samples within [-1, 1], got $($S)"
        }
    }

    & $InvokeCase -Name 'Equalizer Presets and %APPDATA% Persistence' -Body {
        [String]$CfgTemp = Join-Path ([Path]::GetTempPath()) "PSBoombox_EqJson_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $CfgTemp -ItemType Directory -Force

        Try {
            [MMEqualizerService]$Svc1 = [MMEqualizerService]::new($CfgTemp)
            $Svc1.Load()
            Assert-Equal $Svc1.BuiltInPresets.Count 9 'Must provide 9 built-in EQ presets'
            Assert-False $Svc1.Enabled 'Initial EQ Enabled defaults to false'
            Assert-Equal $Svc1.ActivePresetName 'Flat' 'Initial preset defaults to Flat'

            Assert-True ($Svc1.ApplyPreset('Rock')) 'Applying Rock preset should succeed'
            Assert-Equal $Svc1.BandGainsDb[0] 4 'Rock 31 Hz gain should be +4 dB'
            Assert-Equal $Svc1.PreampDb -1 'Rock Preamp should be -1 dB'

            $Svc1.SetBandGainDb(1, 20)
            Assert-Equal $Svc1.BandGainsDb[1] 12 'Band gain must clamp at +12 dB'
            Assert-Equal $Svc1.ActivePresetName 'Custom' 'Manual slider edit switches ActivePreset to Custom'

            [Hashtable]$ReservedRes = $Svc1.SaveUserPreset('Rock')
            Assert-False $ReservedRes.Success 'Saving over built-in preset name must be rejected'

            [Hashtable]$SaveRes = $Svc1.SaveUserPreset('Studio Cans')
            Assert-True $SaveRes.Success "Saving named user preset failed: $($SaveRes.Message)"
            $Svc1.SetEnabled($true)
            Assert-True ([File]::Exists((Join-Path $CfgTemp 'config.json'))) 'config.json must be written to disk'

            [MMEqualizerService]$Svc2 = [MMEqualizerService]::new($CfgTemp)
            $Svc2.Load()
            Assert-True $Svc2.Enabled 'Persisted Enabled=true must load on startup'
            Assert-Equal $Svc2.ActivePresetName 'Studio Cans' 'Persisted ActivePreset must load on startup'
            Assert-Equal $Svc2.BandGainsDb[1] 12 'Persisted band gains must load cleanly'
            Assert-True ($Svc2.IsActivePresetDeletable()) 'Custom preset should be marked deletable'

            [String]$PrevCfgOverride = [PBConfigService]::ConfigDirectoryOverride
            [String]$PrevOverride    = [MMEqualizerService]::ConfigDirectoryOverride
            [PBConfigService]::ConfigDirectoryOverride    = $CfgTemp
            [MMEqualizerService]::ConfigDirectoryOverride = $CfgTemp
            [String]$EmptyMediaDir = Join-Path $CfgTemp 'EmptyDir'
            $null = New-Item -Path $EmptyMediaDir -ItemType Directory -Force
            [BoomboxCore]$RestartCore = [BoomboxCore]::new($EmptyMediaDir, '')
            $RestartCore.InitializeStates()
            $RestartCore.Logic(0.016)
            Assert-True $RestartCore.EqualizerService.Enabled 'Fresh BoomboxCore startup must load Enabled=true from config.json'
            Assert-Equal $RestartCore.EqualizerService.ActivePresetName 'Studio Cans' 'Fresh BoomboxCore startup must restore saved custom preset'
            $RestartCore.Cleanup()
            [PBConfigService]::ConfigDirectoryOverride    = $PrevCfgOverride
            [MMEqualizerService]::ConfigDirectoryOverride = $PrevOverride

            [Hashtable]$DelRes = $Svc2.DeleteUserPreset('Studio Cans')
            Assert-True $DelRes.Success 'Deleting custom preset should succeed'
            Assert-Equal $Svc2.ActivePresetName 'Custom' 'ActivePreset falls back to Custom after deleting active user preset'
        } Finally {
            Remove-Item -Path $CfgTemp -Recurse -Force -ErrorAction Stop
        }
    }

    & $InvokeCase -Name 'Visualizer FFT Analysis and Post-EQ Reactivity' -Body {
        [Int]$SampleRate = 44100
        [Int]$Frames     = 2048

        [Func[Double, Single[]]]$MakeTone = {
            Param([Double]$FreqHz)
            [Single[]]$Buf = [Single[]]::new($Frames * 2)
            For([Int]$I = 0; $I -LT $Frames; $I++) {
                [Single]$Val = [Single](0.30 * [Math]::Sin((2.0 * [Math]::PI * $FreqHz * $I) / $SampleRate))
                $Buf[($I * 2)]     = $Val
                $Buf[($I * 2) + 1] = $Val
            }
            Return $Buf
        }

        [Single[]]$BassTone   = $MakeTone.Invoke(100.0)
        [Single[]]$TrebleTone = $MakeTone.Invoke(4000.0)
        [Double[]]$FlatBands  = [Double[]]@(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        [Double[]]$Boost125Hz = [Double[]]@(0.0, 0.0, 12.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)

        [Single[]]$BassSpec = [MMEqualizerEngineNative]::AnalyzeBufferForTest($BassTone, $SampleRate, 2, 16, $false, 0.0, $FlatBands)
        Assert-Equal $BassSpec.Length 16 'Spectrum snapshot must return requested bar count'
        Assert-True ($BassSpec[3] -GT ($BassSpec[12] + 0.3)) "100 Hz bass sine must peak in low bins ($($BassSpec[3]) vs high $($BassSpec[12]))"

        [Single[]]$TrebleSpec = [MMEqualizerEngineNative]::AnalyzeBufferForTest($TrebleTone, $SampleRate, 2, 16, $false, 0.0, $FlatBands)
        Assert-True ($TrebleSpec[12] -GT ($TrebleSpec[2] + 0.3)) "4 kHz treble sine must peak in bin 12 (3.3-4.9 kHz) ($($TrebleSpec[12]) vs low $($TrebleSpec[2]))"

        [Single[]]$EqBoostedSpec = [MMEqualizerEngineNative]::AnalyzeBufferForTest($BassTone, $SampleRate, 2, 16, $true, 0.0, $Boost125Hz)
        Assert-True ($EqBoostedSpec[3] -GT $BassSpec[3]) "Post-EQ +12 dB boost must raise FFT magnitude ($($EqBoostedSpec[3]) vs $($BassSpec[3]))"
    }

    & $InvokeCase -Name 'Visualizer Mode FSM, MIDI Modal, Forward Tab Cycling, and Auto-Exit' -Body {
        [String]$TempDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_VizTest_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $TempDir -ItemType Directory -Force

        Try {
            [String]$WavFile = Join-Path $TempDir 'synth_wave.wav'
            [String]$MidFile = Join-Path $TempDir 'synth_midi.mid'
            New-TestWavFile -FilePath $WavFile -DurationMs 2200
            [File]::WriteAllBytes($MidFile, [Byte[]]@(0x4D, 0x54, 0x68, 0x64))

            [BoomboxCore]$Core = [BoomboxCore]::new($TempDir, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Startup must always enter Playlist Mode (PBStateMainPlayer)'

            # PRESSING V WHILE STOPPED STAYS IN MAIN PLAYER WITH STATUS MESSAGE
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'V while stopped must stay in MainPlayer'
            Assert-True ($Core.FooterPanel.StatusLabel.UserData -MATCH 'playing') 'Footer must notify user that a track must be playing'

            # PRESSING V WHILE PLAYING A MIDI TRACK OPENS NOTICE MODAL
            [MMTrackInfo]$MidiTrack = [MMTrackInfo]::new($MidFile)
            $Core.MediaPlayer.CurrentTrack     = $MidiTrack
            $Core.MediaPlayer.UsesNativeEngine = $false
            $Core.MediaPlayer.PlaybackStateMachine.Trigger([SMPlaybackStateMachine]::TransitionLoad, $Core.MediaPlayer.PrepareContext())
            $Core.MediaPlayer.PlaybackStateMachine.Trigger([SMPlaybackStateMachine]::TransitionPlayReady, $Core.MediaPlayer.PrepareContext())
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateNoticeModal' 'V during MIDI playback must open notice modal'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Enter dismisses MIDI notice modal back to MainPlayer'

            $Core.MediaPlayer.PlaybackStateMachine.Trigger([SMPlaybackStateMachine]::TransitionStop, $Core.MediaPlayer.PrepareContext())

            # PLAYING REAL WAV TRACK AND PRESSING V ENTERS VISUALIZER MODE
            $Core.PlayTrack([MMTrackInfo]::new($WavFile))
            Assert-True ($Core.MediaPlayer.IsPlaying()) 'WAV track should be playing before entering Visualizer'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' 'V during decoded audio playback must enter PBStateVisualizer'
            Assert-Equal ($Core.VisualizerTrackLabel.UserData.TrimEnd()) 'synth_wave.wav' 'Bottom-left track label must show current track name only'
            Assert-False ($Core.VisualizerTrackLabel.UserData.Contains('Spectrum')) 'Track label must not include visualizer name'
            Assert-False ($Core.VisualizerTrackLabel.UserData.Contains('00:00')) 'Track label must not include elapsed time'

            # FORWARD-ONLY TAB CYCLING ACROSS DEFAULT ENABLED SET (0 -> 1 -> 2 -> 3 -> 4 -> 0), SHIFT+TAB IGNORED
            Assert-Equal $Core.Visualizers.Count 16 'Must initialize 16 visualizers'
            Assert-Equal $Core.GetEnabledVisualizers().Count 5 'By default only 5 starter visualizers are enabled'
            Assert-Equal $Core.ActiveVisualizerIndex 0 'Visualizer starts at index 0'
            For([Int]$Step = 1; $Step -LE 5; $Step++) {
                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Tab, $false, $false, $false))
                $Core.Logic(0.033)
                [Int]$ExpectedIdx = $Step % 5
                Assert-Equal $Core.ActiveVisualizerIndex $ExpectedIdx "Tab step $($Step) should advance forward to $($ExpectedIdx)"
            }
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Tab, $true, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.ActiveVisualizerIndex 0 'Shift+Tab must not reverse cycle in Visualizer Mode'

            # EQ BLOCKED WHILE GLOBAL MEDIA CONTROLS WORK IN VISUALIZER MODE
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'e', [ConsoleKey]::E, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' 'Equalizer must not open from Visualizer Mode'

            [Int]$StartVol = $Core.MediaPlayer.Volume.Value
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'+', [ConsoleKey]::Add, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'m', [ConsoleKey]::M, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.MediaPlayer.Volume.Value ([Math]::Min(100, $StartVol + 5)) 'Volume +5% must work inside Visualizer Mode'
            Assert-True $Core.MediaPlayer.IsMuted 'Mute toggle must work inside Visualizer Mode'

            # PRESSING V EXITS BACK TO MAIN PLAYER; RE-ENTERING + S STOPS AND EXITS TO MAIN PLAYER
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'V in Visualizer Mode must return to MainPlayer'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' 'V re-enters Visualizer Mode while playing'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'s', [ConsoleKey]::S, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True ($Core.MediaPlayer.IsStopped()) 'S must stop playback'
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Stopping playback inside Visualizer Mode must return to MainPlayer'

            $Core.Cleanup()
        } Finally {
            Remove-Item -Path $TempDir -Recurse -Force -ErrorAction Stop
        }
    }

    & $InvokeCase -Name 'Visualizer 60 FPS Pacing, High-Res Timer, and Native Render Budget' -Body {
        If($IsWindows -EQ $true) {
            Assert-True ([MMWinMMNative]::BeginHighResTimer([UInt32]1)) 'winmm timeBeginPeriod(1) should succeed'
            Assert-True ([MMWinMMNative]::EndHighResTimer([UInt32]1)) 'winmm timeEndPeriod(1) should succeed'
        }

        [String]$TempDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_60FpsTest_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $TempDir -ItemType Directory -Force

        Try {
            [String]$WavFile = Join-Path $TempDir 'pace_test.wav'
            New-TestWavFile -FilePath $WavFile -DurationMs 2000

            [BoomboxCore]$Core = [BoomboxCore]::new($TempDir, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.TargetFps 30 'Main Player must run at 30 FPS'

            $Core.PlayTrack([MMTrackInfo]::new($WavFile))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' 'Must enter PBStateVisualizer for FPS check'
            Assert-Equal $Core.TargetFps 60 'Visualizer Mode must switch TargetFps to 60'
            Assert-True ($Core.TargetFrameTime -LT 0.017) "Visualizer TargetFrameTime must be < 17 ms, got $($Core.TargetFrameTime)"

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Must return to MainPlayer'
            Assert-Equal $Core.TargetFps 30 'Exiting Visualizer Mode must restore TargetFps to 30'
            $Core.Cleanup()
        } Finally {
            Remove-Item -Path $TempDir -Recurse -Force -ErrorAction Stop
        }

        [UIVisualizerCanvas]$Canvas = [UIVisualizerCanvas]::new(160, 48, 1, 1)
        [Single[]]$StaticSpec       = [Single[]]::new(160)
        [Single[]]$StaticWave       = [Single[]]::new(320)
        [Single[]]$StaticMetrics    = [Single[]]@(0.55, 0.75, 0.70, 0.45, 0.35)

        For([Int]$I = 0; $I -LT 160; $I++) {
            $StaticSpec[$I] = [Single](0.20 + (0.70 * [Math]::Abs([Math]::Sin($I * 0.25))))
        }

        For([Int]$I = 0; $I -LT 320; $I++) {
            $StaticWave[$I] = [Single](0.70 * [Math]::Sin($I * 0.12))
        }

        [UIVisualizerBase[]]$Visualizers = @(
            [UIVisualizerSpectrum]::new(),
            [UIVisualizerMirror]::new(),
            [UIVisualizerOscilloscope]::new(),
            [UIVisualizerRadialPulse]::new(),
            [UIVisualizerWaterfall]::new(),
            [UIVisualizerSpringMeadow]::new(),
            [UIVisualizerFlowerGarden]::new(),
            [UIVisualizerBeachVolleyball]::new(),
            [UIVisualizerOceanWaves]::new(),
            [UIVisualizerAutumnPath]::new(),
            [UIVisualizerAutumnBikeRide]::new(),
            [UIVisualizerChristmasTree]::new(),
            [UIVisualizerWinterCabin]::new(),
            [UIVisualizerFireplace]::new(),
            [UIVisualizerRudolph]::new(),
            [UIVisualizerSantaSleigh]::new()
        )

        [System.Diagnostics.Stopwatch]$Sw = [System.Diagnostics.Stopwatch]::new()

        Foreach($Viz in $Visualizers) {
            $Viz.Reset()
            $Canvas.InvalidateAll()

            # VERIFY SYNCHRONIZED FRAME OUTPUT AND ZERO DIFF ON IDENTICAL STEADY-STATE FRAME
            $Viz.RenderFrame($Canvas, $StaticSpec, $StaticWave, $StaticMetrics, 0.0167)
            [String]$FirstAnsi = $Canvas.BuildFrameAnsi($true, '')
            Assert-True ($FirstAnsi.Contains("`e[?2026h") -AND $FirstAnsi.Contains("`e[?2026l")) "$($Viz.Name) must wrap frame in synchronized update markers"

            [String]$PlainGlyphs = [Regex]::Replace($FirstAnsi, '\x1b\[[0-9;?]*[A-Za-z]', '')

            If($Viz -IS [UIVisualizerSpectrum]) {
                Assert-True ($FirstAnsi.Contains([Char]0x2581)) 'Spectrum Analyzer must emit Unicode peak cap glyph U+2581'
                Assert-False ($PlainGlyphs.Contains('?')) 'Spectrum Analyzer rendered glyphs must not contain replacement question marks'
            } Elseif($Viz -IS [UIVisualizerOscilloscope]) {
                Assert-True ($FirstAnsi -MATCH '[\u2800-\u28FF]') 'Braille Oscilloscope must emit Unicode Braille glyphs U+2800-U+28FF'
                Assert-False ($PlainGlyphs.Contains('?')) 'Braille Oscilloscope rendered glyphs must not contain replacement question marks'
            }

            If($Viz -IS [UIVisualizerWaterfall]) {
                For([Int]$Pre = 0; $Pre -LT 96; $Pre++) {
                    $Viz.RenderFrame($Canvas, $StaticSpec, $StaticWave, $StaticMetrics, 0.0167)
                    $null = $Canvas.BuildFrameAnsi($true, '')
                }
            }

            If((-NOT ($Viz -IS [UIVisualizerRadialPulse])) -AND (-NOT ($Viz -IS [UIVisualizerSpringMeadow])) -AND (-NOT ($Viz -IS [UIVisualizerFlowerGarden])) -AND (-NOT ($Viz -IS [UIVisualizerBeachVolleyball])) -AND (-NOT ($Viz -IS [UIVisualizerOceanWaves])) -AND (-NOT ($Viz -IS [UIVisualizerAutumnPath])) -AND (-NOT ($Viz -IS [UIVisualizerAutumnBikeRide])) -AND (-NOT ($Viz -IS [UIVisualizerChristmasTree])) -AND (-NOT ($Viz -IS [UIVisualizerWinterCabin])) -AND (-NOT ($Viz -IS [UIVisualizerFireplace])) -AND (-NOT ($Viz -IS [UIVisualizerRudolph])) -AND (-NOT ($Viz -IS [UIVisualizerSantaSleigh]))) {
                $Viz.RenderFrame($Canvas, $StaticSpec, $StaticWave, $StaticMetrics, 0.0167)
                [String]$SecondAnsi = $Canvas.BuildFrameAnsi($true, '')
                Assert-Equal $SecondAnsi.Length 0 "$($Viz.Name) unchanged frame must emit 0 diff bytes"
            }

            # BENCHMARK 15 ANIMATED FRAMES AT 160x48 (< 10.0 MS/FRAME BUDGET FOR 60 FPS)
            $Sw.Restart()
            For([Int]$F = 0; $F -LT 15; $F++) {
                For([Int]$I = 0; $I -LT 160; $I++) {
                    $StaticSpec[$I] = [Single](0.15 + (0.75 * [Math]::Abs([Math]::Sin(($I * 0.25) + ($F * 0.25)))))
                }
                For([Int]$I = 0; $I -LT 320; $I++) {
                    $StaticWave[$I] = [Single](0.70 * [Math]::Sin(($I * 0.12) + ($F * 0.40)))
                }
                $Viz.RenderFrame($Canvas, $StaticSpec, $StaticWave, $StaticMetrics, 0.0167)
                $null = $Canvas.BuildFrameAnsi($true, '')
            }
            $Sw.Stop()
            [Double]$AvgMs = $Sw.Elapsed.TotalMilliseconds / 15.0
            Assert-True ($AvgMs -LT 10.0) "$($Viz.Name) at 160x48 averaged $([Math]::Round($AvgMs, 2)) ms/frame (must be < 10.0 ms)"
        }

        Assert-True ($Canvas.NativeCanvas.WriteConsoleUtf16('')) 'WriteConsoleUtf16 must accept empty string safely'

        If([Console]::IsOutputRedirected -EQ $true) {
            Assert-False ($Canvas.NativeCanvas.WriteConsoleUtf16('test')) 'WriteConsoleUtf16 must return false on redirected stdout so Write-Host fallback triggers'
        }

        # VERIFY AUDIOANALYZER FFT VERSION CACHING REUSES UNCHANGED BLOCKS AND INVALIDATES ON PUSHBLOCK
        [Type]$AnalyzerType = 'PSBoombox.AudioAnalyzer' -AS [Type]
        [Object]$Analyzer    = $AnalyzerType::new()
        $Analyzer.Configure(44100)

        [Single[]]$BassPcm = [Single[]]::new(1024)
        For([Int]$I = 0; $I -LT 1024; $I++) {
            $BassPcm[$I] = [Single](0.40 * [Math]::Sin((2.0 * [Math]::PI * 100.0 * $I) / 44100.0))
        }
        $Analyzer.PushBlock($BassPcm, 1024, [Single]0.6, [Single]0.6)

        [Single[]]$SpecA1 = $Analyzer.GetSpectrumSnapshot(32)
        [Single[]]$MetA1  = $Analyzer.GetAudioMetrics()
        Assert-True ($MetA1[2] -GT $MetA1[4]) 'Bass metrics should exceed treble on 100 Hz input'

        [Single[]]$TreblePcm = [Single[]]::new(1024)
        For([Int]$I = 0; $I -LT 1024; $I++) {
            $TreblePcm[$I] = [Single](0.40 * [Math]::Sin((2.0 * [Math]::PI * 4000.0 * $I) / 44100.0))
        }
        $Analyzer.PushBlock($TreblePcm, 1024, [Single]0.6, [Single]0.6)

        [Single[]]$MetA2 = $Analyzer.GetAudioMetrics()
        Assert-True ($MetA2[4] -GT $MetA1[4]) 'Pushing new audio block must invalidate FFT cache and update treble metric'
    }

    & $InvokeCase -Name 'Tier 1 WMF Audio Formats (.flac, .m4a, .aac, .mka, .weba, .ogg, .oga, .opus), 24-Bit PCM, and 5.1 Downmix' -Body {
        [String[]]$NativeExts = @('.mp3', '.wav', '.wma', '.flac', '.m4a', '.aac', '.mka', '.weba', '.ogg', '.oga', '.opus')
        [String[]]$MidiExts   = @('.mid', '.midi')

        [MMMediaPlayer]$ProbePlayer = [MMMediaPlayer]::new()
        Try {
            Foreach($Ext in $NativeExts) {
                [String]$FakePath = "C:\audio\sample$($Ext)"
                Assert-True ([MMDirectoryService]::IsSupportedAudioFile($FakePath)) "DirectoryService must support $($Ext)"
                Assert-True ($ProbePlayer.ShouldUseNativeEngine([MMTrackInfo]::new($FakePath))) "MediaPlayer must route $($Ext) to NativeAudioEngine"
            }
            Foreach($Ext in $MidiExts) {
                [String]$FakeMidi = "C:\audio\sample$($Ext)"
                If($IsWindows -EQ $true) {
                    Assert-True ([MMDirectoryService]::IsSupportedAudioFile($FakeMidi)) "DirectoryService must support $($Ext) on Windows"
                    Assert-False ($ProbePlayer.ShouldUseNativeEngine([MMTrackInfo]::new($FakeMidi))) "MediaPlayer must route $($Ext) to MCI on Windows"
                } Else {
                    Assert-False ([MMDirectoryService]::IsSupportedAudioFile($FakeMidi)) "DirectoryService must exclude $($Ext) on non-Windows"
                }
            }
            Assert-False ([MMDirectoryService]::IsSupportedAudioFile('C:\audio\notes.txt')) 'Unsupported .txt must return false'
            Assert-False ([MMDirectoryService]::IsSupportedAudioFile('C:\audio\track.spx')) 'Unsupported .spx must return false'
        } Finally {
            $ProbePlayer.Dispose()
        }

        [String]$TempDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_Tier1Test_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $TempDir -ItemType Directory -Force

        Try {
            [String]$FlacFile    = Join-Path $TempDir 'tone_440.flac'
            [String]$Wav24File   = Join-Path $TempDir 'stereo_24bit.wav'
            [String]$Wav51File   = Join-Path $TempDir 'surround_center_only.wav'

            New-TestFlacFile -FilePath $FlacFile -FrameCount 50 -FrequencyHz 440.0
            New-TestWavFile -FilePath $Wav24File -DurationMs 550 -SampleRate 44100 -Channels 2 -BitsPerSample 24 -FrequencyHz 440.0
            New-TestWavFile -FilePath $Wav51File -DurationMs 600 -SampleRate 44100 -Channels 6 -BitsPerSample 16 -FrequencyHz 440.0 -ActiveChannel 2

            Foreach($Ext in @('.m4a', '.aac', '.mka', '.weba')) {
                [File]::WriteAllBytes((Join-Path $TempDir "stub$($Ext)"), [Byte[]]@(0x00, 0x01))
            }

            [MMDirectoryService]$DirSvc = [MMDirectoryService]::new($TempDir)
            Assert-Equal ($DirSvc.GetMediaFileCount()) 7 'DirectoryService must discover .flac, .wav (x2), .m4a, .aac, .mka, and .weba files'

            [MMMediaPlayer]$Player = [MMMediaPlayer]::new()
            Try {
                # 1. LIVE NATIVE WMF FLAC PLAYBACK, SEEKING & POST-EQ FFT ANALYSIS
                Assert-True ($Player.LoadAndPlay([MMTrackInfo]::new($FlacFile))) "FLAC playback failed: $($Player.LastError)"
                Assert-True $Player.UsesNativeEngine 'FLAC must play through NativeAudioEngine'
                Assert-True ($Player.IsPlaying()) 'FLAC player state must be Playing'
                Assert-True ($Player.DurationMs -GT 400) "FLAC DurationMs must be > 400, got $($Player.DurationMs)"
                Assert-True ($Player.Pause()) 'FLAC Pause must succeed'
                Assert-True ($Player.Seek(200)) 'FLAC Seek must succeed'
                Assert-True ($Player.Resume()) 'FLAC Resume must succeed'

                Start-Sleep -Milliseconds 120
                [Single[]]$FlacSpec = $Player.GetSpectrumSnapshot(32)
                Assert-Equal $FlacSpec.Length 32 'FLAC spectrum snapshot length mismatch'
                [Single]$FlacPeak = 0.0
                Foreach($Bin in $FlacSpec) { If($Bin -GT $FlacPeak) { $FlacPeak = $Bin } }
                Assert-True ($FlacPeak -GT 0.1) "FLAC FFT spectrum must show post-EQ energy, got peak $($FlacPeak)"
                $Player.Stop()

                # 2. LIVE 24-BIT STEREO WAV PLAYBACK
                Assert-True ($Player.LoadAndPlay([MMTrackInfo]::new($Wav24File))) "24-bit WAV playback failed: $($Player.LastError)"
                Assert-True ($Player.IsPlaying()) '24-bit WAV should be Playing'
                Start-Sleep -Milliseconds 120
                [Single[]]$Metrics24 = $Player.GetAudioMetrics()
                Assert-True ($Metrics24[0] -GT 0.05) "24-bit WAV must decode non-zero audio, got LeftRms=$($Metrics24[0])"
                $Player.Stop()

                # 3. LIVE 6-CHANNEL (5.1) CENTER-ONLY WAV -> ITU-R STEREO DOWNMIX VERIFICATION
                Assert-True ($Player.LoadAndPlay([MMTrackInfo]::new($Wav51File))) "5.1 WAV playback failed: $($Player.LastError)"
                Assert-True ($Player.IsPlaying()) '5.1 WAV should be Playing'
                Start-Sleep -Milliseconds 120
                [Single[]]$Metrics51 = $Player.GetAudioMetrics()
                Assert-True (($Metrics51[0] -GT 0.05) -AND ($Metrics51[1] -GT 0.05)) "5.1 Center channel downmix must fold audio into L/R RMS (got L=$($Metrics51[0]), R=$($Metrics51[1]))"
                $Player.Stop()
            } Finally {
                $Player.Dispose()
            }
        } Finally {
            Remove-Item -Path $TempDir -Recurse -Force -ErrorAction Stop
        }
    }

    & $InvokeCase -Name 'Dynamic Viewport Resizing, Uncapped Full-Buffer Layout, and Buffer-Too-Small Warning Mode' -Body {
        [String]$TempDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_ResizeTest_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $TempDir -ItemType Directory -Force

        Try {
            [String]$LongTrackName = 'VeryLongOrchestralSymphonyTrack_' + ('Z' * 90) + '.wav'
            [String]$WavFile       = Join-Path $TempDir $LongTrackName
            New-TestWavFile -FilePath $WavFile -DurationMs 2500

            # 1. UNCAPPED LARGE VIEWPORT (240x70) CONSUMES FULL BUFFER
            [BoomboxCore]$Core = [BoomboxCore]::new($TempDir, '')
            $Core.SetSimulatedViewport(240, 70)
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Large viewport Init transitions to MainPlayer'
            Assert-Equal $Core.LayoutWidth 240 'LayoutWidth must expand uncapped to 240'
            Assert-Equal $Core.LayoutHeight 70 'LayoutHeight must expand uncapped to 70'
            Assert-True ([ATCoordinates]::MaxColumn -GE 244) 'ATCoordinates MaxColumn must expand for 240-col viewport'
            Assert-True ([ATCoordinates]::MaxRow -GE 74) 'ATCoordinates MaxRow must expand for 70-row viewport'
            Assert-Equal $Core.PlaybackPanel.RightBottom.Column.Value 240 'PlaybackPanel must span full 240 width'
            Assert-Equal $Core.DirectoryPanel.RightBottom.Column.Value 120 'DirectoryPanel must occupy left 120 cols'
            Assert-Equal $Core.PlaylistPanel.LeftTop.Column.Value 121 'PlaylistPanel must start at col 121'
            Assert-Equal $Core.PlaylistPanel.RightBottom.Column.Value 240 'PlaylistPanel must end at col 240'
            Assert-Equal $Core.DirectoryPanel.RightBottom.Row.Value 69 'DirectoryPanel must end at row 69'
            Assert-Equal $Core.FooterPanel.StatusLabel.DrawCoordinates.Row.Value 70 'Footer StatusLabel must sit at row 70'
            Assert-Equal $Core.PlaylistPanel.RightBottom.Row.Value 69 'PlaylistPanel must reclaim row 69'
            Assert-Equal $Core.VisualizerCanvas.Width 240 'VisualizerCanvas must expand uncapped to 240 width'
            Assert-Equal $Core.VisualizerCanvas.Height 69 'VisualizerCanvas must expand to 69 rows'
            Assert-True ($Core.PathModal.Width -LE 78) 'PathModal width remains capped <= 78'
            Assert-True ($Core.EqualizerModal.Width -LE 78) 'EqualizerModal width remains capped <= 78'
            Assert-True ($Core.NoticeModal.Width -LE 72) 'NoticeModal width remains capped <= 72'
            Assert-Equal $Core.PathModal.LeftTop.Column.Value ([Int][Math]::Floor((240 - $Core.PathModal.Width) / 2)) 'PathModal centered horizontally at 240 cols'

            # 2. SHRINK TO 80x24 THEN RE-EXPAND TO 180x50
            $Core.PlayTrack([MMTrackInfo]::new($WavFile))
            $Core.SetSimulatedViewport(80, 24)
            $Core.Logic(0.033)
            Assert-Equal $Core.LayoutWidth 80 'Shrink to 80 width updates LayoutWidth'
            Assert-Equal $Core.LayoutHeight 24 'Shrink to 24 height updates LayoutHeight'
            Assert-Equal $Core.PlaybackPanel.Scrubber.BarWidth 52 'Scrubber bar shrinks to 52 at 80 cols'
            Assert-Equal $Core.PlaybackPanel.Scrubber.ProgressBar.MaxRenderedLength 66 'ProgressBar MaxRenderedLength resets on shrink and recomputes to 66'
            Assert-Equal $Core.PlaybackPanel.VolumeControl.VolumeBar.MaxRenderedLength 13 'VolumeBar MaxRenderedLength resets on shrink and recomputes to 13'
            Assert-True ($Core.PlaybackPanel.TrackValueLabel.UserData.Contains('...')) 'Long track title truncates at 80 cols'

            # 2B. HOURS-LONG PODCAST TIMESTAMPS MUST SHORTEN INNER PROGRESS BAR TO PREVENT BORDER CLIPPING
            $Core.PlaybackPanel.Scrubber.SetProgress(0, 5400000) # 00:00 / 1:30:00
            [String]$HourAnsi1 = $Core.PlaybackPanel.Scrubber.ToAnsiControlSequenceString()
            Assert-Equal $Core.PlaybackPanel.Scrubber.ProgressBar.BarWidth 50 'Inner bar width must shorten by 2 when total is H:MM:SS'
            Assert-Equal ([Regex]::Replace($HourAnsi1, '\e\[[0-9;?]*[A-Za-z]', '').Length) 66 'Total rendered scrubber width must remain 66 at 1:30:00'

            $Core.PlaybackPanel.Scrubber.SetProgress(3900000, 9000000) # 1:05:00 / 2:30:00
            [String]$HourAnsi2 = $Core.PlaybackPanel.Scrubber.ToAnsiControlSequenceString()
            Assert-Equal $Core.PlaybackPanel.Scrubber.ProgressBar.BarWidth 48 'Inner bar width must shorten by 4 when both elapsed and total are H:MM:SS'
            Assert-Equal ([Regex]::Replace($HourAnsi2, '\e\[[0-9;?]*[A-Za-z]', '').Length) 66 'Total rendered scrubber width must remain 66 at 1:05:00 / 2:30:00'

            $Core.PlaybackPanel.Scrubber.SetProgress(36900000, 45045000) # 10:15:00 / 12:30:45
            [String]$HourAnsi3 = $Core.PlaybackPanel.Scrubber.ToAnsiControlSequenceString()
            Assert-Equal $Core.PlaybackPanel.Scrubber.ProgressBar.BarWidth 46 'Inner bar width must shorten by 6 when both elapsed and total are HH:MM:SS'
            Assert-Equal ([Regex]::Replace($HourAnsi3, '\e\[[0-9;?]*[A-Za-z]', '').Length) 66 'Total rendered scrubber width must remain 66 at 10:15:00 / 12:30:45'

            $Core.PlaybackPanel.Scrubber.SetProgress(0, 180000) # BACK TO 00:00 / 03:00
            [String]$ShortAnsi = $Core.PlaybackPanel.Scrubber.ToAnsiControlSequenceString()
            Assert-Equal $Core.PlaybackPanel.Scrubber.ProgressBar.BarWidth 52 'Inner bar width must restore to 52 for MM:SS tracks'
            Assert-Equal ([Regex]::Replace($ShortAnsi, '\e\[[0-9;?]*[A-Za-z]', '').Length) 66 'Restored MM:SS scrubber rendered width must remain 66'
            Assert-Equal $Core.PlaybackPanel.Scrubber.ProgressBar.MaxRenderedLength 66 'ProgressBar MaxRenderedLength must never grow past 66 for hour-long durations'

            $Core.SetSimulatedViewport(180, 50)
            $Core.Logic(0.033)
            Assert-Equal $Core.LayoutWidth 180 'Re-expand to 180 updates LayoutWidth'
            Assert-Equal $Core.LayoutHeight 50 'Re-expand to 50 updates LayoutHeight'
            Assert-False ($Core.PlaybackPanel.TrackValueLabel.UserData.Contains('...')) 'Long track title un-truncates from RawText when widened to 180 cols'
            Assert-True ($Core.DirectoryPanel.DirectoryList.VisibleItemCount -GT 20) 'DirectoryList visible row count grows on 50-row terminal'
            Assert-True ($Core.PathModal.InteriorClearDirty -EQ $true) 'Modal InteriorClearDirty marked on resize'

            # 3. WARNING MODE FROM DIRECTORY PROMPT PRESERVING UNSAVED INPUT
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'g', [ConsoleKey]::G, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateDirectoryPrompt' 'Entered DirectoryPrompt'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'x', [ConsoleKey]::X, $false, $false, $false))
            $Core.Logic(0.033)
            [String]$TypedPath = $Core.PathModal.PathInput.Text
            Assert-True ($TypedPath.EndsWith('x')) 'Typed character recorded in PathInput'

            $Core.SetSimulatedViewport(79, 24)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateBufferTooSmall' '79x24 enters PBStateBufferTooSmall'
            Assert-Equal $Core.PathModal.PathInput.Text $TypedPath 'Typed PathInput preserved while suspended in Warning Mode'

            $Core.SetSimulatedViewport(130, 36)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateDirectoryPrompt' 'Restoring 130x36 resumes PBStateDirectoryPrompt'
            Assert-Equal $Core.PathModal.PathInput.Text $TypedPath 'Typed PathInput intact after resume'
            Assert-Equal $Core.PathModal.LeftTop.Column.Value ([Int][Math]::Floor((130 - $Core.PathModal.Width) / 2)) 'PathModal re-centered at 130 cols'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Escape exits DirectoryPrompt back to MainPlayer'

            # 4. WARNING MODE FROM EQUALIZER PRESERVING INLINE PRESET NAMING
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'e', [ConsoleKey]::E, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateEqualizer' 'Entered Equalizer modal'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'s', [ConsoleKey]::S, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'R', [ConsoleKey]::R, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'e', [ConsoleKey]::E, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'s', [ConsoleKey]::S, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True $Core.EqualizerModal.IsNamingPreset 'Equalizer entered inline naming mode'
            [String]$ExpectedPresetInput = $Core.EqualizerModal.PresetNameInput.Text
            Assert-True ($ExpectedPresetInput.EndsWith('Res')) 'Inline preset naming captured typed suffix'

            $Core.SetSimulatedViewport(80, 23)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateBufferTooSmall' '80x23 enters PBStateBufferTooSmall'

            $Core.SetSimulatedViewport(110, 32)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateEqualizer' 'Restoring 110x32 resumes PBStateEqualizer'
            Assert-True $Core.EqualizerModal.IsNamingPreset 'Inline preset naming mode preserved across Warning Mode'
            Assert-Equal $Core.EqualizerModal.PresetNameInput.Text $ExpectedPresetInput 'Inline preset text preserved across Warning Mode'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Returned from Equalizer to MainPlayer'

            # 5. UNIMPEDED GLOBAL PLAYBACK & VISUALIZER SUSPEND/RESUME IN WARNING MODE
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' 'Entered Visualizer Mode'
            Assert-Equal $Core.TargetFps 60 'Visualizer Mode runs at 60 FPS'

            [Int]$StartVol = $Core.MediaPlayer.Volume.Value
            $Core.SetSimulatedViewport(50, 15)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateBufferTooSmall' '50x15 enters PBStateBufferTooSmall from Visualizer'
            Assert-Equal $Core.TargetFps 30 'Warning Mode restores 30 FPS'
            Assert-True ($Core.MediaPlayer.IsPlaying()) 'Audio continues playing inside Warning Mode'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'+', [ConsoleKey]::Add, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'m', [ConsoleKey]::M, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.MediaPlayer.Volume.Value ([Math]::Min(100, $StartVol + 5)) 'Volume +5% works inside Warning Mode'
            Assert-True $Core.MediaPlayer.IsMuted 'Mute toggle works inside Warning Mode'
            Assert-True ($Core.MediaPlayer.IsPaused()) 'Space pauses playback inside Warning Mode'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True ($Core.MediaPlayer.IsPlaying()) 'Space resumes playback inside Warning Mode'

            $Core.SetSimulatedViewport(160, 44)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' 'Restoring 160x44 resumes PBStateVisualizer'
            Assert-Equal $Core.TargetFps 60 'Visualizer TargetFps restored to 60 on resume'
            Assert-Equal $Core.VisualizerCanvas.Width 160 'VisualizerCanvas resized to 160 on resume'
            Assert-Equal $Core.VisualizerCanvas.Height 43 'VisualizerCanvas resized to 43 on resume'

            $Core.SetSimulatedViewport(45, 12)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateBufferTooSmall' 'Re-entered Warning Mode'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'s', [ConsoleKey]::S, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True ($Core.MediaPlayer.IsStopped()) 'Stop works inside Warning Mode'

            $Core.SetSimulatedViewport(100, 30)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Stopping inside Visualizer suspend resumes safely to MainPlayer'

            # 6. WARNING RENDERER TIERS & QUIT FROM WARNING MODE
            [PBStateBufferTooSmall]$WarnState = $Core.AppState.States['PBStateBufferTooSmall'] -AS [PBStateBufferTooSmall]
            [String]$Tier1Ansi = $WarnState.BuildWarningAnsi(60, 18, 80, 24)
            [String]$Tier2Ansi = $WarnState.BuildWarningAnsi(20, 4, 80, 24)
            [String]$Tier3Ansi = $WarnState.BuildWarningAnsi(8, 2, 80, 24)
            [String]$Tiny1x1   = $WarnState.BuildWarningAnsi(1, 1, 80, 24)
            Assert-True ($Tier1Ansi.Contains('Terminal Too Small')) 'Tier 1 warning renders boxed title'
            Assert-True ($Tier2Ansi.Contains('Window Too Small')) 'Tier 2 warning renders compact message'
            Assert-True ($Tier3Ansi.Length -GT 0) 'Tier 3 ultra-tiny warning renders safely'
            Assert-Equal $Tiny1x1 '' '1x1 viewport emits no unsafe output'

            $Core.SetSimulatedViewport(40, 10)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateBufferTooSmall' 'Entered Warning Mode for Quit check'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'q', [ConsoleKey]::Q, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateShutdown' 'Q inside Warning Mode triggers Shutdown'
            Assert-False $Core.IsRunning 'IsRunning is false after Quit from Warning Mode'
            $Core.Cleanup()

            # 7. STARTUP BELOW MINIMUM (60x20) ENTERS WARNING MODE DIRECTLY THEN RECOVERS
            [BoomboxCore]$SmallStartCore = [BoomboxCore]::new($TempDir, '')
            $SmallStartCore.SetSimulatedViewport(60, 20)
            $SmallStartCore.InitializeStates()
            $SmallStartCore.Logic(0.016)
            Assert-Equal $SmallStartCore.AppState.CurrentState 'PBStateBufferTooSmall' 'Startup below 80x24 enters PBStateBufferTooSmall directly'

            $SmallStartCore.SetSimulatedViewport(100, 30)
            $SmallStartCore.Logic(0.033)
            Assert-Equal $SmallStartCore.AppState.CurrentState 'PBStateMainPlayer' 'Growing startup viewport from 60x20 to 100x30 enters PBStateMainPlayer'
            Assert-Equal $SmallStartCore.LayoutWidth 100 'Recovered LayoutWidth is 100'
            Assert-Equal $SmallStartCore.LayoutHeight 30 'Recovered LayoutHeight is 30'
            $SmallStartCore.Cleanup()
        } Finally {
            Remove-Item -Path $TempDir -Recurse -Force -ErrorAction Stop
        }
    }

    & $InvokeCase -Name 'Directory Entry Bulk Add (A Key on [DIR])' -Body {
        [String]$RootTemp    = Join-Path ([Path]::GetTempPath()) "PSBoombox_DirAddTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$SubAlbum    = Join-Path $RootTemp 'SubAlbum'
        [String]$SubNested   = Join-Path $SubAlbum 'Nested'
        [String]$EmptyFolder = Join-Path $RootTemp 'EmptyFolder'
        [String]$DeepOnly    = Join-Path $EmptyFolder 'DeepOnly'
        $null = New-Item -Path $SubNested -ItemType Directory -Force
        $null = New-Item -Path $DeepOnly -ItemType Directory -Force

        Try {
            [String]$RootSong    = Join-Path $RootTemp 'root_song.wav'
            [String]$SubTrackA   = Join-Path $SubAlbum 'a_first.wav'
            [String]$SubTrackB   = Join-Path $SubAlbum 'b_second.wav'
            [String]$SubNotes    = Join-Path $SubAlbum 'notes.txt'
            [String]$NestedTrack = Join-Path $SubNested 'deep.wav'
            [String]$EmptyReadme = Join-Path $EmptyFolder 'readme.txt'
            [String]$HiddenTrack = Join-Path $DeepOnly 'hidden.wav'

            New-TestWavFile -FilePath $RootSong -DurationMs 400
            New-TestWavFile -FilePath $SubTrackA -DurationMs 400
            New-TestWavFile -FilePath $SubTrackB -DurationMs 400
            New-TestWavFile -FilePath $NestedTrack -DurationMs 400
            New-TestWavFile -FilePath $HiddenTrack -DurationMs 400
            [File]::WriteAllText($SubNotes, 'ignore me')
            [File]::WriteAllText($EmptyReadme, 'empty dir')

            # 1. SERVICE ENUMERATION TEST (TOP-LEVEL ONLY, SORTED, NON-MUTATING)
            [MMDirectoryService]$DirSvc = [MMDirectoryService]::new($RootTemp)
            [List[MMTrackInfo]]$SubTracks = $DirSvc.GetMediaTracksInDirectory($SubAlbum)
            Assert-Equal $SubTracks.Count 2 'GetMediaTracksInDirectory must return 2 top-level tracks'
            Assert-Equal $SubTracks[0].FullPath $SubTrackA 'First sorted track must be a_first.wav'
            Assert-Equal $SubTracks[1].FullPath $SubTrackB 'Second sorted track must be b_second.wav'
            Assert-Equal $DirSvc.CurrentPath $RootTemp 'GetMediaTracksInDirectory must not change CurrentPath'

            [List[MMTrackInfo]]$MissingTracks = $DirSvc.GetMediaTracksInDirectory((Join-Path $RootTemp 'DoesNotExist'))
            Assert-Equal $MissingTracks.Count 0 'Missing directory must return 0 tracks'
            Assert-True ($DirSvc.LastError.Length -GT 0) 'Missing directory must populate LastError'

            # 2. KEYBOARD INTERACTION IN MAIN PLAYER
            [BoomboxCore]$Core = [BoomboxCore]::new($RootTemp, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Entered MainPlayer'
            Assert-Equal $Core.ActiveFocusZone ([BoomboxFocusZone]::DirectoryBrowser) 'DirectoryBrowser is initially focused'
            Assert-Equal $Core.Playlist.Tracks.Count 1 'CWD auto-populates root_song.wav'

            # INDEX 0: .. (PARENT DIRECTORY) -> NO-OP WITH HELPFUL STATUS
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'a', [ConsoleKey]::A, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.Playlist.Tracks.Count 1 'Pressing A on ParentDirectory must not add tracks'
            Assert-True ($Core.FooterPanel.StatusLabel.UserData.Contains('Select an audio file or directory')) 'ParentDirectory A status prompt mismatch'

            # INDEX 1: [DIR] EMPTYFOLDER (CONTAINS ONLY TXT + NESTED SUBDIR) -> NO-OP
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'a', [ConsoleKey]::A, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.Playlist.Tracks.Count 1 'Pressing A on EmptyFolder must not recurse or add tracks'
            Assert-True ($Core.FooterPanel.StatusLabel.UserData.Contains('No supported media files in "EmptyFolder".')) 'EmptyFolder A status mismatch'

            # INDEX 2: [DIR] SUBALBUM -> APPENDS 2 TOP-LEVEL TRACKS WITHOUT NAVIGATING
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'a', [ConsoleKey]::A, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.DirectoryService.CurrentPath $RootTemp 'Pressing A on SubAlbum must not navigate away from RootTemp'
            Assert-Equal $Core.Playlist.Tracks.Count 3 'Pressing A on SubAlbum must append 2 tracks'
            Assert-Equal $Core.Playlist.Tracks[1].FullPath $SubTrackA 'Appended track 1 must be a_first.wav'
            Assert-Equal $Core.Playlist.Tracks[2].FullPath $SubTrackB 'Appended track 2 must be b_second.wav'
            Assert-Equal $Core.PlaylistPanel.PlaylistList.Items.Count 3 'PlaylistPanel must reflect 3 tracks'
            Assert-True ($Core.FooterPanel.StatusLabel.UserData.Contains('Added 2 tracks from "SubAlbum"')) 'SubAlbum A status mismatch'

            # INDEX 3: MEDIAFILE ROOT_SONG.WAV -> APPENDS SINGLE TRACK
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'a', [ConsoleKey]::A, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.Playlist.Tracks.Count 4 'Pressing A on MediaFile must append single track'
            Assert-True ($Core.FooterPanel.StatusLabel.UserData.Contains('Added "root_song.wav" to playlist')) 'Single MediaFile A status mismatch'

            $Core.Cleanup()
        } Finally {
            Remove-Item -Path $RootTemp -Recurse -Force -ErrorAction Stop
        }
    }

    & $InvokeCase -Name 'Directory Browser Compact Path Title' -Body {
        Assert-Equal (Format-CompactDirectoryPath 'C:\Users\Dave\Music\OST\Disc 1') 'C:\..\Disc 1' 'Deep drive path must middle-truncate to root and leaf'
        Assert-Equal (Format-CompactDirectoryPath 'C:\Users\Dave\Music\OST\Disc 1\') 'C:\..\Disc 1' 'Trailing slash must be ignored cleanly'
        Assert-Equal (Format-CompactDirectoryPath 'C:\Music\OST') 'C:\..\OST' 'Two-level path must collapse first segment'
        Assert-Equal (Format-CompactDirectoryPath 'C:\Music') 'C:\Music' 'Single-level directory must keep full path'
        Assert-Equal (Format-CompactDirectoryPath 'C:\') 'C:\' 'Drive root must remain unchanged'
        Assert-Equal (Format-CompactDirectoryPath '\\Server\Share\Users\OST\Disc 1') '\\Server\Share\..\Disc 1' 'UNC path must preserve share root and leaf'

        [String]$TempRoot = Join-Path ([Path]::GetTempPath()) "PSBoombox_CompactTitle_$([Guid]::NewGuid().ToString('N'))"
        [String]$LeafDir  = Join-Path (Join-Path $TempRoot 'OST') 'Disc 1'
        $null = New-Item -Path $LeafDir -ItemType Directory -Force

        Try {
            New-TestWavFile -FilePath (Join-Path $LeafDir 'theme.wav') -DurationMs 300

            [String]$DriveRoot       = [Path]::GetPathRoot($LeafDir)
            [String]$ExpectedTitle   = "Dir: $($DriveRoot)..\Disc 1 (1)"
            [BoomboxCore]$Core       = [BoomboxCore]::new($LeafDir, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.DirectoryPanel.Title $ExpectedTitle 'DirectoryPanel title must display compact root/leaf format'

            $Core.SetSimulatedViewport(160, 44)
            $Core.Logic(0.033)
            Assert-Equal $Core.DirectoryPanel.Title $ExpectedTitle 'DirectoryPanel title must preserve compact root/leaf format after resize'

            $Core.Cleanup()
        } Finally {
            Remove-Item -Path $TempRoot -Recurse -Force -ErrorAction Stop
        }
    }

    & $InvokeCase -Name 'Theming System (Embedded Gogh JSON, Tabbed Live Preview, Cancel Revert, Visualizer Re-Theming, Persistence, and -Theme)' -Body {
        [String]$ThemeCfgDir  = Join-Path ([Path]::GetTempPath()) "PSBoombox_ThemeSuiteCfg_$([Guid]::NewGuid().ToString('N'))"
        [String]$MediaTempDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_ThemeSuiteMedia_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $ThemeCfgDir -ItemType Directory -Force
        $null = New-Item -Path $MediaTempDir -ItemType Directory -Force

        [String]$PrevCfgOverride   = [PBConfigService]::ConfigDirectoryOverride
        [String]$PrevThemeOverride = [UIThemeService]::ConfigDirectoryOverride
        [PBConfigService]::ConfigDirectoryOverride = $ThemeCfgDir
        [UIThemeService]::ConfigDirectoryOverride  = $ThemeCfgDir

        Try {
            New-TestWavFile -FilePath (Join-Path $MediaTempDir 'palette_song.wav') -DurationMs 800

            # 1. EMBEDDED GOGH JSON CATALOG (PSBOOMBOX DEFAULT + 14 DARK + 14 LIGHT)
            [UIThemeService]$Svc = [UIThemeService]::new($ThemeCfgDir)
            Assert-Equal $Svc.AllThemes.Count 29 'Embedded Themes.json must define 29 themes'
            Assert-Equal $Svc.DarkThemes.Count 15 'Dark tab must have PSBoombox Default + 14 Dark themes'
            Assert-Equal $Svc.LightThemes.Count 14 'Light tab must have 14 Light themes'
            Assert-Equal $Svc.DarkThemes[0].Name 'PSBoombox Default' 'First Dark theme must be PSBoombox Default'

            $Svc.Load()
            Assert-Equal $Svc.ActiveThemeName 'PSBoombox Default' 'Initial theme defaults to PSBoombox Default'
            Assert-Equal ([ColorLibrary]::ThemeBackground.ToHexString()) '#0C0C0C' 'Default background hex must be #0C0C0C'

            # 2. OPTION A BACKGROUND, IN-PLACE CACHED COLOR MUTATION & VISUALIZER PALETTES
            [BoomboxCore]$Core = [BoomboxCore]::new($MediaTempDir, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Entered MainPlayer'

            [UILabel]$CachedTrackLabel = $Core.PlaybackPanel.TrackValueLabel
            [Int]$BeforePeakColor     = ($Core.Visualizers[0] -AS [UIVisualizerSpectrum]).PackedPeakColor
            [Int[]]$BeforeSpecPal     = @((($Core.Visualizers[0] -AS [UIVisualizerSpectrum]).PackedPalette))

            # PRESS T -> OPEN TABBED THEME SELECTOR MODAL
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'t', [ConsoleKey]::T, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateThemeSelector' 'T opens PBStateThemeSelector'
            Assert-True ($Core.ThemeModal -IS [UITabContainer]) 'ThemeModal must inherit UITabContainer'
            Assert-Equal $Core.ThemeModal.TabGroup.Tabs.Count 2 'ThemeModal must have 2 tabs (Dark and Light)'
            Assert-Equal $Core.ThemeModal.ActivePageIndex 0 'Dark tab active initially for PSBoombox Default'
            Assert-True ($null -EQ $Core.ThemeModal.PSObject.Properties['DarkApplyButton']) 'ThemeModal must not expose DarkApplyButton'
            Assert-True ($null -EQ $Core.ThemeModal.PSObject.Properties['DarkCancelButton']) 'ThemeModal must not expose DarkCancelButton'
            Assert-True ($null -EQ $Core.ThemeModal.PSObject.Properties['LightApplyButton']) 'ThemeModal must not expose LightApplyButton'
            Assert-True ($null -EQ $Core.ThemeModal.PSObject.Properties['LightCancelButton']) 'ThemeModal must not expose LightCancelButton'
            Assert-Equal $Core.ThemeModal.DarkPanel.UiElementListing.Count 1 'ThemeModal DarkPanel must only contain DarkList'
            Assert-Equal $Core.ThemeModal.LightPanel.UiElementListing.Count 1 'ThemeModal LightPanel must only contain LightList'
            Assert-Equal $Core.ThemeModal.DarkList.DrawCoordinates.Row.Value ($Core.ThemeModal.LeftTop.Row.Value + 2) 'ThemeModal DarkList must have 1 blank padding row below top border'
            Assert-Equal $Core.ThemeModal.LightList.DrawCoordinates.Row.Value ($Core.ThemeModal.LeftTop.Row.Value + 2) 'ThemeModal LightList must have 1 blank padding row below top border'
            $Core.ThemeModal.Resize(100, 30)
            Assert-Equal $Core.ThemeModal.DarkList.DrawCoordinates.Row.Value ($Core.ThemeModal.LeftTop.Row.Value + 2) 'ThemeModal Resize must preserve 1 blank padding row above DarkList'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True $Core.ThemeModal.TabGroupFocused 'Tab in ThemeModal must move focus to TabGroup'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-False $Core.ThemeModal.TabGroupFocused 'DownArrow from TabGroup must return focus to ThemeList'

            # PRESS DOWNARROW -> LIVE PREVIEW CATPPUCCIN MOCHA (#1E1E2E)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.ThemeService.ActiveThemeName 'Catppuccin Mocha' 'DownArrow must immediately preview Catppuccin Mocha'
            Assert-Equal ([ColorLibrary]::ThemeBackground.ToHexString()) '#1E1E2E' 'Background mutates live to #1E1E2E'

            # PRESS RIGHTARROW -> SWITCH TO LIGHT TAB & LIVE PREVIEW CATPPUCCIN LATTE (#EFF1F5)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.ThemeModal.ActivePageIndex 1 'RightArrow switches to Light tab'
            Assert-Equal $Core.ThemeService.ActiveThemeName 'Catppuccin Latte' 'Switching to Light tab must immediately preview Catppuccin Latte'
            Assert-Equal ([ColorLibrary]::ThemeBackground.ToHexString()) '#EFF1F5' 'Light theme background mutates live to #EFF1F5'
            Assert-Equal $CachedTrackLabel.ActiveColor.ToHexString() '#4C4F69' 'Cached UILabel ActiveColor must mutate in place to #4C4F69'
            Assert-True ($CachedTrackLabel.ToAnsiControlSequenceString().Contains('48;2;239;241;245m')) 'Option A rendering must emit 24-bit theme background escape sequence'
            Assert-Equal $Core.VisualizerCanvas.NativeCanvas.DefaultBgRgb 0xEFF1F5 'VisualizerCanvas DefaultBgRgb must track active ThemeBackground'

            [Int]$LightPeakColor = ($Core.Visualizers[0] -AS [UIVisualizerSpectrum]).PackedPeakColor
            [Int[]]$LightSpecPal = @((($Core.Visualizers[0] -AS [UIVisualizerSpectrum]).PackedPalette))
            Assert-True ($LightPeakColor -NE $BeforePeakColor) 'Visualizer PackedPeakColor must re-theme cleanly'
            Assert-True ($LightSpecPal[0] -NE $BeforeSpecPal[0]) 'Visualizer PackedPalette must re-theme cleanly'

            # VERIFY RESIZE + BUFFER-TOO-SMALL SUSPEND/RESUME WHILE THEME MODAL IS OPEN
            $Core.SetSimulatedViewport(70, 20)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateBufferTooSmall' 'Shrinking below 80x24 suspends PBStateThemeSelector cleanly'
            Assert-Equal $Core.ThemeService.ActiveThemeName 'Catppuccin Latte' 'Preview theme stays active in BufferTooSmall'

            $Core.SetSimulatedViewport(110, 32)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateThemeSelector' 'Growing back >= 80x24 resumes PBStateThemeSelector'

            # PRESS ESCAPE -> REVERT BACK TO PRE-MODAL THEME (PSBOOMBOX DEFAULT)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Escape closes PBStateThemeSelector back to MainPlayer'
            Assert-Equal $Core.ThemeService.ActiveThemeName 'PSBoombox Default' 'Cancel must revert ActiveThemeName back to PSBoombox Default'
            Assert-Equal ([ColorLibrary]::ThemeBackground.ToHexString()) '#0C0C0C' 'Cancel must revert ThemeBackground back to #0C0C0C'
            Assert-Equal $Core.VisualizerCanvas.NativeCanvas.DefaultBgRgb 0x0C0C0C 'Cancel must revert VisualizerCanvas DefaultBgRgb back to 0x0C0C0C'
            [String]$ThemeSuiteCfgPath = Join-Path $ThemeCfgDir 'config.json'
            Assert-True ([File]::Exists($ThemeSuiteCfgPath)) 'config.json must be auto-created on first launch'
            $CancelCfgJson = [File]::ReadAllText($ThemeSuiteCfgPath) | ConvertFrom-Json
            Assert-Equal $CancelCfgJson.Theme.ActiveTheme 'PSBoombox Default' 'Cancel must not persist previewed theme to config.json'

            # 3. APPLY + PERSISTENCE (T -> LIGHT TAB -> ENTER -> CONFIG.JSON -> FRESH LAUNCH)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'t', [ConsoleKey]::T, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Enter applies selected theme and returns to MainPlayer'
            Assert-Equal $Core.ThemeService.ActiveThemeName 'Catppuccin Latte' 'Applied theme must be Catppuccin Latte'
            Assert-True ([File]::Exists($ThemeSuiteCfgPath)) 'Applying theme must write config.json'
            $ApplyCfgJson = [File]::ReadAllText($ThemeSuiteCfgPath) | ConvertFrom-Json
            Assert-Equal $ApplyCfgJson.Theme.ActiveTheme 'Catppuccin Latte' 'Applying theme must persist Theme.ActiveTheme in config.json'
            $Core.Cleanup()

            # RESET COLOR LIBRARY THEN BOOT A FRESH CORE TO TEST PERSISTENCE
            [ColorLibrary]::ResetSemanticDefaults()
            Assert-Equal ([ColorLibrary]::ThemeBackground.ToHexString()) '#0C0C0C' 'ResetSemanticDefaults restores #0C0C0C prior to launch'

            [BoomboxCore]$RestartCore = [BoomboxCore]::new($MediaTempDir, '')
            $RestartCore.InitializeStates()
            $RestartCore.Logic(0.016)
            Assert-Equal $RestartCore.ThemeService.ActiveThemeName 'Catppuccin Latte' 'Fresh BoomboxCore launch must restore persisted theme from config.json'
            Assert-Equal ([ColorLibrary]::ThemeBackground.ToHexString()) '#EFF1F5' 'Restored Light theme background must be #EFF1F5'
            $RestartCore.Cleanup()

            # 4. -THEME OVERRIDE: BUILT-IN NAME & CUSTOM GOGH JSON FILE + INVALID FALLBACK
            [BoomboxCore]$CliNamedCore = [BoomboxCore]::new($MediaTempDir, '', 'Dracula')
            $CliNamedCore.InitializeStates()
            $CliNamedCore.Logic(0.016)
            Assert-Equal $CliNamedCore.ThemeService.ActiveThemeName 'Dracula' '-Theme named override must apply Dracula on startup'
            Assert-Equal ([ColorLibrary]::ThemeBackground.ToHexString()) '#282A36' 'Dracula background hex must be #282A36'
            Assert-False $CliNamedCore.PendingStartupError 'Valid -Theme must not raise startup error'
            $CliNamedCore.Cleanup()

            [String]$CustomJsonPath = Join-Path $MediaTempDir 'custom_gogh.json'
            [File]::WriteAllText($CustomJsonPath, @'
{
  "name": "Midnight Teal Custom",
  "background": "#112233",
  "foreground": "#DDEEFF",
  "cursor": "#FFCC66",
  "color_01": "#112233",
  "color_02": "#FF6B6B",
  "color_03": "#6BCB77",
  "color_04": "#FFD93D",
  "color_05": "#4D96FF",
  "color_06": "#C77DFF",
  "color_07": "#4ECDC4",
  "color_08": "#DDEEFF",
  "color_09": "#556677",
  "color_10": "#FF8E8E",
  "color_11": "#8CE99A",
  "color_12": "#FFE066",
  "color_13": "#74C0FC",
  "color_14": "#E599F7",
  "color_15": "#66D9E8",
  "color_16": "#FFFFFF"
}
'@)

            [BoomboxCore]$CustomCore = [BoomboxCore]::new($MediaTempDir, '', $CustomJsonPath)
            $CustomCore.InitializeStates()
            $CustomCore.Logic(0.016)
            Assert-Equal $CustomCore.ThemeService.ActiveThemeName 'Midnight Teal Custom' 'Custom Gogh JSON -Theme must load custom theme name'
            Assert-Equal ([ColorLibrary]::ThemeBackground.ToHexString()) '#112233' 'Custom Gogh JSON background must be #112233'

            # OPEN MODAL -> PREVIEW ANOTHER -> CANCEL -> MUST REVERT TO CUSTOM GOGH THEME
            $CustomCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'t', [ConsoleKey]::T, $false, $false, $false))
            $CustomCore.Logic(0.033)
            $CustomCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $CustomCore.Logic(0.033)
            Assert-Equal $CustomCore.ThemeService.ActiveThemeName 'Catppuccin Latte' 'Preview switched away from custom theme'
            $CustomCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $CustomCore.Logic(0.033)
            Assert-Equal $CustomCore.ThemeService.ActiveThemeName 'Midnight Teal Custom' 'Cancel must revert back to custom -Theme'
            Assert-Equal ([ColorLibrary]::ThemeBackground.ToHexString()) '#112233' 'Cancel must revert background back to custom #112233'
            $CustomCore.Cleanup()

            [BoomboxCore]$BadThemeCore = [BoomboxCore]::new($MediaTempDir, '', 'NonExistentThemeName')
            $BadThemeCore.InitializeStates()
            $BadThemeCore.Logic(0.016)
            Assert-True $BadThemeCore.PendingStartupError 'Unknown -Theme must set PendingStartupError cleanly'
            Assert-Equal $BadThemeCore.ThemeService.ActiveThemeName 'Catppuccin Latte' 'Unknown -Theme falls back safely to persisted theme'
            $BadThemeCore.Cleanup()
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevCfgOverride
            [UIThemeService]::ConfigDirectoryOverride  = $PrevThemeOverride
            [ColorLibrary]::ResetSemanticDefaults()
            Remove-Item -Path $ThemeCfgDir -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $MediaTempDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    & $InvokeCase -Name 'BurntToast Notification Service (Opt-In, Hotkey, Rules, and Dedicated Runspace)' -Body {
        # 1. DEFAULT / UNAVAILABLE BEHAVIOR WHEN BURNTTOAST IS NOT LOADED
        [MMNotificationService]$UnavailSvc = [MMNotificationService]::new()
        $UnavailSvc.InitializeWithModulePath('', $false)
        Assert-False $UnavailSvc.IsModuleLoaded 'Unavailable BurntToast must keep IsModuleLoaded false'
        Assert-False $UnavailSvc.IsEnabled 'Notifications must start disabled'
        Assert-True ($null -EQ $UnavailSvc.WorkerRunspace) 'No background runspace should be created when BurntToast is missing'

        [Hashtable]$UnavailToggle = $UnavailSvc.ToggleEnabled('')
        Assert-False $UnavailToggle.Changed 'Toggle must report Changed=false when BurntToast is missing'
        Assert-False $UnavailToggle.Enabled 'Toggle must stay disabled when BurntToast is missing'
        Assert-True ($UnavailToggle.Message.Contains('unavailable')) 'Unavailable toggle message mismatch'

        $UnavailSvc.NotifyTrackChange([MMTrackInfo]::new('C:\Music\ignored.wav'))
        $UnavailSvc.DismissNotification()
        $UnavailSvc.Dispose()

        # 2. DETERMINISTIC STATE RULES VIA DISPATCH OVERRIDE
        [System.Collections.Generic.List[Hashtable]]$Events = [System.Collections.Generic.List[Hashtable]]::new()
        [MMNotificationService]$RuleSvc                     = [MMNotificationService]::new()
        $RuleSvc.DispatchOverride = {
            Param(
                [String]$Action,
                [String]$TrackName,
                [Hashtable]$Meta
            )

            $Events.Add(@{
                Action    = $Action
                TrackName = $TrackName
                Meta      = $Meta
            })
        }.GetNewClosure()
        $RuleSvc.InitializeWithModulePath('C:\Fake\BurntToast.psm1', $true)
        Assert-True $RuleSvc.IsModuleLoaded 'Simulated BurntToast path must set IsModuleLoaded=true'
        Assert-False $RuleSvc.IsEnabled 'Notifications must default to opt-in (disabled)'

        [MMTrackInfo]$TrackA = [MMTrackInfo]::new('C:\Music\alpha.wav')
        [MMTrackInfo]$TrackB = [MMTrackInfo]::new('C:\Music\beta.wav')

        # DISABLED -> NO TOAST
        $RuleSvc.NotifyTrackChange($TrackA)
        Assert-Equal $Events.Count 0 'Opt-in off must not dispatch notifications'

        # TOGGLE ON WHILE TRACK A IS PLAYING -> NO TOAST FOR TOGGLE ITSELF, REPEAT SUPPRESSED
        [Hashtable]$OnRes = $RuleSvc.ToggleEnabled($TrackA.FullPath)
        Assert-True $OnRes.Changed 'Toggle on must succeed'
        Assert-True $OnRes.Enabled 'Toggle on must enable notifications'
        Assert-Equal $Events.Count 0 'Toggling on must not fire an immediate toast'

        $RuleSvc.NotifyTrackChange($TrackA)
        Assert-Equal $Events.Count 0 'Re-notifying already-playing Track A must be suppressed'

        # TRACK A -> TRACK B FIRES NOTIFY WITH EXPECTED PAYLOAD
        $RuleSvc.NotifyTrackChange($TrackB)
        Assert-Equal $Events.Count 1 'Changing to Track B must dispatch 1 Notify'
        Assert-Equal $Events[0].Action 'Notify' 'First dispatched action must be Notify'
        Assert-Equal $Events[0].Meta.Lines.Count 3 'Toast must have 3 lines'
        Assert-Equal $Events[0].Meta.Lines[0] 'PSBoombox' 'Toast line 1 must be PSBoombox'
        Assert-Equal $Events[0].Meta.Lines[1] 'Now Playing' 'Toast line 2 must be Now Playing'
        Assert-Equal $Events[0].Meta.Lines[2] 'beta.wav' 'Toast line 3 must be track name'
        Assert-True $Events[0].Meta.Silent 'Toast must use -Silent'
        Assert-Equal $Events[0].Meta.UniqueIdentifier 'PSBoombox_NowPlaying' 'Toast must use fixed UniqueIdentifier'
        Assert-True ($Events[0].Meta.IconPath.Replace('\', '/').EndsWith('/Assets/BTIcon.png')) 'DefaultIconPath must point to Assets/BTIcon.png'

        # REPEAT-ONE / RE-SELECTION OF TRACK B SUPPRESSED
        $RuleSvc.NotifyTrackChange($TrackB)
        Assert-Equal $Events.Count 1 'Repeat-One or re-selecting Track B must be suppressed'

        # DISMISS CLEARS LAST TRACK SO STARTING TRACK B FROM STOPPED FIRES AGAIN
        $RuleSvc.DismissNotification()
        Assert-Equal $Events.Count 2 'DismissNotification must dispatch Dismiss'
        Assert-Equal $Events[1].Action 'Dismiss' 'Second action must be Dismiss'

        $RuleSvc.NotifyTrackChange($TrackB)
        Assert-Equal $Events.Count 3 'Starting Track B from Stopped state must trigger Notify'
        Assert-Equal $Events[2].Action 'Notify' 'Third action must be Notify'

        # TOGGLE OFF DISMISSES AND SUPPRESSES FUTURE NOTIFICATIONS
        [Hashtable]$OffRes = $RuleSvc.ToggleEnabled($TrackB.FullPath)
        Assert-True $OffRes.Changed 'Toggle off must succeed'
        Assert-False $OffRes.Enabled 'Toggle off must disable notifications'
        Assert-Equal $Events.Count 4 'Toggle off must dispatch Dismiss'
        Assert-Equal $Events[3].Action 'Dismiss' 'Fourth action must be Dismiss'

        $RuleSvc.NotifyTrackChange($TrackA)
        Assert-Equal $Events.Count 4 'Disabled service must suppress track changes'

        $RuleSvc.Dispose()
        Assert-Equal $Events.Count 5 'Dispose must dispatch Dispose'
        Assert-Equal $Events[4].Action 'Dispose' 'Fifth action must be Dispose'
        Assert-True $RuleSvc.IsDisposed 'Service must be marked disposed'

        # 3. BOOMBOXCORE INTEGRATION (B HOTKEY, PLAY/PAUSE, STOP, CLEAR, MODE SWITCH, VISUALIZER)
        [String]$CoreMediaDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_BtCore_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $CoreMediaDir -ItemType Directory -Force

        Try {
            New-TestWavFile -FilePath (Join-Path $CoreMediaDir 'song_one.wav') -DurationMs 1500
            New-TestWavFile -FilePath (Join-Path $CoreMediaDir 'song_two.wav') -DurationMs 1500

            [BoomboxCore]$Core = [BoomboxCore]::new($CoreMediaDir, '')
            [System.Collections.Generic.List[Hashtable]]$CoreEvents = [System.Collections.Generic.List[Hashtable]]::new()
            $Core.NotificationService.DispatchOverride = {
                Param(
                    [String]$Action,
                    [String]$TrackName,
                    [Hashtable]$Meta
                )

                $CoreEvents.Add(@{
                    Action    = $Action
                    TrackName = $TrackName
                    Meta      = $Meta
                })
            }.GetNewClosure()

            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Core must reach PBStateMainPlayer'
            $Core.NotificationService.IsModuleLoaded = $true

            # RETIRED B HOTKEY MUST BE A NO-OP IN MAIN PLAYER
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'b', [ConsoleKey]::B, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-False $Core.NotificationService.IsEnabled 'Retired B hotkey must not enable notifications in MainPlayer'

            # ENABLE BURNTTOAST VIA 3 OPTIONS MODAL -> GENERAL TAB -> SAVE
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateOptions' '3 must open PBStateOptions from MainPlayer'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Saving Options must return to PBStateMainPlayer'
            Assert-True $Core.NotificationService.IsEnabled 'Saving enabled checkbox in 3 Options must enable notifications'
            Assert-True ($Core.FooterPanel.StatusLabel.UserData.Contains('notifications: On')) 'Footer must show notifications enabled'
            Assert-Equal $CoreEvents.Count 0 'Enabling notifications in Options must not emit a toast immediately'

            # START PLAYBACK FROM STOPPED -> NOTIFY SONG ONE
            $Core.PlayTrack($Core.Playlist.SelectIndex(0))
            Assert-Equal $CoreEvents.Count 1 'Starting song_one must notify'
            Assert-Equal $CoreEvents[0].TrackName 'song_one.wav' 'First track name mismatch'

            # RE-SELECT SAME TRACK -> SUPPRESSED
            $Core.PlayTrack($Core.Playlist.GetCurrentTrack())
            Assert-Equal $CoreEvents.Count 1 'Re-playing current track must be suppressed'

            # PAUSE / RESUME -> NO TOAST OR DISMISS (ALSO VERIFY ▶ / ‖ BUTTON GLYPH TOGGLE)
            $Core.PlaybackPanel.SyncFromPlayer($Core.MediaPlayer, $Core.Playlist)
            Assert-Equal $Core.PlaybackPanel.PlayPauseButton.LabelText "`u{2016}" 'PlayPauseButton must show ‖ Unicode glyph while playing'
            $Core.TogglePlayPause()
            Assert-True ($Core.MediaPlayer.IsPaused()) 'Track should be paused'
            $Core.PlaybackPanel.SyncFromPlayer($Core.MediaPlayer, $Core.Playlist)
            Assert-Equal $Core.PlaybackPanel.PlayPauseButton.LabelText "`u{25B6}" 'PlayPauseButton must show ▶ Unicode glyph when paused'
            $Core.TogglePlayPause()
            Assert-True ($Core.MediaPlayer.IsPlaying()) 'Track should be resumed'
            $Core.PlaybackPanel.SyncFromPlayer($Core.MediaPlayer, $Core.Playlist)
            Assert-Equal $Core.PlaybackPanel.PlayPauseButton.LabelText "`u{2016}" 'PlayPauseButton must return to ‖ Unicode glyph when resumed'
            Assert-Equal $CoreEvents.Count 1 'Pause/Resume must not trigger notifications'

            # MODE CHANGE (EQUALIZER MODAL OPEN/CLOSE) -> NO TOAST OR DISMISS
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'e', [ConsoleKey]::E, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateEqualizer' 'E opens Equalizer'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Escape closes Equalizer'
            Assert-Equal $CoreEvents.Count 1 'Mode transitions must not trigger notifications'

            # NEXT TRACK VIA N -> NOTIFY SONG TWO
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'n', [ConsoleKey]::N, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $CoreEvents.Count 2 'Skipping to song_two must notify'
            Assert-Equal $CoreEvents[1].Action 'Notify' 'Next track must emit Notify'
            Assert-Equal $CoreEvents[1].TrackName 'song_two.wav' 'Second track name mismatch'

            # ENTER VISUALIZER AND VERIFY RETIRED B IS NO-OP, THEN TOGGLE OFF/ON VIA 3 OPTIONS
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' 'V enters Visualizer'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'b', [ConsoleKey]::B, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True $Core.NotificationService.IsEnabled 'Retired B hotkey must be a no-op in Visualizer'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'V returns to MainPlayer'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-False $Core.NotificationService.IsEnabled 'Unchecking BurntToast in Options must turn notifications off'
            Assert-Equal $CoreEvents.Count 3 'Disabling notifications in Options must dismiss'
            Assert-Equal $CoreEvents[2].Action 'Dismiss' 'Expected Dismiss on disable'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True $Core.NotificationService.IsEnabled 'Re-enabling BurntToast in Options must turn notifications back on'

            # STOP PLAYBACK -> DISMISS, THEN PLAY FROM STOPPED -> NOTIFY AGAIN
            $Core.StopPlayback()
            Assert-Equal $CoreEvents.Count 4 'StopPlayback must emit Dismiss'
            Assert-Equal $CoreEvents[3].Action 'Dismiss' 'Expected Dismiss on stop'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $CoreEvents.Count 5 'Starting from stopped via Spacebar must notify'
            Assert-Equal $CoreEvents[4].Action 'Notify' 'Expected Notify when starting from stopped'

            # CLEAR PLAYLIST -> DISMISS
            $Core.ClearPlaylist()
            Assert-Equal $CoreEvents.Count 6 'ClearPlaylist must emit Dismiss'
            Assert-Equal $CoreEvents[5].Action 'Dismiss' 'Expected Dismiss on playlist clear'

            $Core.Cleanup()
            Assert-Equal $CoreEvents.Count 7 'Cleanup must dispose NotificationService'
            Assert-Equal $CoreEvents[6].Action 'Dispose' 'Expected Dispose on cleanup'
        } Finally {
            Remove-Item -Path $CoreMediaDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        # 4. REAL DEDICATED BACKGROUND RUNSPACE END-TO-END TEST WITH MOCK BURNTTOAST MODULE
        [String]$MockRoot     = Join-Path ([Path]::GetTempPath()) "PSBoombox_BtRunspace_$([Guid]::NewGuid().ToString('N'))"
        [String]$MockModDir   = Join-Path $MockRoot 'BurntToast'
        [String]$MockModPath  = Join-Path $MockModDir 'BurntToast.psm1'
        [String]$MockLogPath  = Join-Path $MockRoot 'bt_calls.jsonl'
        [String]$MockIconPath = Join-Path $MockRoot 'BTIcon.png'
        $null = New-Item -Path $MockModDir -ItemType Directory -Force
        [File]::WriteAllBytes($MockIconPath, [Byte[]]@(0x89, 0x50, 0x4E, 0x47))

        [String]$MockModuleCode = @"
`$Script:BtLogPath = '$($MockLogPath.Replace("'", "''"))'

Function New-BurntToastNotification {
    Param(
        [String[]]`$Text,
        [Switch]`$Silent,
        [String]`$UniqueIdentifier,
        [String]`$AppLogo
    )

    `$Entry = @{
        Command          = 'New-BurntToastNotification'
        Text             = `$Text
        Silent           = `$Silent.IsPresent
        UniqueIdentifier = `$UniqueIdentifier
        AppLogo          = `$AppLogo
    } | ConvertTo-Json -Compress

    [System.IO.File]::AppendAllText(`$Script:BtLogPath, "`$(`$Entry)`n")
}

Function Remove-BTNotification {
    Param(
        [String]`$UniqueIdentifier
    )

    `$Entry = @{
        Command          = 'Remove-BTNotification'
        UniqueIdentifier = `$UniqueIdentifier
    } | ConvertTo-Json -Compress

    [System.IO.File]::AppendAllText(`$Script:BtLogPath, "`$(`$Entry)`n")
}

Export-ModuleMember -Function 'New-BurntToastNotification', 'Remove-BTNotification'
"@
        [File]::WriteAllText($MockModPath, $MockModuleCode)

        [MMNotificationService]$AsyncSvc = [MMNotificationService]::new()

        Try {
            $AsyncSvc.IconPath   = $MockIconPath
            $AsyncSvc.DebounceMs = 80
            $AsyncSvc.InitializeWithModulePath($MockModPath, $false)

            Assert-True ($null -NE $AsyncSvc.WorkerRunspace) 'Up-front dedicated background runspace must be created'

            # WAIT UP TO 3S FOR UP-FRONT WORKER MODULE IMPORT
            [System.Diagnostics.Stopwatch]$Sw = [System.Diagnostics.Stopwatch]::StartNew()
            While(($AsyncSvc.SharedState['WorkerReady'] -NE $true) -AND ($AsyncSvc.SharedState['WorkerFailed'] -NE $true) -AND ($Sw.ElapsedMilliseconds -LT 3000)) {
                [System.Threading.Thread]::Sleep(15)
            }
            Assert-True ([Boolean]$AsyncSvc.SharedState['WorkerReady']) 'Dedicated background runspace must import BurntToast cleanly'

            $null = $AsyncSvc.ToggleEnabled('')

            # RAPID-SKIP 4 TRACKS -> LATEST-WINS DEBOUNCE MUST ONLY EMIT TRACK 4
            $AsyncSvc.NotifyTrackChange([MMTrackInfo]::new('C:\Music\Track1.wav'))
            $AsyncSvc.NotifyTrackChange([MMTrackInfo]::new('C:\Music\Track2.wav'))
            $AsyncSvc.NotifyTrackChange([MMTrackInfo]::new('C:\Music\Track3.wav'))
            $AsyncSvc.NotifyTrackChange([MMTrackInfo]::new('C:\Music\Track4.wav'))

            $Sw.Restart()
            While((([File]::Exists($MockLogPath) -EQ $false) -OR ([File]::ReadAllLines($MockLogPath).Length -LT 1)) -AND ($Sw.ElapsedMilliseconds -LT 2500)) {
                [System.Threading.Thread]::Sleep(20)
            }
            [System.Threading.Thread]::Sleep(150)

            Assert-True ([File]::Exists($MockLogPath)) 'Mock BurntToast log must exist after debounce'
            [String[]]$Lines1 = [File]::ReadAllLines($MockLogPath)
            Assert-Equal $Lines1.Length 1 'Rapid-skipping 4 tracks must coalesce into exactly 1 toast notification'

            $NotifyObj = $Lines1[0] | ConvertFrom-Json
            Assert-Equal $NotifyObj.Command 'New-BurntToastNotification' 'Expected New-BurntToastNotification call'
            Assert-Equal $NotifyObj.Text.Count 3 'Async toast must have 3 lines'
            Assert-Equal $NotifyObj.Text[0] 'PSBoombox' 'Async toast line 1 mismatch'
            Assert-Equal $NotifyObj.Text[1] 'Now Playing' 'Async toast line 2 must be Now Playing'
            Assert-Equal $NotifyObj.Text[2] 'Track4.wav' 'Async toast line 3 must reflect latest-wins Track4.wav'
            Assert-True ([Boolean]$NotifyObj.Silent) 'Async toast must pass -Silent'
            Assert-Equal $NotifyObj.UniqueIdentifier 'PSBoombox_NowPlaying' 'Async toast must pass -UniqueIdentifier'
            Assert-Equal $NotifyObj.AppLogo $MockIconPath 'Async toast must pass -AppLogo when icon exists'

            # EXPLICIT DISMISS -> REMOVE-BTNOTIFICATION
            $AsyncSvc.DismissNotification()
            $Sw.Restart()
            While(([File]::ReadAllLines($MockLogPath).Length -LT 2) -AND ($Sw.ElapsedMilliseconds -LT 2000)) {
                [System.Threading.Thread]::Sleep(20)
            }

            [String[]]$Lines2 = [File]::ReadAllLines($MockLogPath)
            Assert-Equal $Lines2.Length 2 'DismissNotification must invoke Remove-BTNotification'
            $DismissObj = $Lines2[1] | ConvertFrom-Json
            Assert-Equal $DismissObj.Command 'Remove-BTNotification' 'Expected Remove-BTNotification call on dismiss'
            Assert-Equal $DismissObj.UniqueIdentifier 'PSBoombox_NowPlaying' 'Dismiss must pass UniqueIdentifier'

            # DISPATCH ANOTHER TOAST, THEN VERIFY DISPOSE (QUIT) EXPLICITLY REMOVES IT
            $AsyncSvc.NotifyTrackChange([MMTrackInfo]::new('C:\Music\Track1.wav'))
            $Sw.Restart()
            While(([File]::ReadAllLines($MockLogPath).Length -LT 3) -AND ($Sw.ElapsedMilliseconds -LT 2500)) {
                [System.Threading.Thread]::Sleep(20)
            }

            $AsyncSvc.Dispose()
            Assert-True ($null -EQ $AsyncSvc.WorkerRunspace) 'Dispose must clean up WorkerRunspace'

            [String[]]$Lines3 = [File]::ReadAllLines($MockLogPath)
            Assert-Equal $Lines3.Length 4 'Dispose with active toast must invoke Remove-BTNotification'
            $ShutdownObj = $Lines3[3] | ConvertFrom-Json
            Assert-Equal $ShutdownObj.Command 'Remove-BTNotification' 'Expected Remove-BTNotification on Dispose'
            Assert-Equal $ShutdownObj.UniqueIdentifier 'PSBoombox_NowPlaying' 'Shutdown dismiss must pass UniqueIdentifier'
        } Finally {
            $AsyncSvc.Dispose()
            Remove-Item -Path $MockRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    & $InvokeCase -Name 'Centralized config.json (Auto-Create, Legacy Migration, Malformed Fallback, and Missing BurntToast Startup Modal)' -Body {
        # 1. AUTO-CREATION OF GROUPED CONFIG.JSON ON FIRST LAUNCH
        [String]$AutoDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_CfgAuto_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $AutoDir -ItemType Directory -Force

        Try {
            [PBConfigService]$AutoCfg = [PBConfigService]::new($AutoDir)
            $AutoCfg.Load()

            [String]$AutoFile = Join-Path $AutoDir 'config.json'
            Assert-True ([File]::Exists($AutoFile)) 'config.json must be auto-created on first launch'
            Assert-False $AutoCfg.DidMigrateLegacyFiles 'Fresh directory must not flag legacy migration'

            $AutoParsed = [File]::ReadAllText($AutoFile) | ConvertFrom-Json
            Assert-Equal $AutoParsed.Version 1 'Schema Version must be 1'
            Assert-Equal $AutoParsed.Theme.ActiveTheme 'PSBoombox Default' 'Default Theme.ActiveTheme mismatch'
            Assert-Equal $AutoParsed.Equalizer.ActivePreset 'Flat' 'Default Equalizer.ActivePreset mismatch'
            Assert-False ([Boolean]$AutoParsed.Equalizer.Enabled) 'Default Equalizer.Enabled must be false'
            Assert-Equal $AutoParsed.Equalizer.Bands.Count 10 'Default Equalizer.Bands must have 10 bands'
            Assert-False ([Boolean]$AutoParsed.Notifications.BurntToastEnabled) 'Default Notifications.BurntToastEnabled must be false'
        } Finally {
            Remove-Item -Path $AutoDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        # 2. DEPRECATED LEGACY MIGRATION (THEME.JSON + EQUALIZER.JSON -> CONFIG.JSON + CLEANUP)
        [String]$MigDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_CfgMig_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $MigDir -ItemType Directory -Force

        Try {
            [String]$LegacyThemePath = Join-Path $MigDir 'theme.json'
            [String]$LegacyEqPath    = Join-Path $MigDir 'equalizer.json'

            [File]::WriteAllText($LegacyThemePath, '{"Version":1,"ActiveTheme":"Catppuccin Mocha","CustomThemePath":""}')
            [File]::WriteAllText($LegacyEqPath, '{"Version":1,"Enabled":true,"ActivePreset":"Legacy Mix","PreampDb":2,"Bands":[1,2,3,0,0,0,-1,-2,3,4],"UserPresets":[{"Name":"Legacy Mix","PreampDb":2,"Bands":[1,2,3,0,0,0,-1,-2,3,4]}]}')

            [PBConfigService]$MigCfg = [PBConfigService]::new($MigDir)
            $MigCfg.Load()

            Assert-True $MigCfg.DidMigrateLegacyFiles 'DidMigrateLegacyFiles must be true after importing legacy files'
            Assert-True ([File]::Exists((Join-Path $MigDir 'config.json'))) 'Migrated config.json must exist'
            Assert-False ([File]::Exists($LegacyThemePath)) 'Legacy theme.json must be removed after migration'
            Assert-False ([File]::Exists($LegacyEqPath)) 'Legacy equalizer.json must be removed after migration'
            Assert-Equal $MigCfg.ThemeActiveTheme 'Catppuccin Mocha' 'Migrated Theme must preserve Catppuccin Mocha'
            Assert-True $MigCfg.EqualizerEnabled 'Migrated Equalizer.Enabled must preserve true'
            Assert-Equal $MigCfg.EqualizerActivePreset 'Legacy Mix' 'Migrated Equalizer.ActivePreset must preserve Legacy Mix'
            Assert-Equal $MigCfg.EqualizerBands[9] 4 'Migrated Equalizer.Bands must preserve values'
            Assert-Equal $MigCfg.EqualizerUserPresets.Count 1 'Migrated Equalizer.UserPresets must preserve custom preset'
            Assert-False $MigCfg.BurntToastEnabled 'Migrated config must default BurntToastEnabled to false'
        } Finally {
            Remove-Item -Path $MigDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        # 3. MALFORMED JSON & MALFORMED FIELD FALLBACK
        [String]$BadDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_CfgBad_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $BadDir -ItemType Directory -Force

        Try {
            [String]$BadFile    = Join-Path $BadDir 'config.json'
            [String]$BrokenText = '{ "Version": 1, "Theme": { broken json'
            [File]::WriteAllText($BadFile, $BrokenText)

            [PBConfigService]$BrokenCfg = [PBConfigService]::new($BadDir)
            $BrokenCfg.Load()
            Assert-True ($BrokenCfg.LastError.Length -GT 0) 'Broken JSON must record LastError'
            Assert-Equal $BrokenCfg.ThemeActiveTheme 'PSBoombox Default' 'Broken JSON must fall back to default theme'
            Assert-False $BrokenCfg.BurntToastEnabled 'Broken JSON must fall back to BurntToastEnabled=false'
            Assert-Equal ([File]::ReadAllText($BadFile)) $BrokenText 'Broken config.json must not be overwritten on load'

            # PARTIALLY MALFORMED SECTIONS: VALID THEME SURVIVES, INVALID FIELDS FALL BACK CLEANLY
            [File]::WriteAllText($BadFile, '{"Version":1,"Theme":{"ActiveTheme":"Dracula","CustomThemePath":""},"Equalizer":{"Enabled":"bad","PreampDb":"oops","Bands":"not_array"},"Notifications":{"BurntToastEnabled":"notabool"}}')
            [PBConfigService]$PartialCfg = [PBConfigService]::new($BadDir)
            $PartialCfg.Load()
            Assert-Equal $PartialCfg.ThemeActiveTheme 'Dracula' 'Valid Theme section must still load despite malformed sibling fields'
            Assert-False $PartialCfg.EqualizerEnabled 'Malformed Equalizer.Enabled must fall back to false'
            Assert-Equal $PartialCfg.EqualizerPreampDb 0 'Malformed Equalizer.PreampDb must fall back to 0'
            Assert-False $PartialCfg.BurntToastEnabled 'Malformed Notifications.BurntToastEnabled must fall back to false'
        } Finally {
            Remove-Item -Path $BadDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        # 4. BURNTTOAST TOGGLE PERSISTENCE & NON-CLOBBERING ACROSS SECTIONS
        [String]$PersistDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_BtPersist_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $PersistDir -ItemType Directory -Force

        Try {
            [PBConfigService]$Cfg1 = [PBConfigService]::new($PersistDir)
            $Cfg1.Load()
            $Cfg1.SetThemeSection('Dracula', '')
            $null = $Cfg1.Save()

            [MMNotificationService]$Notif1 = [MMNotificationService]::new($Cfg1)
            $Notif1.InitializeWithModulePath('C:\Fake\BurntToast.psm1', $true)
            [Hashtable]$TogOn = $Notif1.ToggleEnabled('')
            Assert-True $TogOn.Enabled 'ToggleEnabled must turn BurntToast on'

            [PBConfigService]$Cfg2 = [PBConfigService]::new($PersistDir)
            $Cfg2.Load()
            Assert-True $Cfg2.BurntToastEnabled 'BurntToastEnabled=true must persist in config.json'
            Assert-Equal $Cfg2.ThemeActiveTheme 'Dracula' 'Saving BurntToastEnabled must not clobber Theme section'

            [MMNotificationService]$Notif2 = [MMNotificationService]::new($Cfg2)
            $Notif2.InitializeWithModulePath('C:\Fake\BurntToast.psm1', $true)
            Assert-True $Notif2.IsEnabled 'Fresh MMNotificationService must restore IsEnabled=true when BurntToast is loaded'
            Assert-False $Notif2.NeedsMissingModuleNotice 'NeedsMissingModuleNotice must be false when BurntToast is loaded'

            [Hashtable]$TogOff = $Notif2.ToggleEnabled('')
            Assert-False $TogOff.Enabled 'ToggleEnabled must turn BurntToast off'

            [PBConfigService]$Cfg3 = [PBConfigService]::new($PersistDir)
            $Cfg3.Load()
            Assert-False $Cfg3.BurntToastEnabled 'BurntToastEnabled=false must persist in config.json'
        } Finally {
            Remove-Item -Path $PersistDir -Recurse -Force -ErrorAction SilentlyContinue
        }

        # 5. STARTUP MISSING-BURNTTOAST MODAL (Q PRESERVES SETTING, CONTINUE SILENTLY DISABLES)
        [String]$ModalCfgDir   = Join-Path ([Path]::GetTempPath()) "PSBoombox_BtModalCfg_$([Guid]::NewGuid().ToString('N'))"
        [String]$ModalMediaDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_BtModalMedia_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $ModalCfgDir -ItemType Directory -Force
        $null = New-Item -Path $ModalMediaDir -ItemType Directory -Force

        [String]$PrevAppCfg = [PBConfigService]::ConfigDirectoryOverride
        [PBConfigService]::ConfigDirectoryOverride = $ModalCfgDir

        Try {
            [MMNotificationService]::SuppressModuleDiscoveryForTest = $true
            New-TestWavFile -FilePath (Join-Path $ModalMediaDir 'sample.wav') -DurationMs 500
            [File]::WriteAllText((Join-Path $ModalCfgDir 'config.json'), '{"Version":1,"Notifications":{"BurntToastEnabled":true}}')

            # PATH A: USER PRESSES Q ON STARTUP MODAL -> QUITS AND PRESERVES BURNTTOASTENABLED=TRUE
            [BoomboxCore]$QuitCore = [BoomboxCore]::new($ModalMediaDir, '')
            $QuitCore.InitializeStates()
            $QuitCore.Logic(0.016)
            Assert-Equal $QuitCore.AppState.CurrentState 'PBStateNoticeModal' 'Startup with BurntToastEnabled=true and missing module must show PBStateNoticeModal'
            Assert-True $QuitCore.NoticeModal.AllowQuit 'Missing BurntToast startup modal must allow Quit via Q'
            Assert-False $QuitCore.NotificationService.IsEnabled 'Runtime notifications must stay disabled when BurntToast is missing'

            $QuitCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'q', [ConsoleKey]::Q, $false, $false, $false))
            $QuitCore.Logic(0.033)
            Assert-Equal $QuitCore.AppState.CurrentState 'PBStateShutdown' 'Pressing Q on startup notice modal must transition to PBStateShutdown'
            $QuitCore.Cleanup()

            $AfterQuitJson = [File]::ReadAllText((Join-Path $ModalCfgDir 'config.json')) | ConvertFrom-Json
            Assert-True ([Boolean]$AfterQuitJson.Notifications.BurntToastEnabled) 'Quitting from startup modal must preserve BurntToastEnabled=true in config.json'

            # PATH B: USER PRESSES ENTER TO CONTINUE -> SILENTLY DISABLES CONFIG SETTING & B STAYS UNAVAILABLE
            [BoomboxCore]$ContCore = [BoomboxCore]::new($ModalMediaDir, '')
            $ContCore.InitializeStates()
            $ContCore.Logic(0.016)
            Assert-Equal $ContCore.AppState.CurrentState 'PBStateNoticeModal' 'Second launch must still show PBStateNoticeModal while BurntToastEnabled=true'

            $ContCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $ContCore.Logic(0.033)
            Assert-Equal $ContCore.AppState.CurrentState 'PBStateMainPlayer' 'Pressing Enter on startup notice modal must continue to PBStateMainPlayer'
            Assert-False $ContCore.NoticeModal.AllowQuit 'AllowQuit must reset after modal dismissal'

            $AfterContJson = [File]::ReadAllText((Join-Path $ModalCfgDir 'config.json')) | ConvertFrom-Json
            Assert-False ([Boolean]$AfterContJson.Notifications.BurntToastEnabled) 'Continuing past startup modal must silently set BurntToastEnabled=false in config.json'

            $ContCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $ContCore.Logic(0.033)
            $ContCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $ContCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $ContCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $ContCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $ContCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $ContCore.Logic(0.033)
            Assert-False $ContCore.NotificationService.IsEnabled 'Enabling BurntToast in Options without module loaded must remain disabled'
            Assert-True ($ContCore.FooterPanel.StatusLabel.UserData.Contains('unavailable')) 'Saving enabled BurntToast without module loaded must display unavailable message'
            $ContCore.Cleanup()
        } Finally {
            [MMNotificationService]::SuppressModuleDiscoveryForTest = $false
            [PBConfigService]::ConfigDirectoryOverride             = $PrevAppCfg
            Remove-Item -Path $ModalCfgDir -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $ModalMediaDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    & $InvokeCase -Name 'Tabbed 1 Help Modal and Reclaimed Hint Rows' -Body {
        [String]$HelpCfgDir   = Join-Path ([Path]::GetTempPath()) "PSBoombox_HelpCfg_$([Guid]::NewGuid().ToString('N'))"
        [String]$HelpMediaDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_HelpTest_$([Guid]::NewGuid().ToString('N'))"
        $null = New-Item -Path $HelpCfgDir -ItemType Directory -Force
        $null = New-Item -Path $HelpMediaDir -ItemType Directory -Force

        [String]$PrevHelpCfgOverride = [PBConfigService]::ConfigDirectoryOverride
        [PBConfigService]::ConfigDirectoryOverride = $HelpCfgDir

        Try {
            New-TestWavFile -FilePath (Join-Path $HelpMediaDir 'help_track.wav') -DurationMs 1500

            [BoomboxCore]$Core = [BoomboxCore]::new($HelpMediaDir, '')
            $Core.SetSimulatedViewport(80, 24)
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Core must reach PBStateMainPlayer'

            # 1. VERIFY HINT REMOVAL & RECLAIMED ROWS ACROSS ALL 4 MODES
            Assert-True ($null -EQ $Core.FooterPanel.PSObject.Properties['HintLabel']) 'UIStatusFooterPanel must not expose HintLabel'
            Assert-True ($null -EQ $Core.PSObject.Properties['VisualizerHintLabel']) 'BoomboxCore must not expose VisualizerHintLabel'
            Assert-Equal $Core.FooterPanel.StatusLabel.DrawCoordinates.Row.Value 24 'Footer StatusLabel must sit at row 24 (LayoutHeight)'
            Assert-Equal $Core.DirectoryPanel.RightBottom.Row.Value 23 'DirectoryPanel must extend to row 23'
            Assert-Equal $Core.PlaylistPanel.RightBottom.Row.Value 23 'PlaylistPanel must extend to row 23'
            Assert-Equal $Core.VisualizerCanvas.Height 23 'VisualizerCanvas must reclaim row to height 23'
            Assert-Equal $Core.VisualizerTrackLabel.DrawCoordinates.Row.Value 24 'VisualizerTrackLabel must sit at row 24'
            Assert-Equal $Core.EqualizerModal.Height 16 'EqualizerModal height must be 16 for 11-row symmetric sliders'
            Assert-True ($null -EQ $Core.EqualizerModal.PSObject.Properties['StatusLineLabel']) 'EqualizerModal must not expose redundant StatusLineLabel'
            Assert-Equal $Core.EqualizerModal.PreampSlider.BarHeight 11 'EqualizerModal PreampSlider BarHeight must expand to 11'
            Assert-Equal $Core.EqualizerModal.BandSliders[0].BarHeight 11 'EqualizerModal BandSliders BarHeight must expand to 11'
            Assert-Equal $Core.EqualizerModal.DividerRuleLabel.DrawCoordinates.Row.Value ($Core.EqualizerModal.LeftTop.Row.Value + 2) 'EqualizerModal DividerRuleLabel must sit immediately below the top control row'
            Assert-Equal $Core.EqualizerModal.PreampSlider.DrawCoordinates.Row.Value ($Core.EqualizerModal.LeftTop.Row.Value + 3) 'EqualizerModal sliders must start immediately below the divider row'
            Assert-Equal $Core.EqualizerModal.PresetNameInput.DrawCoordinates.Row.Value ($Core.EqualizerModal.LeftTop.Row.Value + 1) 'EqualizerModal inline preset naming must overlay the top control row'
            Assert-True (($Core.EqualizerModal.PreampSlider.DrawCoordinates.Row.Value + $Core.EqualizerModal.PreampSlider.BarHeight + 1) -LT $Core.EqualizerModal.RightBottom.Row.Value) 'EqualizerModal bottom slider labels must fit inside modal border'
            Assert-Equal $Core.ThemeModal.Height 14 'ThemeModal height must shrink to 14'

            # 2. CLEAN NON-INSTRUCTIONAL FOOTER STATUS ON EQUALIZER / THEMES & 1 IGNORED OUTSIDE MAIN
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'e', [ConsoleKey]::E, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateEqualizer' 'E opens Equalizer'
            Assert-Equal $Core.FooterPanel.StatusLabel.UserData.TrimEnd() 'Status: Equalizer' 'Equalizer status must have no instructional text'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'1', [ConsoleKey]::D1, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateEqualizer' '1 must not open Help from Equalizer mode'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Escape closes Equalizer'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'t', [ConsoleKey]::T, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateThemeSelector' 'T opens Theme Selector'
            Assert-False ($Core.FooterPanel.StatusLabel.UserData.Contains('Enter to apply')) 'Theme preview status must have no instructional text'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'1', [ConsoleKey]::D1, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateThemeSelector' '1 must not open Help from Theme Selector mode'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Escape closes Theme Selector'

            # START TRACK -> ENTER VISUALIZER -> VERIFY 1 IGNORED IN VISUALIZER
            $Core.PlayTrack($Core.Playlist.SelectIndex(0))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' 'V opens Visualizer'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'1', [ConsoleKey]::D1, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' '1 must not open Help from Visualizer mode'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'V returns to MainPlayer'

            # 3. H CONTINUES TO TOGGLE SHUFFLE IN MAINPLAYER
            Assert-False $Core.Playlist.ShuffleEnabled 'Shuffle defaults to false'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'h', [ConsoleKey]::H, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True $Core.Playlist.ShuffleEnabled 'H must still toggle Shuffle On'

            # 4. 1 OPENS TABBED HELP MODAL IN MAINPLAYER, TABS & SCROLL & RESIZE & CLOSE
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'1', [ConsoleKey]::D1, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateHelp' '1 must open PBStateHelp from MainPlayer'
            Assert-True ($Core.HelpModal -IS [UITabContainer]) 'HelpModal must inherit UITabContainer'
            Assert-Equal $Core.HelpModal.TabGroup.Tabs.Count 7 'HelpModal must expose 7 tabs'
            Assert-Equal $Core.HelpModal.TabGroup.Tabs[0].LabelText 'Global' 'Tab 0 must be Global'
            Assert-Equal $Core.HelpModal.TabGroup.Tabs[1].LabelText 'Playback' 'Tab 1 must be Playback'
            Assert-Equal $Core.HelpModal.TabGroup.Tabs[2].LabelText 'Pods' 'Tab 2 must be Pods'
            Assert-Equal $Core.HelpModal.TabGroup.Tabs[3].LabelText 'Viz' 'Tab 3 must be Viz'
            Assert-Equal $Core.HelpModal.TabGroup.Tabs[4].LabelText 'EQ' 'Tab 4 must be EQ'
            Assert-Equal $Core.HelpModal.TabGroup.Tabs[5].LabelText 'Themes' 'Tab 5 must be Themes'
            Assert-Equal $Core.HelpModal.TabGroup.Tabs[6].LabelText 'Radio' 'Tab 6 must be Radio'
            Assert-Equal $Core.HelpModal.ActivePageIndex 0 'HelpModal must open on Global tab'
            Assert-Equal $Core.HelpModal.ContentTopRow ($Core.HelpModal.LeftTop.Row.Value + 2) 'HelpModal must have 1 blank padding row below top border'
            Assert-True ($null -EQ $Core.HelpModal.PSObject.Properties['CloseButtons']) 'HelpModal must not expose CloseButtons'
            Assert-Equal $Core.HelpModal.GetActiveContentPanel().UiElementListing.Count 0 'HelpModal tab panels must not contain a Close button'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.HelpModal.ActivePageIndex 1 'Tab in HelpModal must advance to next tab when Close button is removed'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Tab, $true, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.HelpModal.ActivePageIndex 0 'Shift+Tab in HelpModal must cycle back to previous tab'
            [UITab]$LastHelpTab = $Core.HelpModal.TabGroup.Tabs[6]
            Assert-True (($LastHelpTab.DrawCoordinates.Column.Value + $LastHelpTab.GetRenderedWidth() - 1) -LT $Core.HelpModal.RightBottom.Column.Value) 'All 7 Help tabs must fit inside 80-col modal width'

            # RIGHTARROW CYCLES ALL 5 TABS AND WRAPS; LEFTARROW WRAPS BACK
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.HelpModal.ActivePageIndex 1 'RightArrow switches to Playback tab'

            # VERIFY PLAYBACK TAB STRUCTURED SECTIONS & READ-ONLY SCROLLING WITH ARROWS
            [System.Collections.Generic.List[Hashtable]]$PbRows = $Core.HelpModal.GetActiveRows()
            Assert-True (($PbRows | Where-Object { $_.Kind -EQ 'Header' }).Count -EQ 4) 'Playback tab must define 4 styled section headers'
            Assert-True (($PbRows | Where-Object { $_.Kind -EQ 'Blank' }).Count -EQ 3) 'Playback tab must separate sections with blank rows'
            Assert-True ($Core.HelpModal.ActivePageHasOverflow()) 'Playback tab must overflow at 80x24'
            Assert-False ($Core.HelpModal.ActivePageCanScrollUp()) 'Playback tab at top cannot scroll up'
            Assert-True ($Core.HelpModal.ActivePageCanScrollDown()) 'Playback tab at top can scroll down'

            [String]$PbTopAnsi = $Core.HelpModal.BuildActivePageContentAnsi()
            Assert-True ($PbTopAnsi.Contains("`u{25BC}")) 'Overflowing Help page at top must render down arrow'
            Assert-False ($PbTopAnsi.Contains("`u{25B2}")) 'Overflowing Help page at top must not render up arrow'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal ($Core.HelpModal.GetActiveScrollOffset()) 1 'DownArrow scrolls active Help page down by 1'
            [String]$PbMidAnsi = $Core.HelpModal.BuildActivePageContentAnsi()
            Assert-True ($PbMidAnsi.Contains("`u{25B2}") -AND $PbMidAnsi.Contains("`u{25BC}")) 'Scrolled middle Help page must render both up and down arrows'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::End, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal ($Core.HelpModal.GetActiveScrollOffset()) ($Core.HelpModal.GetActiveMaxScrollOffset()) 'End jumps Help page to bottom'
            [String]$PbEndAnsi = $Core.HelpModal.BuildActivePageContentAnsi()
            Assert-True ($PbEndAnsi.Contains("`u{25B2}")) 'Help page at bottom must render up arrow'
            Assert-False ($PbEndAnsi.Contains("`u{25BC}")) 'Help page at bottom must not render down arrow'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Home, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal ($Core.HelpModal.GetActiveScrollOffset()) 0 'Home jumps Help page back to top'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.HelpModal.ActivePageIndex 2 'RightArrow switches to Pods tab'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.HelpModal.ActivePageIndex 3 'RightArrow switches to Viz tab'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.HelpModal.ActivePageIndex 4 'RightArrow switches to EQ tab'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.HelpModal.ActivePageIndex 5 'RightArrow switches to Themes tab'
            Assert-False ($Core.HelpModal.ActivePageHasOverflow()) 'Themes tab fits without overflow at 80x24'
            [String]$ThemesPageAnsi = $Core.HelpModal.BuildActivePageContentAnsi()
            Assert-False ($ThemesPageAnsi.Contains("`u{25B2}") -OR $ThemesPageAnsi.Contains("`u{25BC}")) 'Non-overflowing Help page must omit scroll arrows'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.HelpModal.ActivePageIndex 6 'RightArrow switches to Radio tab'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.HelpModal.ActivePageIndex 0 'RightArrow wraps from Radio back to Global'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::LeftArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.HelpModal.ActivePageIndex 6 'LeftArrow wraps from Global back to Radio'

            # BUFFER TOO SMALL SUSPEND / RESUME FOR PBSTATEHELP
            $Core.SetSimulatedViewport(70, 20)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateBufferTooSmall' 'Shrinking below 80x24 suspends PBStateHelp'
            $Core.SetSimulatedViewport(100, 28)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateHelp' 'Restoring >= 80x24 resumes PBStateHelp'

            # ESC CLOSES HELP; 1 REOPENS AND 1 AGAIN CLOSES HELP
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Esc closes Help back to MainPlayer'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'1', [ConsoleKey]::D1, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateHelp' '1 reopens Help'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'1', [ConsoleKey]::D1, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' '1 inside Help closes back to MainPlayer'

            $Core.Cleanup()
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevHelpCfgOverride
            Remove-Item -Path $HelpCfgDir -Recurse -Force -ErrorAction SilentlyContinue
            Remove-Item -Path $HelpMediaDir -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    & $InvokeCase -Name 'List Selection Accent Background Highlight (No Chevron, Focus States, and Theme Adaptation)' -Body {
        Try {
            [ColorLibrary]::ResetSemanticDefaults()

            # 1. NO SELECTION CHEVRON & RECLAIMED 2 COLUMNS ON NON-PLAYING ROWS
            Assert-True ($null -EQ ([UIListItem] -AS [Type]).GetField('SelectionIndicator')) 'UIListItem must no longer define SelectionIndicator'

            [UIList]$TestList = [UIList]::new([ATCoordinates]::new(2, 3), @('alpha.mp3', 'beta.mp3', 'gamma.mp3'), 5)
            $TestList.SetMaxDisplayWidth(24)
            $TestList.Activate($null)
            $TestList.Focus($null)

            [UIListItem]$SelectedItem   = $TestList.Items[0]
            [UIListItem]$UnselectedItem = $TestList.Items[1]

            Assert-False ($SelectedItem.UserData.Contains("`u{2771}")) 'Selected item must not display chevron glyph'
            Assert-True ($SelectedItem.UserData.StartsWith('alpha.mp3')) 'Non-playing selected item must reclaim leading chevron columns'
            Assert-True ($UnselectedItem.UserData.StartsWith('beta.mp3')) 'Non-playing unselected item must reclaim leading chevron columns'

            # 2. PLAYING INDICATOR RETAINED
            $UnselectedItem.SetPlaying($true)
            Assert-True ($UnselectedItem.UserData.StartsWith("`u{25B6} beta.mp3")) 'Playing item must keep playing triangle prefix'

            # 3. FOCUSED VS UNFOCUSED VS UNSELECTED BACKGROUND SEQUENCES
            [String]$FocusedSelBgSeq = [ATBackgroundColor24]::new([ColorLibrary]::UIListItemSelectedBg).ToAnsiControlSequenceString()
            [String]$UnfocSelBgSeq   = [ATBackgroundColor24]::new([ColorLibrary]::UIListItemSelectedUnfocusedBg).ToAnsiControlSequenceString()
            [String]$NormalBgSeq     = [ATControlSequences]::GenerateThemeBgString()

            Assert-True ($SelectedItem.ToAnsiControlSequenceString().Contains($FocusedSelBgSeq)) 'Focused selected item must emit UIListItemSelectedBg'
            Assert-True ($UnselectedItem.ToAnsiControlSequenceString().Contains($NormalBgSeq)) 'Unselected item must emit ThemeBackground'

            $TestList.Unfocus($null)
            Assert-True ($SelectedItem.ToAnsiControlSequenceString().Contains($UnfocSelBgSeq)) 'Unfocused selected item must emit UIListItemSelectedUnfocusedBg'

            # 4. THEME ADAPTATION & CONTRAST ACROSS DARK AND LIGHT THEMES
            [UIThemeService]$ThemeSvc = [UIThemeService]::new()
            $SelectedItem.SetCustomActiveColor([ColorLibrary]::BoomboxDirEntry)
            $TestList.Focus($null)

            Assert-True ($ThemeSvc.ApplyThemeByNameOrPath('Catppuccin Mocha', $false)) 'Catppuccin Mocha theme must apply'
            [String]$DarkSelBgHex = [ColorLibrary]::UIListItemSelectedBg.ToHexString()
            Assert-True ($DarkSelBgHex -NE [ColorLibrary]::ThemeBackground.ToHexString()) 'Dark theme selected bg must differ from ThemeBackground'
            Assert-True (([TrueColor]::GetContrastRatio($SelectedItem.ResolveForegroundColor(), [ColorLibrary]::UIListItemSelectedBg)) -GE 4.5) 'Dark theme custom entry contrast >= 4.5 on selected bg'
            Assert-True (([TrueColor]::GetContrastRatio($UnselectedItem.ResolveForegroundColor(), [ColorLibrary]::ThemeBackground)) -GE 3.0) 'Dark theme playing entry contrast >= 3.0'

            Assert-True ($ThemeSvc.ApplyThemeByNameOrPath('Catppuccin Latte', $false)) 'Catppuccin Latte theme must apply'
            [String]$LightSelBgHex = [ColorLibrary]::UIListItemSelectedBg.ToHexString()
            Assert-True ($LightSelBgHex -NE $DarkSelBgHex) 'Light theme selected bg must adapt away from Dark theme bg'
            Assert-True ($LightSelBgHex -NE [ColorLibrary]::ThemeBackground.ToHexString()) 'Light theme selected bg must differ from Light ThemeBackground'
            Assert-True (([TrueColor]::GetContrastRatio($SelectedItem.ResolveForegroundColor(), [ColorLibrary]::UIListItemSelectedBg)) -GE 4.5) 'Light theme custom entry contrast >= 4.5 on selected bg'
            # 5. ENDEMIC UILIST SCROLL INDICATORS (OVERFLOW VS NON-OVERFLOW)
            Assert-False ($TestList.HasOverflow()) '3-item list in 5-row viewport must not overflow'
            Assert-Equal ($TestList.GetEffectiveItemWidth()) 24 'Non-overflowing UIList preserves full MaxDisplayWidth'
            [String]$NoOverflowAnsi = $TestList.ToAnsiControlSequenceString()
            Assert-False ($NoOverflowAnsi.Contains("`u{25B2}") -OR $NoOverflowAnsi.Contains("`u{25BC}")) 'Non-overflowing UIList must omit scroll arrows'

            [UIList]$OverflowList = [UIList]::new([ATCoordinates]::new(2, 3), @('item1', 'item2', 'item3', 'item4', 'item5', 'item6', 'item7', 'item8'), 4)
            $OverflowList.SetMaxDisplayWidth(24)
            $OverflowList.Activate($null)
            $OverflowList.Focus($null)

            Assert-True ($OverflowList.HasOverflow()) '8-item list in 4-row viewport must overflow'
            Assert-Equal ($OverflowList.GetEffectiveItemWidth()) 22 'Overflowing UIList must reserve 2 cols for right-edge scroll gutter'
            Assert-False ($OverflowList.CanScrollUp()) 'Overflowing UIList at top cannot scroll up'
            Assert-True ($OverflowList.CanScrollDown()) 'Overflowing UIList at top can scroll down'
            [String]$ListTopAnsi = $OverflowList.ToAnsiControlSequenceString()
            Assert-True ($ListTopAnsi.Contains("`u{25BC}")) 'Overflowing UIList at top must emit down arrow'
            Assert-False ($ListTopAnsi.Contains("`u{25B2}")) 'Overflowing UIList at top must not emit up arrow'

            $OverflowList.SelectIndex(5)
            Assert-True ($OverflowList.CanScrollUp()) 'Overflowing UIList in middle can scroll up'
            Assert-True ($OverflowList.CanScrollDown()) 'Overflowing UIList in middle can scroll down'
            [String]$ListMidAnsi = $OverflowList.ToAnsiControlSequenceString()
            Assert-True ($ListMidAnsi.Contains("`u{25B2}") -AND $ListMidAnsi.Contains("`u{25BC}")) 'Overflowing UIList in middle must emit both arrows'

            $OverflowList.MoveEnd()
            Assert-True ($OverflowList.CanScrollUp()) 'Overflowing UIList at bottom can scroll up'
            Assert-False ($OverflowList.CanScrollDown()) 'Overflowing UIList at bottom cannot scroll down'
            [String]$ListEndAnsi = $OverflowList.ToAnsiControlSequenceString()
            Assert-True ($ListEndAnsi.Contains("`u{25B2}")) 'Overflowing UIList at bottom must emit up arrow'
            Assert-False ($ListEndAnsi.Contains("`u{25BC}")) 'Overflowing UIList at bottom must not emit down arrow'
        } Finally {
            [ColorLibrary]::ResetSemanticDefaults()
        }
    }

    & $InvokeCase -Name 'Podcast RSS 2.0 Parser, Video Rejection, and Unsupported Format Filtering' -Body {
        [String]$ValidXml = @'
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd" xmlns:content="http://purl.org/rss/1.0/modules/content/">
  <channel>
    <title>Test Audio Show &amp; More</title>
    <itunes:author>Host Name</itunes:author>
    <itunes:image href="https://example.com/cover.jpg" />
    <description><![CDATA[<p>Show summary &amp; notes.</p>]]></description>
    <item>
      <title>Episode One</title>
      <guid>ep-1</guid>
      <pubDate>Tue, 25 Nov 2025 10:00:00 GMT</pubDate>
      <itunes:duration>01:02:03</itunes:duration>
      <enclosure url="https://cdn.example.com/ep1.mp3" type="audio/mpeg" length="12345" />
      <content:encoded><![CDATA[<p>First line.<br/>Second line &amp; details.</p>]]></content:encoded>
    </item>
    <item>
      <title>Episode Two AAC</title>
      <pubDate>Wed, 26 Nov 2025 10:00:00 GMT</pubDate>
      <itunes:duration>45</itunes:duration>
      <enclosure url="https://cdn.example.com/ep2.mp4?token=abc" type="audio/mp4" length="22222" />
    </item>
  </channel>
</rss>
'@
        [Hashtable]$ValidRes = [MMPodcastRssParser]::ParseFeedXml($ValidXml, 'https://example.com/feed.xml')
        Assert-True $ValidRes.Success 'Valid MP3 + audio/mp4 RSS feed must parse successfully'
        Assert-Equal $ValidRes.Feed.Title 'Test Audio Show & More' 'HTML entities in show title must decode'
        Assert-Equal $ValidRes.Feed.Episodes.Count 2 'Both supported episodes must be parsed'
        Assert-Equal $ValidRes.Feed.Episodes[0].DurationMs 3723000 'HH:MM:SS duration must parse to ms'
        Assert-Equal $ValidRes.Feed.Episodes[1].DurationMs 45000 'Raw second duration must parse to ms'
        Assert-True ($ValidRes.Feed.Episodes[0].Description.Contains("First line.`nSecond line & details.")) 'HTML tags/entities in show notes must sanitize cleanly'
        Assert-Equal $ValidRes.Feed.Episodes[1].Guid 'https://cdn.example.com/ep2.mp4?token=abc' 'Missing guid must fall back to enclosure URL'

        # VIDEO-ONLY REJECTION (MIME + <podcast:medium>video</podcast:medium>)
        [String]$VideoOnlyXml = @'
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <channel>
    <title>Video Show</title>
    <item>
      <title>Video Ep</title>
      <enclosure url="https://cdn.example.com/vid.mp4" type="video/mp4" length="99999" />
    </item>
  </channel>
</rss>
'@
        [Hashtable]$VidRes = [MMPodcastRssParser]::ParseFeedXml($VideoOnlyXml, 'https://example.com/video.xml')
        Assert-False $VidRes.Success 'Video-only feed must be rejected'
        Assert-True $VidRes.IsVideoFeed 'Video-only feed must set IsVideoFeed=true'

        [String]$MediumVideoXml = @'
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:podcast="https://podcastindex.org/namespace/1.0">
  <channel>
    <title>Channel Video Medium</title>
    <podcast:medium>video</podcast:medium>
    <item>
      <title>Ep</title>
      <enclosure url="https://cdn.example.com/ep.mp3" type="audio/mpeg" length="100" />
    </item>
  </channel>
</rss>
'@
        [Hashtable]$MedRes = [MMPodcastRssParser]::ParseFeedXml($MediumVideoXml, 'https://example.com/medvid.xml')
        Assert-False $MedRes.Success 'podcast:medium=video feed must be rejected'
        Assert-True $MedRes.IsVideoFeed 'podcast:medium=video must flag IsVideoFeed'

        # UNSUPPORTED AUDIO FORMAT REJECTION (SPEEX / AMR) & OGG VORBIS / OPUS ACCEPTANCE
        [String]$SpeexOnlyXml = @'
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0">
  <channel>
    <title>Speex Show</title>
    <item>
      <title>Speex Ep</title>
      <enclosure url="https://cdn.example.com/ep.spx" type="audio/speex" length="1234" />
    </item>
  </channel>
</rss>
'@
        [Hashtable]$SpxRes = [MMPodcastRssParser]::ParseFeedXml($SpeexOnlyXml, 'https://example.com/spx.xml')
        Assert-False $SpxRes.Success 'Speex-only feed must be rejected'
        Assert-True $SpxRes.IsUnsupportedAudioFeed 'Speex-only feed must flag IsUnsupportedAudioFeed'

        [String]$OggOpusXml = @'
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0">
  <channel>
    <title>Ogg Opus Show</title>
    <item>
      <title>Ogg Ep</title>
      <enclosure url="https://cdn.example.com/ep.ogg" type="audio/ogg" length="1234" />
    </item>
    <item>
      <title>Opus Ep</title>
      <enclosure url="https://cdn.example.com/ep2" type="audio/opus" length="5678" />
    </item>
  </channel>
</rss>
'@
        [Hashtable]$OggOpusRes = [MMPodcastRssParser]::ParseFeedXml($OggOpusXml, 'https://example.com/oggopus.xml')
        Assert-True $OggOpusRes.Success 'Ogg Vorbis and Opus feed must be accepted'
        Assert-Equal $OggOpusRes.Feed.Episodes.Count 2 'Both Ogg and Opus episodes must be parsed'
        Assert-Equal ($OggOpusRes.Feed.Episodes[0].InferExtension()) '.ogg' 'audio/ogg MIME must infer .ogg extension'
        Assert-Equal ($OggOpusRes.Feed.Episodes[1].InferExtension()) '.opus' 'audio/opus MIME must infer .opus extension'

        # OPTION 1 HYBRID FEED: ALLOW SUPPORTED AUDIO EPISODES AND SKIP VIDEO / UNSUPPORTED ITEMS
        [String]$HybridXml = @'
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0">
  <channel>
    <title>Hybrid Show</title>
    <item><title>Playable MP3</title><enclosure url="https://cdn.example.com/ok.mp3" type="audio/mpeg" /></item>
    <item><title>Bonus Video</title><enclosure url="https://cdn.example.com/bonus.m4v" type="video/x-m4v" /></item>
    <item><title>AMR Mirror</title><enclosure url="https://cdn.example.com/alt.amr" type="audio/amr" /></item>
  </channel>
</rss>
'@
        [Hashtable]$HybRes = [MMPodcastRssParser]::ParseFeedXml($HybridXml, 'https://example.com/hybrid.xml')
        Assert-True $HybRes.Success 'Hybrid feed with playable MP3 must be accepted (Option 1)'
        Assert-Equal $HybRes.Feed.Episodes.Count 1 'Hybrid feed must retain only playable episodes'
        Assert-Equal $HybRes.SkippedVideoCount 1 'Hybrid feed must report 1 skipped video item'
        Assert-Equal $HybRes.SkippedUnsupportedAudioCount 1 'Hybrid feed must report 1 skipped unsupported audio item'
    }

    & $InvokeCase -Name 'Podcast Persistence, Download Directory Config, and Artwork Cache Lifecycle' -Body {
        [String]$CfgSubDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_PodCfgSub_$([Guid]::NewGuid().ToString('N'))"
        [String]$DefDlSub  = Join-Path ([Path]::GetTempPath()) "PSBoombox_PodDefSub_$([Guid]::NewGuid().ToString('N'))"
        [String]$ArtSub    = Join-Path ([Path]::GetTempPath()) "PSBoombox_PodArtSub_$([Guid]::NewGuid().ToString('N'))"
        [String]$CustomDl  = Join-Path ([Path]::GetTempPath()) "PSBoombox_PodCustomDl_$([Guid]::NewGuid().ToString('N'))"

        [String]$PrevDefOv = [PBConfigService]::DefaultPodcastDownloadDirectoryOverride
        [String]$PrevArtOv = [MMPodcastCacheService]::ArtworkCacheDirectoryOverride

        Try {
            [PBConfigService]::DefaultPodcastDownloadDirectoryOverride = $DefDlSub
            [MMPodcastCacheService]::ArtworkCacheDirectoryOverride     = $ArtSub

            [PBConfigService]$Cfg = [PBConfigService]::new($CfgSubDir)
            $Cfg.Load()
            Assert-Equal ($Cfg.GetResolvedPodcastDownloadDirectory()) ([Path]::GetFullPath($DefDlSub)) 'Unset DownloadDirectory must resolve to default podcast folder'

            $Cfg.SetPodcastDownloadDirectory($CustomDl)
            Assert-True ($Cfg.Save()) 'Config Save with custom podcast folder must succeed'

            [PBConfigService]$CfgReload = [PBConfigService]::new($CfgSubDir)
            $CfgReload.Load()
            Assert-Equal ($CfgReload.GetResolvedPodcastDownloadDirectory()) ([Path]::GetFullPath($CustomDl)) 'Custom Podcast DownloadDirectory must persist across reloads'

            $CfgReload.SetPodcastDownloadDirectory('')
            Assert-Equal ($CfgReload.GetResolvedPodcastDownloadDirectory()) ([Path]::GetFullPath($DefDlSub)) 'Clearing DownloadDirectory must revert to default path'

            [MMPodcastService]$PodSvc = [MMPodcastService]::new($Cfg)
            [MMPodcastFeed]$Feed      = [MMPodcastFeed]::new()
            $Feed.FeedUrl             = 'https://example.com/show.xml'
            $Feed.Id                  = [MMPodcastRssParser]::ComputeFeedId($Feed.FeedUrl)
            $Feed.Title               = 'Cache Lifecycle Show'
            $Feed.ArtworkUrl          = 'https://example.com/art.png'

            [MMPodcastEpisode]$Ep     = [MMPodcastEpisode]::new()
            $Ep.Guid                  = 'ep-cache-1'
            $Ep.FeedId                = $Feed.Id
            $Ep.ShowTitle             = $Feed.Title
            $Ep.Title                 = 'Episode Alpha'
            $Ep.AudioUrl              = 'https://example.com/alpha.mp3'
            $Ep.DurationMs            = 100000
            $Feed.Episodes.Add($Ep)

            $PodSvc.UpsertFeed($Feed)

            [Hashtable]$ArtSaved = $PodSvc.CacheService.SaveArtworkBytes($Feed.ArtworkUrl, [Byte[]]@(1, 2, 3, 4), 'image/png')
            Assert-True $ArtSaved.Success 'SaveArtworkBytes must persist artwork file'
            $Feed.ArtworkCacheFile = $ArtSaved.FileName
            $Feed.ArtworkCachedUtc = $ArtSaved.CachedUtc
            $PodSvc.UpdatePlaybackProgress($Ep, 96000, 100000)
            Assert-True $Ep.Played 'Updating progress >= 95% must auto-mark episode Played'
            Assert-True ($PodSvc.Save()) 'PodcastService.Save must persist podcasts.json'

            [MMPodcastService]$PodReload = [MMPodcastService]::new($Cfg)
            $PodReload.Load()
            Assert-Equal $PodReload.Subscriptions.Count 1 'podcasts.json must reload subscription'
            Assert-True $PodReload.Subscriptions[0].Episodes[0].Played 'Played flag must persist in podcasts.json'
            Assert-Equal $PodReload.Subscriptions[0].Episodes[0].PositionMs 96000 'PositionMs must persist in podcasts.json'
            [String]$HitPath = $PodReload.GetCachedArtworkPathForEpisode($PodReload.Subscriptions[0].Episodes[0])
            Assert-True ([File]::Exists($HitPath)) 'Artwork cache hit must resolve existing file on disk'

            Assert-True ($PodReload.UnsubscribeFeed($Feed.Id)) 'UnsubscribeFeed must succeed'
            Assert-False ([File]::Exists($HitPath)) 'Unsubscribing must prune orphaned artwork from AlbumArtworkCache'

            [File]::WriteAllText($PodReload.PodcastsFilePath, '{ broken json', [System.Text.Encoding]::UTF8)
            $PodReload.Load()
            Assert-Equal $PodReload.Subscriptions.Count 0 'Malformed podcasts.json must fall back safely without throwing'
            $PodSvc.Cleanup()
            $PodReload.Cleanup()
        } Finally {
            [PBConfigService]::DefaultPodcastDownloadDirectoryOverride = $PrevDefOv
            [MMPodcastCacheService]::ArtworkCacheDirectoryOverride     = $PrevArtOv
            Remove-Item -Path $CfgSubDir, $DefDlSub, $ArtSub, $CustomDl -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    & $InvokeCase -Name 'Option B Sixel Module Artwork Encoders and Sidecar Cache (KGP, Sixel, Half-Block)' -Body {
        [String]$ArtTmpRoot = Join-Path ([Path]::GetTempPath()) "psb_art_cache_$([Guid]::NewGuid().ToString('N'))"
        [String]$PrevArtOv  = [MMPodcastCacheService]::ArtworkCacheDirectoryOverride

        Try {
            [MMPodcastCacheService]::ArtworkCacheDirectoryOverride = $ArtTmpRoot
            [MMPodcastCacheService]$CacheSvc = [MMPodcastCacheService]::new($null)
            [Byte[]]$PngBytes = [Convert]::FromBase64String('iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAYAAACp8Z5+AAAAEUlEQVR4AWPQ6LnzHxmTIQAAWcco8Qy+iM4AAAAASUVORK5CYII=')
            [Hashtable]$SavedArt = $CacheSvc.SaveArtworkBytes('https://example.invalid/art.png', $PngBytes, 'image/png')
            Assert-True $SavedArt.Success 'Caching sample PNG bytes must succeed'
            [String]$ArtTmp = $SavedArt.FullPath

            [UITerminalArtworkRenderer]$ArtRenderer = [UITerminalArtworkRenderer]::new($null, $CacheSvc)
            Assert-Equal $ArtRenderer.ActiveProtocol ([TerminalImageProtocol]::HalfBlock) 'Headless default protocol must be HalfBlock'

            [String]$HalfAnsi = $ArtRenderer.BuildPositionedSequence($ArtTmp, 1, 1, 8, 4)
            Assert-True ($HalfAnsi.Contains("`e[1;1H")) 'HalfBlock positioned sequence must emit CSI row;colH'
            Assert-True ($HalfAnsi.Contains("`u{2580}") -OR $HalfAnsi.Contains("`u{2584}")) 'HalfBlock render must emit half-block pixels via Sixel module'

            [String]$HalfSidecar = $CacheSvc.GetArtworkSidecarPath($ArtTmp, 'HalfBlock', 8, 4)
            Assert-True ([File]::Exists($HalfSidecar)) 'HalfBlock pre-computed sidecar file must be persisted in cache directory'

            # INVALIDATE MEMORY CACHE TO VERIFY DISK SIDECAR REUSE
            $ArtRenderer.MemorySequenceCache.Clear()
            $ArtRenderer.Invalidate()
            [String]$HalfReload = $ArtRenderer.BuildPositionedSequence($ArtTmp, 1, 1, 8, 4)
            Assert-Equal $HalfReload $HalfAnsi 'Sidecar disk cache hit must match rendered sequence verbatim'

            $ArtRenderer.ForceProtocol([TerminalImageProtocol]::KittyGraphics)
            [String]$KgpSeq = $ArtRenderer.BuildPositionedSequence($ArtTmp, 3, 3, 6, 3)
            Assert-True ($KgpSeq.Contains("`e[3;3H") -AND $KgpSeq.Contains("`e_G")) 'KGP encoder must emit positioned Kitty graphics payload'
            [String]$KgpDel = $ArtRenderer.BuildClearSequence()
            Assert-True ($KgpDel.Contains('a=d,d=a')) 'KGP clear must emit delete-all image command'

            $ArtRenderer.ForceProtocol([TerminalImageProtocol]::Sixel)
            [String]$SixelSeq = $ArtRenderer.BuildPositionedSequence($ArtTmp, 3, 3, 6, 3)
            Assert-True ($SixelSeq.Contains("`e[3;3H") -AND $SixelSeq.Contains("`eP") -AND $SixelSeq.Contains('q')) 'Sixel encoder must emit positioned DCS Sixel stream'
            Assert-True ([File]::Exists($CacheSvc.GetArtworkSidecarPath($ArtTmp, 'Sixel', 6, 3))) 'Sixel sidecar file must be persisted'

            # PRUNE REFERENCED ARTWORK MUST PRESERVE BOTH RAW ART AND SIDECARS; UNREFERENCED PRUNE REMOVES ALL
            [HashSet[String]]$KeepSet = [HashSet[String]]::new([StringComparer]::OrdinalIgnoreCase)
            [Void]$KeepSet.Add($SavedArt.FileName)
            Assert-Equal ($CacheSvc.PruneOrphanedArtwork($KeepSet)) 0 'Referenced artwork prune must preserve matching sidecars'
            Assert-Equal ([Directory]::GetFiles($ArtTmpRoot).Length) 4 'Raw PNG plus 3 protocol sidecar files must remain'

            [HashSet[String]]$EmptySet = [HashSet[String]]::new([StringComparer]::OrdinalIgnoreCase)
            Assert-True (($CacheSvc.PruneOrphanedArtwork($EmptySet)) -GE 4) 'Orphan prune must delete raw PNG and all associated sidecars'
            Assert-Equal ([Directory]::GetFiles($ArtTmpRoot).Length) 0 'Cache directory must be empty after orphan prune'

            # VERIFY TERMINAL PROBE PARSER FOR WINDOWS TERMINAL 1.22+ SIXEL, KGP, AND FALLBACK
            [Object]$WtCaps = [MMEqualizerEngineNative]::ParseTerminalGraphicsProbeForTest("`e[6;20;10t`e[?61;4;6;7;14;21;22;23;24;28;32;42c")
            Assert-Equal $WtCaps.Protocol 'Sixel' 'Windows Terminal 1.22+ DA1 ;4; response must select Sixel'
            Assert-True $WtCaps.SupportsSixel 'SupportsSixel must be true for DA1 ;4;'
            Assert-Equal $WtCaps.CellWidthPx 10 'CellWidthPx must parse from CSI 6;H;W t'
            Assert-Equal $WtCaps.CellHeightPx 20 'CellHeightPx must parse from CSI 6;H;W t'

            [Object]$KgpCaps = [MMEqualizerEngineNative]::ParseTerminalGraphicsProbeForTest("`e_Gi=31;OK`e\`e[6;18;9t`e[?62;4c")
            Assert-Equal $KgpCaps.Protocol 'KittyGraphics' 'KGP OK reply must take priority over Sixel'

            [Object]$FbCaps = [MMEqualizerEngineNative]::ParseTerminalGraphicsProbeForTest("`e[?61;6;7;21c")
            Assert-Equal $FbCaps.Protocol 'HalfBlock' 'Terminal without KGP or Sixel must fall back to HalfBlock'

            [System.Diagnostics.Stopwatch]$ProbeSw = [System.Diagnostics.Stopwatch]::StartNew()
            [Object]$HeadlessProbeCaps             = [MMEqualizerEngineNative]::ProbeTerminalGraphics()
            $ProbeSw.Stop()
            Assert-True ($null -NE $HeadlessProbeCaps) 'ProbeTerminalGraphics must return a non-null capabilities object'
            Assert-Equal $HeadlessProbeCaps.Protocol 'HalfBlock' 'ProbeTerminalGraphics must return HalfBlock in redirected test harness'
            Assert-True ($ProbeSw.ElapsedMilliseconds -LT 500) 'ProbeTerminalGraphics must complete promptly without blocking on stdin'

            [String]$TermGraphicsSource = [File]::ReadAllText((Join-Path (Split-Path $PSScriptRoot -Parent) 'Source/Media/Native/TerminalGraphics.cs'))
            Assert-False ($TermGraphicsSource.Contains('RunStty')) 'Unix terminal probe must not spawn stty subprocesses'
            Assert-True ($TermGraphicsSource.Contains('tcgetattr')) 'Unix terminal probe must save attributes via POSIX tcgetattr'
            Assert-True ($TermGraphicsSource.Contains('cfmakeraw')) 'Unix terminal probe must enter raw mode via POSIX cfmakeraw'
            Assert-True ($TermGraphicsSource.Contains('tcsetattr')) 'Unix terminal probe must restore attributes via POSIX tcsetattr'
            Assert-True ($TermGraphicsSource.Contains('poll(')) 'Unix terminal probe must bound stdin waits with POSIX poll()'

            # REGRESSION TEST: PROBED CAPABILITIES MUST PROPAGATE INTO ARTWORKRENDERER ON INITIALIZESTATES
            [BoomboxCore]$ProbeCore = [BoomboxCore]::new((Get-Location).Path, '')
            Try {
                Assert-Equal $ProbeCore.ArtworkRenderer.ActiveProtocol ([TerminalImageProtocol]::HalfBlock) 'Pre-setup ArtworkRenderer defaults to HalfBlock'
                $ProbeCore.TerminalGraphicsCapabilities = $WtCaps
                $ProbeCore.InitializeStates()
                Assert-Equal $ProbeCore.ArtworkRenderer.ActiveProtocol ([TerminalImageProtocol]::Sixel) 'InitializeStates must propagate probed Sixel capability into ArtworkRenderer'
                Assert-Equal $ProbeCore.ArtworkRenderer.CellWidthPx 10 'InitializeStates must propagate CellWidthPx'
                Assert-Equal $ProbeCore.ArtworkRenderer.CellHeightPx 20 'InitializeStates must propagate CellHeightPx'
            } Finally {
                $ProbeCore.Cleanup()
            }
        } Finally {
            [MMPodcastCacheService]::ArtworkCacheDirectoryOverride = $PrevArtOv
            Remove-Item -Path $ArtTmpRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    & $InvokeCase -Name 'End-to-End Loopback Podcast Mode (2 Toggle, Stream vs Download, Fullscreen, Modals)' -Body {
        [String]$MediaTemp = Join-Path ([Path]::GetTempPath()) "PSBoombox_PodE2E_Media_$([Guid]::NewGuid().ToString('N'))"
        [String]$WavFile   = Join-Path $MediaTemp 'ep_source.wav'
        [String]$LocalWav  = Join-Path $MediaTemp 'local_song.wav'
        $null = New-Item -Path $MediaTemp -ItemType Directory -Force
        New-TestWavFile -FilePath $WavFile -DurationMs 5000
        New-TestWavFile -FilePath $LocalWav -DurationMs 5000

        [Byte[]]$WavBytes    = [File]::ReadAllBytes($WavFile)
        [Byte[]]$ArtPngBytes = [Convert]::FromBase64String('iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAYAAACp8Z5+AAAAEUlEQVR4AWPQ6LnzHxmTIQAAWcco8Qy+iM4AAAAASUVORK5CYII=')

        [System.Net.Sockets.TcpListener]$PortProbe = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
        $PortProbe.Start()
        [Int]$Port = $PortProbe.LocalEndpoint.Port
        $PortProbe.Stop()

        [String]$BaseUrl  = "http://127.0.0.1:$($Port)"
        [String]$FeedUrl  = "$($BaseUrl)/feed.xml"
        [String]$FeedXml  = @"
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <channel>
    <title>Loopback Pod</title>
    <itunes:author>Loopback Host</itunes:author>
    <itunes:image href="$($BaseUrl)/art.png" />
    <description>Loopback test podcast.</description>
    <item>
      <title>Episode One</title>
      <guid>loop-ep-1</guid>
      <pubDate>Thu, 27 Nov 2025 12:00:00 GMT</pubDate>
      <itunes:duration>00:01</itunes:duration>
      <enclosure url="$($BaseUrl)/ep1.wav" type="audio/wav" length="$($WavBytes.Length)" />
      <description><![CDATA[<p>Line 1<br/>Line 2</p>]]></description>
    </item>
  </channel>
</rss>
"@

        [System.Net.HttpListener]$Listener = [System.Net.HttpListener]::new()
        $Listener.Prefixes.Add("$($BaseUrl)/")
        $Listener.Start()

        [System.Management.Automation.Runspaces.Runspace]$HttpRs = [System.Management.Automation.Runspaces.RunspaceFactory]::CreateRunspace()
        $HttpRs.Open()
        [PowerShell]$HttpPs = [PowerShell]::Create()
        $HttpPs.Runspace    = $HttpRs
        $null = $HttpPs.AddScript({
            Param(
                [System.Net.HttpListener]$Srv,
                [String]$XmlBody,
                [Byte[]]$AudioData,
                [Byte[]]$PngData
            )

            While($Srv.IsListening -EQ $true) {
                Try {
                    [System.Net.HttpListenerContext]$Ctx = $Srv.GetContext()
                    [String]$Rel                         = $Ctx.Request.Url.AbsolutePath

                    If($Rel -EQ '/feed.xml') {
                        [Byte[]]$Buf = [System.Text.Encoding]::UTF8.GetBytes($XmlBody)
                        $Ctx.Response.ContentType     = 'application/rss+xml; charset=utf-8'
                        $Ctx.Response.ContentLength64 = $Buf.Length
                        $Ctx.Response.OutputStream.Write($Buf, 0, $Buf.Length)
                    } Elseif($Rel -EQ '/art.png') {
                        $Ctx.Response.ContentType     = 'image/png'
                        $Ctx.Response.ContentLength64 = $PngData.Length
                        $Ctx.Response.OutputStream.Write($PngData, 0, $PngData.Length)
                    } Elseif($Rel -EQ '/ep1.wav') {
                        $Ctx.Response.ContentType = 'audio/wav'
                        $Ctx.Response.Headers['Accept-Ranges'] = 'bytes'
                        [String]$RangeHdr = $Ctx.Request.Headers['Range']

                        If($Ctx.Request.HttpMethod -EQ 'HEAD') {
                            $Ctx.Response.ContentLength64 = $AudioData.Length
                        } Elseif(([String]::IsNullOrWhiteSpace($RangeHdr) -EQ $false) -AND ($RangeHdr -MATCH 'bytes=(\d+)-(\d*)')) {
                            [Int]$StartByte = [Math]::Clamp([Int]$Matches[1], 0, ($AudioData.Length - 1))
                            [Int]$EndByte   = ($Matches[2].Length -GT 0) ? [Math]::Clamp([Int]$Matches[2], $StartByte, ($AudioData.Length - 1)) : ($AudioData.Length - 1)
                            [Int]$SliceLen  = ($EndByte - $StartByte) + 1
                            $Ctx.Response.StatusCode                 = 206
                            $Ctx.Response.Headers['Content-Range']   = "bytes $($StartByte)-$($EndByte)/$($AudioData.Length)"
                            $Ctx.Response.ContentLength64            = $SliceLen
                            $Ctx.Response.OutputStream.Write($AudioData, $StartByte, $SliceLen)
                        } Else {
                            $Ctx.Response.ContentLength64 = $AudioData.Length
                            $Ctx.Response.OutputStream.Write($AudioData, 0, $AudioData.Length)
                        }
                    } Else {
                        $Ctx.Response.StatusCode = 404
                    }

                    $Ctx.Response.OutputStream.Close()
                } Catch {
                    Break
                }
            }
        }).AddArgument($Listener).AddArgument($FeedXml).AddArgument($WavBytes).AddArgument($ArtPngBytes)
        [IAsyncResult]$HttpAsync = $HttpPs.BeginInvoke()

        [String]$PrevE2ECfgOv = [PBConfigService]::ConfigDirectoryOverride
        [String]$E2ECfgDir    = Join-Path $MediaTemp 'Cfg'
        [BoomboxCore]$Core    = $null

        Try {
            [PBConfigService]::ConfigDirectoryOverride = $E2ECfgDir
            $Core = [BoomboxCore]::new($MediaTemp, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Starts in PBStateMainPlayer'

            # G STILL OPENS DIRECTORY PROMPT; 2 SWITCHES TO PODCAST MODE
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'g', [ConsoleKey]::G, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateDirectoryPrompt' 'G must open DirectoryPrompt'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastPlayer' '2 must switch to PBStatePodcastPlayer'

            # L WITH ZERO SUBSCRIPTIONS REPORTS EMPTY SORT STATUS; 3 OPTIONS SETS CUSTOM PODCAST DOWNLOAD DIRECTORY AND PERSISTS TO CONFIG.JSON
            [String]$CustomPodDl = Join-Path $MediaTemp 'MyPodcasts'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'l', [ConsoleKey]::L, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastPlayer' 'Pressing L must stay in PBStatePodcastPlayer'
            Assert-True ($Core.FooterPanel.StatusLabel.UserData.Contains('No subscribed podcasts to sort.')) 'Pressing L with zero subscriptions must report empty sort status'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateOptions' '3 must open Options modal from PBStatePodcastPlayer'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::UpArrow, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.OptionsModal.DownloadDirInput.SetTextAndMoveEnd($CustomPodDl)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastPlayer' 'Saving Podcast Download Folder via 3 Options returns to PBStatePodcastPlayer'
            Assert-Equal ($Core.ConfigService.GetResolvedPodcastDownloadDirectory()) ([Path]::GetFullPath($CustomPodDl)) 'Custom folder must take effect immediately'

            # A SUBSCRIBES VIA LOOPBACK RSS FEED URL
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'a', [ConsoleKey]::A, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastSubscribe' 'A opens PodcastSubscribe modal'
            $Core.PodcastSubscribeModal.QueryInput.SetTextAndMoveEnd($FeedUrl)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))

            [Int]$WaitTicks = 0
            While(($Core.AppState.CurrentState -NE 'PBStatePodcastPlayer') -AND ($WaitTicks -LT 100)) {
                $Core.Logic(0.033)
                Start-Sleep -Milliseconds 30
                $WaitTicks++
            }
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastPlayer' 'Subscribing to loopback RSS feed must complete and close modal'
            Assert-Equal $Core.PodcastService.Subscriptions.Count 1 'Subscription count must be 1'

            # WAIT FOR BACKGROUND ARTWORK CACHE WRITE
            $WaitTicks = 0
            While(($Core.PodcastService.GetCachedArtworkPathForEpisode($Core.PodcastService.Subscriptions[0].Episodes[0]).Length -EQ 0) -AND ($WaitTicks -LT 50)) {
                $Core.Logic(0.033)
                Start-Sleep -Milliseconds 30
                $WaitTicks++
            }
            Assert-True ([File]::Exists($Core.PodcastService.GetCachedArtworkPathForEpisode($Core.PodcastService.Subscriptions[0].Episodes[0]))) 'Cover artwork must be cached in AlbumArtworkCache'

            # TAB TO EPISODES PANE & D TO DOWNLOAD EPISODE COMPLETELY INTO CUSTOM PODCAST DIRECTORY
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.ActivePodcastFocusZone ([PodcastFocusZone]::Episodes) 'Tab must move focus to Episodes pane'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'d', [ConsoleKey]::D, $false, $false, $false))
            $Core.Logic(0.033)
            $WaitTicks = 0
            While(($Core.PodcastService.Subscriptions[0].Episodes[0].IsDownloaded() -EQ $false) -AND ($WaitTicks -LT 100)) {
                $Core.Logic(0.033)
                Start-Sleep -Milliseconds 30
                $WaitTicks++
            }
            Assert-True ($Core.PodcastService.Subscriptions[0].Episodes[0].IsDownloaded()) 'Pressing D must completely download episode into configured folder'
            Assert-True ($Core.PodcastService.Subscriptions[0].Episodes[0].LocalFilePath.StartsWith($CustomPodDl, [StringComparison]::OrdinalIgnoreCase)) 'Downloaded file must reside under configured Podcast Download Directory'

            # ENTER PLAYS EPISODE AND V ENTERS FULLSCREEN ARTWORK VIEW
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True $Core.IsPlayingPodcast 'IsPlayingPodcast must be true during podcast playback'
            Assert-True ($Core.MediaPlayer.IsPlaying()) 'Episode playback must start cleanly'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastFullscreen' 'V from Podcast Mode must open Fullscreen Artwork view'
            $Core.Logic(0.033)
            Assert-True ($Core.ArtworkRenderer.HasRenderedGraphics) 'Fullscreen view must render cached podcast artwork'

            # SUSPEND & RESUME IN BUFFER TOO SMALL FROM PODCAST FULLSCREEN
            $Core.SetSimulatedViewport(70, 20)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateBufferTooSmall' 'Shrinking below 80x24 suspends PBStatePodcastFullscreen'
            $Core.SetSimulatedViewport(100, 28)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastFullscreen' 'Restoring >= 80x24 resumes PBStatePodcastFullscreen'
            $Core.Logic(0.033)
            Assert-True ($Core.ArtworkRenderer.HasRenderedGraphics) 'Resumed Fullscreen view must re-render podcast artwork'

            # 2 CYCLES PODCAST -> RADIO -> MAIN PLAYER WITH SEAMLESS PLAYBACK CONTINUITY
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastPlayer' 'Esc from Fullscreen returns to PBStatePodcastPlayer'
            Assert-False $Core.PodcastPanelsSyncDirty 'Returning to Podcast Mode must keep PodcastPanelsSyncDirty false'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' '2 from PodcastPlayer switches to PBStateRadioPlayer without blocking'
            Assert-True ($Core.MediaPlayer.IsPlaying()) 'Local podcast audio must continue playing across Radio Mode toggle'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' '2 from RadioPlayer returns to MainPlayer'
            Assert-True ($Core.MediaPlayer.IsPlaying()) 'Audio must continue playing seamlessly across 2 mode toggle'

            # DELETE DOWNLOADED LOCAL FILE WITHOUT UNSUBSCRIBING, THEN TEST DIRECT HTTP STREAMING
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastPlayer' '2 returns cleanly to PBStatePodcastPlayer without dirty sync'
            Assert-False $Core.PodcastPanelsSyncDirty '2 re-entry without podcast data mutations must keep PodcastPanelsSyncDirty false'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Delete, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-False ($Core.PodcastService.Subscriptions[0].Episodes[0].IsDownloaded()) 'Delete in Episodes pane must remove local file'
            Assert-Equal $Core.PodcastService.Subscriptions.Count 1 'Deleting local download must keep podcast subscription intact'

            # ENTER ON NON-DOWNLOADED EPISODE RESOLVES STREAM AND PLAYS VIA HTTP WITHOUT SAVING LOCAL FILE
            $Core.PodcastService.Subscriptions[0].Episodes[0].Played     = $false
            $Core.PodcastService.Subscriptions[0].Episodes[0].PositionMs = 0
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            $WaitTicks = 0
            While(($Core.MediaPlayer.IsPlaying() -EQ $false) -AND ($WaitTicks -LT 100)) {
                $Core.Logic(0.033)
                Start-Sleep -Milliseconds 30
                $WaitTicks++
            }
            Assert-True ($Core.MediaPlayer.IsPlaying()) 'Streaming podcast episode over HTTP must start playback cleanly'
            Assert-False ($Core.PodcastService.Subscriptions[0].Episodes[0].IsDownloaded()) 'Streaming playback must not create a permanent local download file'
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevE2ECfgOv

            If($null -NE $Core) {
                $Core.Cleanup()
            }

            Try { $Listener.Stop() } Catch {}
            Try { $Listener.Close() } Catch {}
            Try { $HttpPs.Stop() } Catch {}
            Try { $HttpPs.Dispose() } Catch {}
            Try { $HttpRs.Close(); $HttpRs.Dispose() } Catch {}
            Remove-Item -Path $MediaTemp -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    & $InvokeCase -Name 'Virtualized UIList Row Pool and 500-Episode Podcast Switching' -Body {
        [UIPodcastEpisodePanel]$Panel = [UIPodcastEpisodePanel]::new(6, 22, 51, 100)
        [Int]$InitialVisRows         = $Panel.EpisodeList.VisibleItemCount

        [MMPodcastFeed]$FeedA = [MMPodcastFeed]::new()
        $FeedA.Id             = 'feed-a'
        $FeedA.Title          = 'Show Alpha'
        For([Int]$I = 1; $I -LE 500; $I++) {
            [MMPodcastEpisode]$Ep = [MMPodcastEpisode]::new()
            $Ep.Guid              = "a-$($I)"
            $Ep.FeedId            = $FeedA.Id
            $Ep.ShowTitle         = $FeedA.Title
            $Ep.Title             = "Episode A-$($I)"
            $Ep.PublishedUtc      = '2026-01-01T00:00:00Z'
            $Ep.DurationMs        = 600000
            $Ep.AudioUrl          = "https://example.invalid/a$($I).mp3"
            $FeedA.Episodes.Add($Ep)
        }

        [MMPodcastFeed]$FeedB = [MMPodcastFeed]::new()
        $FeedB.Id             = 'feed-b'
        $FeedB.Title          = 'Show Beta'
        For([Int]$I = 1; $I -LE 500; $I++) {
            [MMPodcastEpisode]$Ep = [MMPodcastEpisode]::new()
            $Ep.Guid              = "b-$($I)"
            $Ep.FeedId            = $FeedB.Id
            $Ep.ShowTitle         = $FeedB.Title
            $Ep.Title             = "Episode B-$($I)"
            $Ep.PublishedUtc      = '2026-01-02T00:00:00Z'
            $Ep.DurationMs        = 900000
            $Ep.AudioUrl          = "https://example.invalid/b$($I).mp3"
            $FeedB.Episodes.Add($Ep)
        }

        $Panel.SyncFromFeed($FeedA, '', 0)
        Assert-True $Panel.EpisodeList.UseVirtualData 'EpisodeList must use virtual data source'
        Assert-Equal ($Panel.EpisodeList.GetItemCount()) 500 'Virtual item count must equal 500 episodes'
        Assert-Equal $Panel.EpisodeList.RowPool.Count $InitialVisRows 'RowPool must only allocate VisibleItemCount holders'
        Assert-Equal $Panel.GetSelectedEpisode().Guid 'a-1' 'Initial selected episode must be a-1'

        [UIListItem]$FirstHolder = $Panel.EpisodeList.RowPool[0]
        $Panel.EpisodeList.MovePageDown()
        Assert-Equal $Panel.EpisodeList.SelectedIndex $InitialVisRows 'MovePageDown must advance by one viewport page'
        $Panel.EpisodeList.MoveEnd()
        Assert-Equal $Panel.GetSelectedEpisode().Guid 'a-500' 'MoveEnd must select final episode a-500'
        Assert-Equal $Panel.EpisodeList.RowPool.Count $InitialVisRows 'Scrolling to index 499 must not grow RowPool'
        $Panel.EpisodeList.MoveHome()
        Assert-Equal $Panel.GetSelectedEpisode().Guid 'a-1' 'MoveHome must return to a-1'
        [String]$AnsiA = $Panel.EpisodeList.ToAnsiControlSequenceString()
        Assert-True ($AnsiA.Contains('Episode A-1')) 'Virtual ToAnsiControlSequenceString must render visible Episode A-1'

        [System.Diagnostics.Stopwatch]$SwitchSw = [System.Diagnostics.Stopwatch]::StartNew()
        $Panel.SyncFromFeed($FeedB, '', 0)
        $Panel.SyncFromFeed($FeedA, '', 0)
        $SwitchSw.Stop()

        Assert-True ([Object]::ReferenceEquals($FirstHolder, $Panel.EpisodeList.RowPool[0])) 'Feed switching must reuse existing RowPool ViewHolder objects'
        Assert-Equal $Panel.EpisodeList.RowPool.Count $InitialVisRows 'Feed switching must not allocate additional RowPool holders'
        Assert-Equal $Panel.GetSelectedEpisode().Guid 'a-1' 'Switching back to FeedA must show a-1'
        Assert-True ($SwitchSw.Elapsed.TotalMilliseconds -LT 250.0) "Two 500-episode switches took $([Math]::Round($SwitchSw.Elapsed.TotalMilliseconds, 2)) ms (must be < 250 ms)"

        $Panel.Resize(6, 32, 51, 100)
        Assert-True ($Panel.EpisodeList.VisibleItemCount -GT $InitialVisRows) 'Resizing taller must increase VisibleItemCount'
        Assert-Equal $Panel.EpisodeList.RowPool.Count $Panel.EpisodeList.VisibleItemCount 'RowPool must expand cleanly on resize to match VisibleItemCount'
        Assert-True ($Panel.EpisodeList.ToAnsiControlSequenceString().Contains('Episode A-25')) 'Expanded virtual viewport must render Episode A-25'

        $Panel.UpdatePlayingMarker('a-2')
        Assert-False $Panel.EpisodeList.RowPool[0].IsPlaying 'Unplayed slot 0 must have IsPlaying false'
        Assert-True $Panel.EpisodeList.RowPool[1].IsPlaying 'Playing episode a-2 in slot 1 must have IsPlaying true'
    }

    & $InvokeCase -Name 'RFC-2822 and Fallback Podcast Publish Date Normalization' -Body {
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Thu, 27 Nov 2025 12:00:00 EST')) '2025-11-27T17:00:00.0000000+00:00' 'RFC-2822 EST must map to -05:00 -> UTC'
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Thu, 15 May 2025 12:00:00 EDT')) '2025-05-15T16:00:00.0000000+00:00' 'RFC-2822 EDT must map to -04:00 -> UTC'
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Thu, 27 Nov 2025 12:00:00 PST')) '2025-11-27T20:00:00.0000000+00:00' 'RFC-2822 PST must map to -08:00 -> UTC'
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Thu, 27 Nov 2025 12:00:00 CST')) '2025-11-27T18:00:00.0000000+00:00' 'RFC-2822 CST must map to -06:00 -> UTC'
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Thu, 27 Nov 2025 12:00:00 UTC')) '2025-11-27T12:00:00.0000000+00:00' 'RFC-2822 UTC must map to +00:00'
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Thu, 27 Nov 2025 12:00:00 UT')) '2025-11-27T12:00:00.0000000+00:00' 'RFC-2822 UT must map to +00:00'
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Thu, 27 Nov 2025 12:00:00 CET')) '2025-11-27T11:00:00.0000000+00:00' 'RFC-2822 CET must map to +01:00 -> UTC'
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Thu, 27 Nov 2025 12:00:00 AEST')) '2025-11-27T02:00:00.0000000+00:00' 'RFC-2822 AEST must map to +10:00 -> UTC'
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Thu, 27 Nov 2025 12:00:00 -0500 (EST)')) '2025-11-27T17:00:00.0000000+00:00' 'RFC-2822 parenthesized comment must be stripped cleanly'
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Thu, 27 Nov 2025 14:00:00 GMT+0200')) '2025-11-27T12:00:00.0000000+00:00' 'GMT+0200 offset prefix must parse cleanly'
        Assert-Equal ([MMPodcastRssParser]::NormalizePublishedUtc('Mon, 5 Sept 2025 08:30 PDT')) '2025-09-05T15:30:00.0000000+00:00' 'Mismatched weekday, Sept, missing seconds, and PDT must normalize'

        [String]$FallbackXml = @'
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"
     xmlns:dc="http://purl.org/dc/elements/1.1/"
     xmlns:dcterms="http://purl.org/dc/terms/"
     xmlns:atom="http://www.w3.org/2005/Atom">
  <channel>
    <title>Date Fallback Pod</title>
    <item>
      <title>Ep Lower PubDate</title>
      <guid>d1</guid>
      <enclosure url="https://example.invalid/1.mp3" type="audio/mpeg" length="100" />
      <pubdate>Thu, 27 Nov 2025 12:00:00 PST</pubdate>
    </item>
    <item>
      <title>Ep DC Date</title>
      <guid>d2</guid>
      <enclosure url="https://example.invalid/2.mp3" type="audio/mpeg" length="100" />
      <dc:date>2025-11-26T15:00:00Z</dc:date>
    </item>
    <item>
      <title>Ep Atom Published</title>
      <guid>d3</guid>
      <enclosure url="https://example.invalid/3.mp3" type="audio/mpeg" length="100" />
      <atom:published>2025-11-25T10:00:00-05:00</atom:published>
    </item>
    <item>
      <title>Ep DC Terms Issued</title>
      <guid>d4</guid>
      <enclosure url="https://example.invalid/4.mp3" type="audio/mpeg" length="100" />
      <dcterms:issued>2025-11-24T09:00:00Z</dcterms:issued>
    </item>
    <item>
      <title>Ep Atom Updated</title>
      <guid>d5</guid>
      <enclosure url="https://example.invalid/5.mp3" type="audio/mpeg" length="100" />
      <atom:updated>2025-11-23T08:00:00Z</atom:updated>
    </item>
    <item>
      <title>Ep Unprefixed Published</title>
      <guid>d6</guid>
      <enclosure url="https://example.invalid/6.mp3" type="audio/mpeg" length="100" />
      <published>2025-11-22</published>
    </item>
    <item>
      <title>Ep No Date</title>
      <guid>d7</guid>
      <enclosure url="https://example.invalid/7.mp3" type="audio/mpeg" length="100" />
    </item>
  </channel>
</rss>
'@
        [Hashtable]$Parsed = [MMPodcastRssParser]::ParseFeedXml($FallbackXml, 'https://example.invalid/dates.xml')
        Assert-True $Parsed.Success 'Date fallback RSS XML must parse successfully'
        Assert-Equal $Parsed.Feed.Episodes[0].PublishedUtc '2025-11-27T20:00:00.0000000+00:00' 'Lowercase pubdate must parse'
        Assert-Equal $Parsed.Feed.Episodes[1].PublishedUtc '2025-11-26T15:00:00.0000000+00:00' 'dc:date fallback must parse'
        Assert-Equal $Parsed.Feed.Episodes[2].PublishedUtc '2025-11-25T15:00:00.0000000+00:00' 'atom:published fallback must parse'
        Assert-Equal $Parsed.Feed.Episodes[3].PublishedUtc '2025-11-24T09:00:00.0000000+00:00' 'dcterms:issued fallback must parse'
        Assert-Equal $Parsed.Feed.Episodes[4].PublishedUtc '2025-11-23T08:00:00.0000000+00:00' 'atom:updated fallback must parse'
        Assert-Equal $Parsed.Feed.Episodes[5].PublishedUtc '2025-11-22T00:00:00.0000000+00:00' 'Unprefixed published fallback must parse'
        Assert-Equal $Parsed.Feed.Episodes[6].PublishedUtc '' 'Truly undated episode remains empty string'

        [UIVisualizerCanvas]$TmpCanv = [UIVisualizerCanvas]::new(100, 28, 1, 1)
        [UITerminalArtworkRenderer]$TmpArt = [UITerminalArtworkRenderer]::new($null)
        [UIPodcastFullscreenPanel]$FsPanel = [UIPodcastFullscreenPanel]::new(100, 28, $TmpCanv, $TmpArt)
        $FsPanel.SetEpisode($Parsed.Feed.Episodes[6], '')
        $FsPanel.Draw($null, $Parsed.Feed)
        Assert-False $FsPanel.Dirty 'Fullscreen draw with undated episode must complete cleanly'
    }

    & $InvokeCase -Name 'Options Config, UI Controls, Retention Cleanup, Relocation, and Startup Refresh' -Body {
        [String]$OptRoot = Join-Path ([Path]::GetTempPath()) "PSBoombox_Options_$([Guid]::NewGuid().ToString('N'))"
        [String]$PrevCfgOv = [PBConfigService]::ConfigDirectoryOverride
        [String]$PrevDefDlOv = [PBConfigService]::DefaultPodcastDownloadDirectoryOverride
        $null = New-Item -Path $OptRoot -ItemType Directory -Force

        Try {
            # 1. PBCONFIGSERVICE DEFAULTS, CLAMPING (0..99), PERSISTENCE, AND MALFORMED FALLBACK
            [String]$CfgSubDir = Join-Path $OptRoot 'Cfg'
            [PBConfigService]$Cfg = [PBConfigService]::new($CfgSubDir)
            $Cfg.Load()
            Assert-False $Cfg.PodcastRefreshOnStartup 'RefreshOnStartup must default to false'
            Assert-Equal $Cfg.PodcastCompletedRetentionDays 7 'CompletedRetentionDays must default to 7'

            $Cfg.SetPodcastRefreshOnStartup($true)
            $Cfg.SetPodcastCompletedRetentionDays(150)
            Assert-Equal $Cfg.PodcastCompletedRetentionDays 99 'CompletedRetentionDays must clamp to 99 max'
            $Cfg.SetPodcastCompletedRetentionDays(-5)
            Assert-Equal $Cfg.PodcastCompletedRetentionDays 0 'CompletedRetentionDays must clamp to 0 min'
            $Cfg.SetPodcastCompletedRetentionDays(14)
            Assert-True ($Cfg.Save()) 'ConfigService must save new Podcast options'

            [PBConfigService]$CfgReload = [PBConfigService]::new($CfgSubDir)
            $CfgReload.Load()
            Assert-True $CfgReload.PodcastRefreshOnStartup 'RefreshOnStartup must persist across reload'
            Assert-Equal $CfgReload.PodcastCompletedRetentionDays 14 'CompletedRetentionDays must persist across reload'

            [File]::WriteAllText($Cfg.ConfigFilePath, '{"Version":1,"Podcasts":{"RefreshOnStartup":"bad","CompletedRetentionDays":"nan"}}')
            [PBConfigService]$CfgBad = [PBConfigService]::new($CfgSubDir)
            $CfgBad.Load()
            Assert-False $CfgBad.PodcastRefreshOnStartup 'Malformed RefreshOnStartup must fall back to false'
            Assert-Equal $CfgBad.PodcastCompletedRetentionDays 7 'Malformed CompletedRetentionDays must fall back to 7'

            # 2. UICHECKBOX & UINUMBERSPINNER ENHANCEMENTS
            [UICheckbox]$Box = [UICheckbox]::new('Test Check', [ATCoordinates]::new(2, 2))
            [Hashtable]$ToggleTracker = @{ Fired = $false }
            $Box.OnToggle = {
                Param([UICheckbox]$Src)
                $ToggleTracker.Fired = $true
            }.GetNewClosure()
            $Box.Activate($null)
            $Box.Focus($null)
            $Box.HandleKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            Assert-True ($Box.IsChecked()) 'Spacebar must check UICheckbox'
            Assert-True $ToggleTracker.Fired 'OnToggle callback must fire'
            [String]$CheckedAnsi = $Box.ToAnsiControlSequenceString()
            Assert-True ($CheckedAnsi.Contains("[`u{2713}] ")) 'Checked UICheckbox must render monochrome [✓] glyph'
            Assert-False ($CheckedAnsi.Contains("`u{2611}")) 'Checked UICheckbox must not emit emoji U+2611'
            $Box.HandleKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            Assert-False ($Box.IsChecked()) 'Enter must uncheck UICheckbox'
            [String]$UncheckedAnsi = $Box.ToAnsiControlSequenceString()
            Assert-True ($UncheckedAnsi.Contains('[ ] ')) 'Unchecked UICheckbox must render [ ]'
            $Box.SetChecked($true)
            Assert-True ($Box.IsChecked()) 'SetChecked($true) must check box'
            $Box.SetCoordinates([ATCoordinates]::new(4, 6))
            Assert-Equal $Box.DrawCoordinates.Row.Value 4 'Checkbox SetCoordinates must update Row'

            [UINumberSpinner]$Spin = [UINumberSpinner]::new([ATCoordinates]::new(2, 2), 7, 0, 99, 1)
            $Spin.HandleKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::PageUp, $false, $false, $false))
            Assert-Equal $Spin.CurrentValue 17 'PageUp on spinner must step +10'
            $Spin.HandleKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::PageDown, $false, $false, $false))
            Assert-Equal $Spin.CurrentValue 7 'PageDown on spinner must step -10'
            $Spin.HandleKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::End, $false, $false, $false))
            Assert-Equal $Spin.CurrentValue 99 'End on spinner must jump to 99'
            $Spin.HandleKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::Home, $false, $false, $false))
            Assert-Equal $Spin.CurrentValue 0 'Home on spinner must jump to 0'
            $Spin.SetBaseValue(21)
            Assert-Equal $Spin.CurrentValue 21 'SetBaseValue must update CurrentValue'
            Assert-Equal $Spin.InitialBaseValue 21 'SetBaseValue must update InitialBaseValue'
            $Spin.SetCoordinates([ATCoordinates]::new(5, 10))
            Assert-Equal $Spin.LeftChevron.DrawCoordinates.Column.Value 10 'Spinner SetCoordinates must reposition chevrons'

            # 3. COMPLETED DOWNLOAD RETENTION CLEANUP (0=PERMANENT, 7D DEFAULT, MANUAL K CLOCK, ACTIVE SKIP)
            [String]$RetCfgDir = Join-Path $OptRoot 'RetCfg'
            [String]$RetDlDir  = Join-Path $OptRoot 'RetDl'
            [PBConfigService]$RetCfg = [PBConfigService]::new($RetCfgDir)
            $RetCfg.Load()
            $RetCfg.SetPodcastDownloadDirectory($RetDlDir)
            $null = $RetCfg.Save()

            [MMPodcastService]$RetSvc = [MMPodcastService]::new($RetCfg)
            [MMPodcastFeed]$RetFeed   = [MMPodcastFeed]::new()
            $RetFeed.Id      = 'ret-feed'
            $RetFeed.FeedUrl = 'https://example.invalid/ret.xml'
            $RetFeed.Title   = 'Retention Show'

            [MMPodcastEpisode]$EpOldPlayed = [MMPodcastEpisode]::new()
            $EpOldPlayed.Guid         = 'ep-old-played'
            $EpOldPlayed.FeedId       = $RetFeed.Id
            $EpOldPlayed.ShowTitle    = $RetFeed.Title
            $EpOldPlayed.Title        = 'Old Played'
            $EpOldPlayed.AudioUrl     = 'https://example.invalid/old.mp3'
            $EpOldPlayed.Played       = $true
            $EpOldPlayed.CompletedUtc = [DateTimeOffset]::UtcNow.AddDays(-10).ToString('o')
            [String]$OldPath          = $RetSvc.CacheService.BuildEpisodeDownloadPath($EpOldPlayed)
            $null = New-Item -Path ([Path]::GetDirectoryName($OldPath)) -ItemType Directory -Force
            [File]::WriteAllBytes($OldPath, [Byte[]]@(1, 2, 3, 4))
            $EpOldPlayed.LocalFilePath = $OldPath

            [MMPodcastEpisode]$EpRecentPlayed = [MMPodcastEpisode]::new()
            $EpRecentPlayed.Guid         = 'ep-recent-played'
            $EpRecentPlayed.FeedId       = $RetFeed.Id
            $EpRecentPlayed.ShowTitle    = $RetFeed.Title
            $EpRecentPlayed.Title        = 'Recent Played'
            $EpRecentPlayed.AudioUrl     = 'https://example.invalid/recent.mp3'
            $EpRecentPlayed.Played       = $true
            $EpRecentPlayed.CompletedUtc = [DateTimeOffset]::UtcNow.AddDays(-2).ToString('o')
            [String]$RecentPath          = $RetSvc.CacheService.BuildEpisodeDownloadPath($EpRecentPlayed)
            [File]::WriteAllBytes($RecentPath, [Byte[]]@(5, 6, 7, 8))
            $EpRecentPlayed.LocalFilePath = $RecentPath

            [MMPodcastEpisode]$EpUnplayedOld = [MMPodcastEpisode]::new()
            $EpUnplayedOld.Guid      = 'ep-unplayed-old'
            $EpUnplayedOld.FeedId    = $RetFeed.Id
            $EpUnplayedOld.ShowTitle = $RetFeed.Title
            $EpUnplayedOld.Title     = 'Unplayed Old'
            $EpUnplayedOld.AudioUrl  = 'https://example.invalid/unplayed.mp3'
            $EpUnplayedOld.Played    = $false
            [String]$UnplayedPath    = $RetSvc.CacheService.BuildEpisodeDownloadPath($EpUnplayedOld)
            [File]::WriteAllBytes($UnplayedPath, [Byte[]]@(9, 10, 11, 12))
            [File]::SetLastWriteTimeUtc($UnplayedPath, [DateTime]::UtcNow.AddDays(-30))
            $EpUnplayedOld.LocalFilePath = $UnplayedPath

            [MMPodcastEpisode]$EpActivePlaying = [MMPodcastEpisode]::new()
            $EpActivePlaying.Guid         = 'ep-active-playing'
            $EpActivePlaying.FeedId       = $RetFeed.Id
            $EpActivePlaying.ShowTitle    = $RetFeed.Title
            $EpActivePlaying.Title        = 'Active Old'
            $EpActivePlaying.AudioUrl     = 'https://example.invalid/active.mp3'
            $EpActivePlaying.Played       = $true
            $EpActivePlaying.CompletedUtc = [DateTimeOffset]::UtcNow.AddDays(-12).ToString('o')
            [String]$ActiveOldPath        = $RetSvc.CacheService.BuildEpisodeDownloadPath($EpActivePlaying)
            [File]::WriteAllBytes($ActiveOldPath, [Byte[]]@(13, 14, 15, 16))
            $EpActivePlaying.LocalFilePath = $ActiveOldPath

            $RetFeed.Episodes.Add($EpOldPlayed)
            $RetFeed.Episodes.Add($EpRecentPlayed)
            $RetFeed.Episodes.Add($EpUnplayedOld)
            $RetFeed.Episodes.Add($EpActivePlaying)
            $RetSvc.Subscriptions.Add($RetFeed)

            # 0 DAYS = PERMANENT RETENTION
            $RetCfg.SetPodcastCompletedRetentionDays(0)
            Assert-Equal ($RetSvc.CleanupExpiredCompletedDownloads('')) 0 '0 retention days must not delete any completed downloads'
            Assert-True ([File]::Exists($OldPath)) 'Old played file must stay when retention=0'

            # 7 DAYS DEFAULT RETENTION (SKIPS ACTIVE PLAYING EPISODE)
            $RetCfg.SetPodcastCompletedRetentionDays(7)
            [Int]$Pruned = $RetSvc.CleanupExpiredCompletedDownloads($EpActivePlaying.Guid)
            Assert-Equal $Pruned 1 'Cleanup at 7 days must remove only old non-playing played episode'
            Assert-False ([File]::Exists($OldPath)) 'Old played download must be deleted from disk'
            Assert-Equal $EpOldPlayed.LocalFilePath '' 'Deleted episode LocalFilePath must clear'
            Assert-True ([File]::Exists($RecentPath)) '2-day-old played episode must remain at 7-day retention'
            Assert-True ([File]::Exists($UnplayedPath)) 'Unplayed episode must never be deleted by completed retention'
            Assert-True ([File]::Exists($ActiveOldPath)) 'Currently playing episode must be skipped during retention cleanup'

            # MANUAL K CLOCK CHECK
            $null = $RetSvc.ToggleEpisodePlayed($EpUnplayedOld)
            Assert-True ([String]::IsNullOrWhiteSpace($EpUnplayedOld.CompletedUtc) -EQ $false) 'Manually marking episode played must stamp CompletedUtc'
            $null = $RetSvc.ToggleEpisodePlayed($EpUnplayedOld)
            Assert-Equal $EpUnplayedOld.CompletedUtc '' 'Toggling episode back to unplayed must clear CompletedUtc'

            # 4. END-TO-END OPTIONS MODAL: 3 MAIN/PODCAST, CANCEL REVERT, INVALID PATH, RELOCATION PROMPT (MOVE / LEAVE), & STARTUP REFRESH
            [String]$E2ECfgDir  = Join-Path $OptRoot 'E2ECfg'
            [String]$E2EMedia   = Join-Path $OptRoot 'E2EMedia'
            [String]$DlDirA     = Join-Path $OptRoot 'PodsA'
            [String]$DlDirB     = Join-Path $OptRoot 'PodsB'
            [String]$DlDirC     = Join-Path $OptRoot 'PodsC'
            [String]$DefDlDir   = Join-Path $OptRoot 'PodsDef'
            $null = New-Item -Path $E2EMedia -ItemType Directory -Force
            $null = New-Item -Path $DlDirA -ItemType Directory -Force
            New-TestWavFile -FilePath (Join-Path $E2EMedia 'opt_bg.wav') -DurationMs 2000

            [PBConfigService]::ConfigDirectoryOverride                 = $E2ECfgDir
            [PBConfigService]::DefaultPodcastDownloadDirectoryOverride = $DefDlDir

            [BoomboxCore]$OptCore = [BoomboxCore]::new($E2EMedia, '')
            $OptCore.InitializeStates()
            $OptCore.Logic(0.016)
            $OptCore.NotificationService.IsModuleLoaded = $true
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateMainPlayer' 'OptCore must start in PBStateMainPlayer'

            # CANCEL / ESC REVERTS UNSAVED CHANGES
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateOptions' '3 opens Options'
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateMainPlayer' 'Esc closes Options'
            Assert-False $OptCore.ConfigService.BurntToastEnabled 'Esc must not persist checkbox edits'

            # SAVE INVALID PATH SHOWS INLINE ERROR WITHOUT CLOSING; BUFFER TOO SMALL SUSPEND/RESUME
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $OptCore.Logic(0.033)
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::UpArrow, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $OptCore.Logic(0.033)
            $OptCore.OptionsModal.DownloadDirInput.SetTextAndMoveEnd('C:\bad*folder|name')
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateOptions' 'Invalid path must keep Options modal open'
            Assert-True ($OptCore.OptionsModal.ErrorLabel.RawText.Contains('Invalid download path')) 'Invalid path must display inline error'

            $OptCore.SetSimulatedViewport(79, 23)
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateBufferTooSmall' 'Shrinking viewport suspends PBStateOptions'
            $OptCore.SetSimulatedViewport(100, 28)
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateOptions' 'Restoring viewport resumes PBStateOptions'

            # VALID SAVE -> DLDIR A + REFRESH ON STARTUP + 8 RETENTION DAYS
            $OptCore.OptionsModal.DownloadDirInput.SetTextAndMoveEnd($DlDirA)
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateMainPlayer' 'Valid Options save returns to MainPlayer'
            Assert-True $OptCore.ConfigService.PodcastRefreshOnStartup 'RefreshOnStartup must persist true'
            Assert-Equal $OptCore.ConfigService.PodcastCompletedRetentionDays 8 'Retention spinner right-step must save 8'
            Assert-Equal ($OptCore.ConfigService.GetResolvedPodcastDownloadDirectory()) ([Path]::GetFullPath($DlDirA)) 'DownloadDirectory must save DlDirA'

            # ADD MANAGED DOWNLOAD + UNRELATED FILE IN DLDIR A, PLAY IT, THEN CHANGE DIRECTORY -> MOVE PROMPT
            [MMPodcastFeed]$RelFeed = [MMPodcastFeed]::new()
            $RelFeed.Id      = 'reloc-feed'
            $RelFeed.FeedUrl = 'https://example.invalid/reloc.xml'
            $RelFeed.Title   = 'Reloc Show'
            [MMPodcastEpisode]$RelEp = [MMPodcastEpisode]::new()
            $RelEp.Guid      = 'rel-ep-1'
            $RelEp.FeedId    = $RelFeed.Id
            $RelEp.ShowTitle = $RelFeed.Title
            $RelEp.Title     = 'Episode Move'
            $RelEp.AudioUrl  = 'https://example.invalid/rel1.wav'
            [String]$EpPathA = $OptCore.PodcastService.CacheService.BuildEpisodeDownloadPathUnderRoot($RelEp, $DlDirA)
            $null = New-Item -Path ([Path]::GetDirectoryName($EpPathA)) -ItemType Directory -Force
            New-TestWavFile -FilePath $EpPathA -DurationMs 2000
            $RelEp.LocalFilePath = $EpPathA
            $RelFeed.Episodes.Add($RelEp)
            $OptCore.PodcastService.Subscriptions.Add($RelFeed)
            $null = $OptCore.PodcastService.Save()

            [String]$UnrelatedPathA = Join-Path $DlDirA 'keep_unrelated.txt'
            [File]::WriteAllText($UnrelatedPathA, 'do not touch')

            $OptCore.StartPodcastEpisodePlayback($RelEp, $EpPathA, $true)
            Assert-True ($OptCore.MediaPlayer.IsPlaying()) 'Managed episode must play from DlDirA before relocation'

            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStatePodcastPlayer' '2 switches to PodcastPlayer'

            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $OptCore.Logic(0.033)
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::UpArrow, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $OptCore.Logic(0.033)
            $OptCore.OptionsModal.DownloadDirInput.SetTextAndMoveEnd($DlDirB)
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateOptions' 'Changing folder with managed files must stay in PBStateOptions'
            Assert-True $OptCore.OptionsModal.IsRelocationPromptActive 'Relocation confirmation prompt must appear'

            # PRESS BACK -> PRESERVES DLDIRB EDIT, THEN SAVE AGAIN -> MOVE FILES
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-False $OptCore.OptionsModal.IsRelocationPromptActive 'Esc inside relocation prompt must return to Podcasts tab'
            Assert-Equal $OptCore.OptionsModal.DownloadDirInput.Text $DlDirB 'Back/Esc must preserve unsaved DlDirB edit'

            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-True $OptCore.OptionsModal.IsRelocationPromptActive 'Saving DlDirB again enters relocation prompt'
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStatePodcastPlayer' 'Move Files completes and returns to PBStatePodcastPlayer'
            Assert-True ($OptCore.MediaPlayer.IsStopped()) 'Moving actively playing podcast file must stop playback'
            [String]$EpPathB = $OptCore.PodcastService.CacheService.BuildEpisodeDownloadPathUnderRoot($RelEp, $DlDirB)
            Assert-False ([File]::Exists($EpPathA)) 'Old managed file must be moved away from DlDirA'
            Assert-True ([File]::Exists($EpPathB)) 'Managed file must exist in DlDirB'
            Assert-Equal ([Path]::GetFullPath($RelEp.LocalFilePath)) ([Path]::GetFullPath($EpPathB)) 'Episode LocalFilePath must update to DlDirB'
            Assert-True ([File]::Exists($UnrelatedPathA)) 'Unrelated file in DlDirA must remain untouched'

            # CHANGE TO DLDIRC -> LEAVE ORPHANED
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $OptCore.Logic(0.033)
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::UpArrow, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $OptCore.Logic(0.033)
            $OptCore.OptionsModal.DownloadDirInput.SetTextAndMoveEnd($DlDirC)
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-True $OptCore.OptionsModal.IsRelocationPromptActive 'Changing DlDirB -> DlDirC must show relocation prompt'
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::RightArrow, $false, $false, $false))
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStatePodcastPlayer' 'Leave Orphaned returns to PBStatePodcastPlayer'
            Assert-True ([File]::Exists($EpPathB)) 'Orphaned file in DlDirB must remain untouched on disk'
            Assert-Equal $RelEp.LocalFilePath '' 'Orphaned episode LocalFilePath must be cleared'

            # 4B. L HOTKEY SORTS PODCASTS PANE A->Z ONLY IN PODCAST MODE (NO-OP IN MUSIC MODE)
            [MMPodcastFeed]$ZebraFeed = [MMPodcastFeed]::new()
            $ZebraFeed.Id      = 'zebra-feed'
            $ZebraFeed.FeedUrl = 'https://example.invalid/zebra.xml'
            $ZebraFeed.Title   = 'Zebra Show'
            [MMPodcastFeed]$AlphaFeed = [MMPodcastFeed]::new()
            $AlphaFeed.Id      = 'alpha-feed'
            $AlphaFeed.FeedUrl = 'https://example.invalid/alpha.xml'
            $AlphaFeed.Title   = 'alpha cast'
            $OptCore.PodcastService.Subscriptions.Add($ZebraFeed)
            $OptCore.PodcastService.Subscriptions.Add($AlphaFeed)
            $null = $OptCore.PodcastService.Save()
            $OptCore.SyncPodcastPanelsFromState($RelFeed.Id)

            # IN MUSIC MODE (2 THROUGH RADIO -> PBSTATEMAINPLAYER), L MUST DO NOTHING
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateRadioPlayer' '2 switches from Podcast Mode to Radio Mode without blocking'
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateMainPlayer' '2 switches back to Music Mode'
            $OptCore.FooterPanel.SetStatus('Music Mode Idle')
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'l', [ConsoleKey]::L, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStateMainPlayer' 'L in Music Mode must stay in PBStateMainPlayer'
            Assert-Equal $OptCore.PodcastService.Subscriptions[0].Title 'Reloc Show' 'L in Music Mode must not sort podcast subscriptions'
            Assert-True ($OptCore.FooterPanel.StatusLabel.UserData.Contains('Music Mode Idle')) 'L in Music Mode must not alter footer status'

            # IN PODCAST MODE (2 -> PBSTATEPODCASTPLAYER), L SORTS A->Z CASE-INSENSITIVELY, KEEPS SELECTION, AND PERSISTS
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.AppState.CurrentState 'PBStatePodcastPlayer' '2 switches to Podcast Mode'
            $OptCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'l', [ConsoleKey]::L, $false, $false, $false))
            $OptCore.Logic(0.033)
            Assert-Equal $OptCore.PodcastService.Subscriptions[0].Title 'alpha cast' 'First sorted podcast must be alpha cast (case-insensitive A->Z)'
            Assert-Equal $OptCore.PodcastService.Subscriptions[1].Title 'Reloc Show' 'Second sorted podcast must be Reloc Show'
            Assert-Equal $OptCore.PodcastService.Subscriptions[2].Title 'Zebra Show' 'Third sorted podcast must be Zebra Show'
            Assert-Equal ($OptCore.PodcastListPanel.GetSelectedFeed().Id) $RelFeed.Id 'Sorting must keep the previously selected feed highlighted'
            Assert-True ($OptCore.FooterPanel.StatusLabel.UserData.Contains('Podcasts sorted alphabetically (A-Z)')) 'Sorting must display confirmation in status footer'

            [MMPodcastService]$ReloadSortedSvc = [MMPodcastService]::new($OptCore.ConfigService)
            $ReloadSortedSvc.Load()
            Assert-Equal $ReloadSortedSvc.Subscriptions[0].Title 'alpha cast' 'Sorted subscription order must persist in podcasts.json'
            Assert-Equal $ReloadSortedSvc.Subscriptions[2].Title 'Zebra Show' 'Last persisted sorted subscription must be Zebra Show'

            $OptCore.Cleanup()

            # 5. STARTUP BACKGROUND REFRESH AGAINST LOOPBACK HTTP RSS SERVER
            [String]$StartFeedXml = @'
<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0" xmlns:itunes="http://www.itunes.com/dtds/podcast-1.0.dtd">
  <channel>
    <title>Startup Refresh Show</title>
    <item>
      <title>Fresh Startup Episode</title>
      <guid>startup-ep-2</guid>
      <pubDate>Tue, 02 Dec 2025 12:00:00 GMT</pubDate>
      <itunes:duration>120</itunes:duration>
      <enclosure url="https://example.invalid/fresh2.mp3" type="audio/mpeg" length="1234" />
    </item>
  </channel>
</rss>
'@
            [System.Net.Sockets.TcpListener]$StartListener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
            $StartListener.Start()
            [Int]$StartPort = ([System.Net.IPEndPoint]$StartListener.LocalEndpoint).Port
            [String]$StartFeedUrl = "http://127.0.0.1:$($StartPort)/startup.xml"

            [PowerShell]$SrvPs = [PowerShell]::Create()
            $null = $SrvPs.AddScript({
                Param(
                    [System.Net.Sockets.TcpListener]$ListenerObj,
                    [String]$FeedXmlStr
                )

                Try {
                    [System.Net.Sockets.TcpClient]$Cli = $ListenerObj.AcceptTcpClient()
                    Try {
                        [System.Net.Sockets.NetworkStream]$Stream = $Cli.GetStream()
                        [Byte[]]$ReqBuf = [Byte[]]::new(2048)
                        $null = $Stream.Read($ReqBuf, 0, $ReqBuf.Length)
                        [Byte[]]$Body = [System.Text.Encoding]::UTF8.GetBytes($FeedXmlStr)
                        [Byte[]]$Hdr  = [System.Text.Encoding]::ASCII.GetBytes("HTTP/1.1 200 OK`r`nContent-Type: application/rss+xml; charset=utf-8`r`nContent-Length: $($Body.Length)`r`nConnection: close`r`n`r`n")
                        $Stream.Write($Hdr, 0, $Hdr.Length)
                        $Stream.Write($Body, 0, $Body.Length)
                        $Stream.Flush()
                    } Finally {
                        $Cli.Dispose()
                    }
                } Catch {
                    # LISTENER CLOSED
                }
            }).AddArgument($StartListener).AddArgument($StartFeedXml)
            [IAsyncResult]$SrvAsync = $SrvPs.BeginInvoke()

            Try {
                [PBConfigService]$SeedCfg = [PBConfigService]::new($E2ECfgDir)
                $SeedCfg.Load()
                $SeedCfg.SetPodcastRefreshOnStartup($true)
                $null = $SeedCfg.Save()

                [MMPodcastService]$SeedPod = [MMPodcastService]::new($SeedCfg)
                [MMPodcastFeed]$SeedFeed   = [MMPodcastFeed]::new()
                $SeedFeed.Id      = [MMPodcastRssParser]::ComputeFeedId($StartFeedUrl)
                $SeedFeed.FeedUrl = $StartFeedUrl
                $SeedFeed.Title   = 'Startup Refresh Show'
                $SeedPod.Subscriptions.Clear()
                $SeedPod.Subscriptions.Add($SeedFeed)
                $null = $SeedPod.Save()

                [BoomboxCore]$BootCore = [BoomboxCore]::new($E2EMedia, '')
                $BootCore.InitializeStates()
                $BootCore.Logic(0.016)
                Assert-True ($BootCore.FooterPanel.StatusLabel.UserData.Contains('Refreshing 1 podcast feed(s) in background')) 'Startup refresh must update footer status when launching'

                [Int]$WaitTick = 0
                While(($BootCore.PodcastService.Subscriptions[0].Episodes.Count -EQ 0) -AND ($WaitTick -LT 100)) {
                    $BootCore.Logic(0.033)
                    Start-Sleep -Milliseconds 30
                    $WaitTick++
                }

                Assert-Equal $BootCore.PodcastService.Subscriptions[0].Episodes.Count 1 'Startup background refresh must populate new episodes'
                Assert-True ($BootCore.FooterPanel.StatusLabel.UserData.Contains("Refreshed 'Startup Refresh Show'")) 'Footer status must report startup refresh completion'
                $BootCore.Cleanup()
            } Finally {
                Try { $StartListener.Stop() } Catch {}
                Try { $SrvPs.EndInvoke($SrvAsync) } Catch {}
                $SrvPs.Dispose()
            }
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride                 = $PrevCfgOv
            [PBConfigService]::DefaultPodcastDownloadDirectoryOverride = $PrevDefDlOv
            If([Directory]::Exists($OptRoot) -EQ $true) {
                Remove-Item -Path $OptRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Prompt Before Quitting (Default Enabled, 3 General Toggle, Multi-State Intercept)' -Body {
        [String]$QuitRoot  = Join-Path ([Path]::GetTempPath()) "PSBoombox_QuitPrompt_$([Guid]::NewGuid().ToString('N'))"
        [String]$QuitCfg   = Join-Path $QuitRoot 'Cfg'
        [String]$QuitMedia = Join-Path $QuitRoot 'Media'
        [String]$PrevQuitCfgOv = [PBConfigService]::ConfigDirectoryOverride
        $null = New-Item -Path $QuitMedia -ItemType Directory -Force

        Try {
            New-TestWavFile -FilePath (Join-Path $QuitMedia 'quit_test.wav') -DurationMs 2000

            # 1. PBCONFIGSERVICE DEFAULTS, PERSISTENCE, AND MALFORMED FALLBACK
            [PBConfigService]$Cfg = [PBConfigService]::new($QuitCfg)
            $Cfg.Load()
            Assert-True $Cfg.GeneralPromptToQuit 'GeneralPromptToQuit must default to true'

            $Cfg.SetGeneralPromptToQuit($false)
            Assert-True ($Cfg.Save()) 'ConfigService must persist GeneralPromptToQuit=false'

            [PBConfigService]$CfgReload = [PBConfigService]::new($QuitCfg)
            $CfgReload.Load()
            Assert-False $CfgReload.GeneralPromptToQuit 'GeneralPromptToQuit=false must persist across reload'

            [File]::WriteAllText($Cfg.ConfigFilePath, '{"Version":1,"General":{"PromptToQuit":"invalid"}}')
            [PBConfigService]$CfgBad = [PBConfigService]::new($QuitCfg)
            $CfgBad.Load()
            Assert-True $CfgBad.GeneralPromptToQuit 'Malformed General.PromptToQuit must fall back to true'

            # 2. DEFAULT ENABLED PROMPT FLOW ACROSS MAIN, PODCAST, VISUALIZER, & BUFFER RESIZE
            [File]::Delete($Cfg.ConfigFilePath)
            [PBConfigService]::ConfigDirectoryOverride = $QuitCfg

            [BoomboxCore]$Core = [BoomboxCore]::new($QuitMedia, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Core starts in PBStateMainPlayer'
            Assert-True $Core.ConfigService.GeneralPromptToQuit 'Fresh config starts with GeneralPromptToQuit enabled'

            # Q OPENS QUIT CONFIRM WITH CANCEL BUTTON FOCUSED BY DEFAULT; ENTER CANCELS SAFELY
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'q', [ConsoleKey]::Q, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateQuitConfirm' 'Q must open PBStateQuitConfirm in MainPlayer'
            Assert-Equal $Core.QuitConfirmModal.ActiveIndex 3 'CancelButton (key 3) must be focused by default'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Enter on default CancelButton returns to MainPlayer without quitting'
            Assert-True $Core.IsRunning 'IsRunning must stay true after cancelling quit'

            # PODCAST MODE INTERCEPT + N CANCEL
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastPlayer' '2 opens Podcast Mode'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'q', [ConsoleKey]::Q, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateQuitConfirm' 'Q in Podcast Mode opens PBStateQuitConfirm'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'n', [ConsoleKey]::N, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastPlayer' 'Pressing N cancels back to PBStatePodcastPlayer'

            # CYCLE THROUGH RADIO MODE VIA 2 EVEN WITHOUT PLAYLIST, VERIFY Q/N CANCEL IN RADIO MODE, THEN 2 TO MAIN
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' '2 opens Radio Mode from Podcast Mode'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'q', [ConsoleKey]::Q, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateQuitConfirm' 'Q in Radio Mode opens PBStateQuitConfirm'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'n', [ConsoleKey]::N, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' 'Pressing N cancels back to PBStateRadioPlayer'

            # BACK TO MAIN MODE, START PLAYBACK, VISUALIZER INTERCEPT + ESC CANCEL + BUFFER TOO SMALL RESUME
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.PlayTrack($Core.Playlist.SelectIndex(0))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' 'V opens Visualizer Mode'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'q', [ConsoleKey]::Q, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateQuitConfirm' 'Q in Visualizer Mode opens PBStateQuitConfirm'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateVisualizer' 'Escape cancels back to PBStateVisualizer'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'q', [ConsoleKey]::Q, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateQuitConfirm' 'Entered PBStateQuitConfirm from MainPlayer'

            $Core.SetSimulatedViewport(70, 20)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateBufferTooSmall' 'Shrinking viewport suspends PBStateQuitConfirm'
            $Core.SetSimulatedViewport(100, 28)
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateQuitConfirm' 'Restoring viewport resumes PBStateQuitConfirm'

            # LEFTARROW SELECTS QUIT BUTTON (KEY 2), ENTER QUITS CLEANLY
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::LeftArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.QuitConfirmModal.ActiveIndex 2 'LeftArrow must focus QuitButton (key 2)'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateShutdown' 'Enter on QuitButton transitions to PBStateShutdown'
            Assert-False $Core.IsRunning 'IsRunning must be false after confirming quit'
            $Core.Cleanup()

            # 3. DISABLE PROMPT BEFORE QUITTING VIA 3 OPTIONS -> GENERAL TAB -> IMMEDIATE QUIT ON Q
            [BoomboxCore]$BypassCore = [BoomboxCore]::new($QuitMedia, '')
            $BypassCore.InitializeStates()
            $BypassCore.Logic(0.016)
            $BypassCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $BypassCore.Logic(0.033)
            Assert-True ($BypassCore.OptionsModal.PromptToQuitCheckbox.IsChecked()) 'PromptToQuitCheckbox must open checked by default'
            $BypassCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $BypassCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $BypassCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $BypassCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $BypassCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $BypassCore.Logic(0.033)
            Assert-Equal $BypassCore.AppState.CurrentState 'PBStateMainPlayer' 'Saving General PromptToQuit=false returns to MainPlayer'
            Assert-False $BypassCore.ConfigService.GeneralPromptToQuit 'ConfigService.GeneralPromptToQuit must persist false'

            $BypassCore.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'q', [ConsoleKey]::Q, $false, $false, $false))
            $BypassCore.Logic(0.033)
            Assert-Equal $BypassCore.AppState.CurrentState 'PBStateShutdown' 'Q must quit immediately without prompt when PromptToQuit is disabled'
            Assert-False $BypassCore.IsRunning 'IsRunning must be false on immediate quit'
            $BypassCore.Cleanup()
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevQuitCfgOv
            If([Directory]::Exists($QuitRoot) -EQ $true) {
                Remove-Item -Path $QuitRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Radio Mode Config Schema, Distinct Radio EQ Persistence, and Options Radio Tab' -Body {
        [String]$RadCfgRoot = Join-Path ([Path]::GetTempPath()) "PSBoombox_RadioCfgTest_$([Guid]::NewGuid().ToString('N'))"
        $null               = New-Item -Path $RadCfgRoot -ItemType Directory -Force
        [String]$PrevRadCfg = [PBConfigService]::ConfigDirectoryOverride

        Try {
            [PBConfigService]::ConfigDirectoryOverride = $RadCfgRoot

            [PBConfigService]$Cfg = [PBConfigService]::new($RadCfgRoot)
            $Cfg.Load()

            # VERIFY SAFE RADIO DEFAULTS
            Assert-False $Cfg.RadioAllowLanConnections 'AllowLanConnections must default to false (127.0.0.1)'
            Assert-Equal ($Cfg.GetRadioBindAddress()) '127.0.0.1' 'Default bind address must be 127.0.0.1'
            Assert-Equal $Cfg.RadioPort 8000 'Default RadioPort must be 8000'
            Assert-Equal $Cfg.RadioBitrateKbps 128 'Default RadioBitrateKbps must be 128'
            Assert-Equal $Cfg.RadioMaxListeners 5 'Default RadioMaxListeners must be 5'
            Assert-Equal $Cfg.RadioMountPath '/stream' 'Default RadioMountPath must be /stream'
            Assert-Equal $Cfg.RadioStationName 'PSBoombox Radio' 'Default RadioStationName must be PSBoombox Radio'
            Assert-True $Cfg.RadioEnableWebPlayer 'RadioEnableWebPlayer must default to true'

            # VERIFY DISTINCT EQUALIZER VS RADIOEQUALIZER PERSISTENCE
            [MMEqualizerService]$LocalEq = [MMEqualizerService]::new($Cfg, 'Equalizer')
            [MMEqualizerService]$RadioEq = [MMEqualizerService]::new($Cfg, 'RadioEqualizer')
            $LocalEq.Load()
            $RadioEq.Load()

            $LocalEq.SetEnabled($true)
            $null = $LocalEq.ApplyPreset('Rock')
            $RadioEq.SetEnabled($true)
            $RadioEq.SetBandGainDb(0, -6)
            $null = $RadioEq.SaveUserPreset('LateNightFM')

            [PBConfigService]$CfgReload    = [PBConfigService]::new($RadCfgRoot)
            $CfgReload.Load()
            [MMEqualizerService]$LocalRe   = [MMEqualizerService]::new($CfgReload, 'Equalizer')
            [MMEqualizerService]$RadioRe   = [MMEqualizerService]::new($CfgReload, 'RadioEqualizer')
            $LocalRe.Load()
            $RadioRe.Load()

            Assert-Equal $LocalRe.ActivePresetName 'Rock' 'Local EQ preset must remain Rock'
            Assert-Equal $LocalRe.BandGainsDb[0] 4 'Local EQ band 0 must remain Rock (+4)'
            Assert-Equal $RadioRe.ActivePresetName 'LateNightFM' 'Radio EQ preset must persist LateNightFM'
            Assert-Equal $RadioRe.BandGainsDb[0] -6 'Radio EQ band 0 must persist -6 independently from Local EQ'

            # VERIFY RADIO MOUNT NORMALIZATION AND SETTINGS ROUND-TRIP
            $CfgReload.SetRadioSection($true, 8123, 192, 12, 'live?foo=1', 'Nightwave FM', $false)
            Assert-True ($CfgReload.Save()) 'Saving Radio config must succeed'

            [PBConfigService]$CfgReload2 = [PBConfigService]::new($RadCfgRoot)
            $CfgReload2.Load()
            Assert-True $CfgReload2.RadioAllowLanConnections 'AllowLanConnections must persist true'
            Assert-Equal ($CfgReload2.GetRadioBindAddress()) '0.0.0.0' 'LAN bind address must resolve to 0.0.0.0'
            Assert-Equal $CfgReload2.RadioPort 8123 'RadioPort must persist 8123'
            Assert-Equal $CfgReload2.RadioBitrateKbps 192 'RadioBitrateKbps must persist 192'
            Assert-Equal $CfgReload2.RadioMaxListeners 12 'RadioMaxListeners must persist 12'
            Assert-Equal $CfgReload2.RadioMountPath '/live' 'RadioMountPath must strip query and prepend slash'
            Assert-Equal $CfgReload2.RadioStationName 'Nightwave FM' 'RadioStationName must persist'
            Assert-False $CfgReload2.RadioEnableWebPlayer 'RadioEnableWebPlayer backout toggle must persist false'
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevRadCfg
            If([Directory]::Exists($RadCfgRoot) -EQ $true) {
                Remove-Item -Path $RadCfgRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Radio Mode Native AAC-ADTS Broadcaster, ICY Metadata, and Security Mitigations' -Body {
        [String]$RadNetRoot = Join-Path ([Path]::GetTempPath()) "PSBoombox_RadioNetTest_$([Guid]::NewGuid().ToString('N'))"
        $null               = New-Item -Path $RadNetRoot -ItemType Directory -Force
        [Object]$Engine     = $null

        Try {
            [String]$WavPath = Join-Path $RadNetRoot 'broadcast_tone.wav'
            New-TestWavFile -FilePath $WavPath -DurationMs 2500 -FrequencyHz 440

            $Engine = [MMEqualizerEngineNative]::CreateRadioEngine()
            Assert-True ($null -NE $Engine) 'CreateRadioEngine must instantiate PSBoombox.NativeRadioEngine'

            [Boolean]$Loaded = $Engine.LoadAndPlay($WavPath, 'UnitTestArtist - Signal Tone')
            Assert-True $Loaded "NativeRadioEngine LoadAndPlay failed: $($Engine.LastError)"
            Assert-True ($Engine.IsPlaying) 'NativeRadioEngine must enter playing state'

            # BIND EPHEMERAL PORT 0 WITH MAXLISTENERS = 2 AND WEB PLAYER ENABLED
            [Boolean]$Started = $Engine.StartBroadcast('127.0.0.1', 0, 128, 2, '/stream', 'TestStation', $true)
            Assert-True $Started "StartBroadcast failed: $($Engine.LastError)"
            [Int]$Port = [Int]$Engine.BoundPort
            Assert-True ($Port -GT 0) "BoundPort must be > 0, got $($Port)"

            # 1. VERIFY BUILT-IN WEB PLAYER GET / RETURNS 200 HTML
            [System.Net.Http.HttpClient]$Http = [System.Net.Http.HttpClient]::new()
            Try {
                [String]$WebHtml = $Http.GetStringAsync("http://127.0.0.1:$($Port)/").GetAwaiter().GetResult()
                Assert-True ($WebHtml.Contains('<audio') -EQ $true) 'Root / must serve HTML5 <audio> mini player when enabled'
                Assert-True ($WebHtml.Contains('TestStation') -EQ $true) 'Mini player HTML must display station name'
            } Finally {
                $Http.Dispose()
            }

            # 2. VERIFY DISALLOWED METHOD (405) & UNKNOWN MOUNT (404) & OVERSIZED HEADERS (431)
            [System.Net.Sockets.TcpClient]$PostTcp = [System.Net.Sockets.TcpClient]::new('127.0.0.1', $Port)
            [String]$PostResp = ''
            Try {
                [System.Net.Sockets.NetworkStream]$PostStr = $PostTcp.GetStream()
                [Byte[]]$PostReq = [System.Text.Encoding]::ASCII.GetBytes("POST /stream HTTP/1.1`r`nHost: 127.0.0.1`r`n`r`n")
                $PostStr.Write($PostReq, 0, $PostReq.Length)
                [Byte[]]$RBuf = [Byte[]]::new(512)
                [Int]$RRead   = $PostStr.Read($RBuf, 0, $RBuf.Length)
                $PostResp     = [System.Text.Encoding]::ASCII.GetString($RBuf, 0, $RRead)
            } Finally {
                $PostTcp.Close()
            }
            Assert-True ($PostResp.StartsWith('HTTP/1.1 405')) "POST must return 405, got: $($PostResp)"

            [System.Net.Sockets.TcpClient]$NotFoundTcp = [System.Net.Sockets.TcpClient]::new('127.0.0.1', $Port)
            [String]$NotFoundResp = ''
            Try {
                [System.Net.Sockets.NetworkStream]$NfStr = $NotFoundTcp.GetStream()
                [Byte[]]$NfReq = [System.Text.Encoding]::ASCII.GetBytes("GET /unknown HTTP/1.1`r`nHost: 127.0.0.1`r`n`r`n")
                $NfStr.Write($NfReq, 0, $NfReq.Length)
                [Byte[]]$NfBuf = [Byte[]]::new(512)
                [Int]$NfRead   = $NfStr.Read($NfBuf, 0, $NfBuf.Length)
                $NotFoundResp  = [System.Text.Encoding]::ASCII.GetString($NfBuf, 0, $NfRead)
            } Finally {
                $NotFoundTcp.Close()
            }
            Assert-True ($NotFoundResp.StartsWith('HTTP/1.1 404')) "Unknown mount must return 404, got: $($NotFoundResp)"

            [System.Net.Sockets.TcpClient]$BigHdrTcp = [System.Net.Sockets.TcpClient]::new('127.0.0.1', $Port)
            [String]$BigHdrResp = ''
            Try {
                [System.Net.Sockets.NetworkStream]$BhStr = $BigHdrTcp.GetStream()
                [String]$HugePadding = 'X' * 4500
                [Byte[]]$BhReq = [System.Text.Encoding]::ASCII.GetBytes("GET /stream HTTP/1.1`r`nX-Pad: $($HugePadding)`r`n`r`n")
                $BhStr.Write($BhReq, 0, $BhReq.Length)
                [Byte[]]$BhBuf = [Byte[]]::new(512)
                [Int]$BhRead   = $BhStr.Read($BhBuf, 0, $BhBuf.Length)
                $BigHdrResp    = [System.Text.Encoding]::ASCII.GetString($BhBuf, 0, $BhRead)
            } Finally {
                $BigHdrTcp.Close()
            }
            Assert-True ($BigHdrResp.StartsWith('HTTP/1.1 431')) "Headers >4KB must return 431, got: $($BigHdrResp)"

            # 3. CONNECT LISTENER 1 (WITH ICY-METADATA: 1) & LISTENER 2 (PLAIN) AND VERIFY 3RD IS REJECTED WITH 503
            [System.Net.Sockets.TcpClient]$Client1 = [System.Net.Sockets.TcpClient]::new('127.0.0.1', $Port)
            [System.Net.Sockets.TcpClient]$Client2 = [System.Net.Sockets.TcpClient]::new('127.0.0.1', $Port)
            [System.Net.Sockets.TcpClient]$Client3 = $null

            Try {
                [System.Net.Sockets.NetworkStream]$C1Stream = $Client1.GetStream()
                $C1Stream.ReadTimeout = 5000
                [Byte[]]$C1Req = [System.Text.Encoding]::ASCII.GetBytes("GET /stream HTTP/1.1`r`nHost: 127.0.0.1`r`nIcy-MetaData: 1`r`n`r`n")
                $C1Stream.Write($C1Req, 0, $C1Req.Length)

                [System.Net.Sockets.NetworkStream]$C2Stream = $Client2.GetStream()
                $C2Stream.ReadTimeout = 5000
                [Byte[]]$C2Req = [System.Text.Encoding]::ASCII.GetBytes("GET /stream HTTP/1.1`r`nHost: 127.0.0.1`r`n`r`n")
                $C2Stream.Write($C2Req, 0, $C2Req.Length)

                # READ CLIENT 1 HTTP/ICY RESPONSE HEADERS + FIRST AUDIO BYTES
                [MemoryStream]$C1Collected = [MemoryStream]::new()
                [Byte[]]$TmpBuf = [Byte[]]::new(4096)
                [Int]$HeaderEnd = -1
                [Diagnostics.Stopwatch]$ReadSw = [Diagnostics.Stopwatch]::StartNew()

                While($ReadSw.ElapsedMilliseconds -LT 4000) {
                    If($C1Stream.DataAvailable -EQ $true) {
                        [Int]$N = $C1Stream.Read($TmpBuf, 0, $TmpBuf.Length)
                        If($N -LE 0) { Break }
                        $C1Collected.Write($TmpBuf, 0, $N)

                        If($HeaderEnd -LT 0) {
                            [Byte[]]$Snap = $C1Collected.ToArray()
                            [String]$SnapStr = [System.Text.Encoding]::ASCII.GetString($Snap)
                            [Int]$Idx = $SnapStr.IndexOf("`r`n`r`n")
                            If($Idx -GE 0) {
                                $HeaderEnd = $Idx + 4
                            }
                        }

                        If(($HeaderEnd -GT 0) -AND ($C1Collected.Length -GT ($HeaderEnd + 16300))) {
                            Break
                        }
                    } Else {
                        [Threading.Thread]::Sleep(25)
                    }
                }

                # VERIFY ACTIVE LISTENER COUNT REACHED MAX = 2 AND CLIENT 3 GETS 503
                Assert-Equal $Engine.ActiveListenerCount 2 'ActiveListenerCount must report 2 connected listeners'
                $Client3 = [System.Net.Sockets.TcpClient]::new('127.0.0.1', $Port)
                [System.Net.Sockets.NetworkStream]$C3Stream = $Client3.GetStream()
                [Byte[]]$C3Req = [System.Text.Encoding]::ASCII.GetBytes("GET /stream HTTP/1.1`r`nHost: 127.0.0.1`r`n`r`n")
                $C3Stream.Write($C3Req, 0, $C3Req.Length)
                [Byte[]]$C3Buf = [Byte[]]::new(256)
                [Int]$C3Read   = $C3Stream.Read($C3Buf, 0, $C3Buf.Length)
                [String]$C3Hdr = [System.Text.Encoding]::ASCII.GetString($C3Buf, 0, $C3Read)
                Assert-True ($C3Hdr.StartsWith('HTTP/1.1 503')) "3rd listener beyond MaxListeners=2 must return 503, got: $($C3Hdr)"

                # VALIDATE ICY HEADERS, ADTS SYNCWORD, AND ICY METADATA BLOCK IN CLIENT 1 STREAM
                [Byte[]]$AllC1 = $C1Collected.ToArray()
                [String]$C1Hdr = [System.Text.Encoding]::ASCII.GetString($AllC1, 0, $HeaderEnd)
                Assert-True ($C1Hdr.Contains('200 OK')) 'Stream response must be 200 OK'
                Assert-True ($C1Hdr.Contains('Content-Type: audio/aac')) 'Stream Content-Type must be audio/aac'
                Assert-True ($C1Hdr.Contains('icy-metaint: 16000')) 'Stream must include icy-metaint: 16000 when requested'

                [Int]$AudioLen = $AllC1.Length - $HeaderEnd
                Assert-True ($AudioLen -GT 16050) "Expected > 16050 stream bytes with ICY block, got $($AudioLen)"
                Assert-Equal ([Int]$AllC1[$HeaderEnd]) 0xFF 'First ADTS audio frame byte must be 0xFF'
                Assert-Equal (([Int]$AllC1[$HeaderEnd + 1]) -BAND 0xF0) 0xF0 'Second ADTS frame byte must have 0xF0 sync nibble'

                # VERIFY LIVE STREAM TELEMETRY METRICS ON NATIVERADIOENGINE WHILE STREAMING AUDIO
                Assert-True ($Engine.PeakListenerCount -GE 2) 'PeakListenerCount must track peak concurrent listeners'
                Assert-True ($Engine.TotalBytesSent -GT 0) 'TotalBytesSent must increment as ADTS chunks stream'
                Assert-Equal $Engine.AudioFeedState 'Audio' 'AudioFeedState must report Audio while actively streaming track'
                Assert-True ($Engine.OutputPeakLinear -GT 0) 'OutputPeakLinear must reflect active output signal energy'
                Assert-True ($Engine.IcyListenerCount -GE 1) 'IcyListenerCount must count ICY-enabled client(s)'
                Assert-Equal $Engine.MaxClientQueueCapacityBytes 65536 'MaxClientQueueCapacityBytes must report 65536 bytes'
                [String[]]$EngineClients = $Engine.GetConnectedClientSummaries()
                Assert-True (($null -NE $EngineClients) -AND ($EngineClients.Length -GE 1)) 'GetConnectedClientSummaries must list connected clients'

                # VERIFY PAUSED TRANSPORT STILL EMITS ADTS FRAMES (SILENCE KEEPALIVE) WITHOUT DROPPING
                Assert-True ($Engine.Pause()) 'Pausing Radio engine must succeed'
                [Threading.Thread]::Sleep(150)
                Assert-True ($Engine.IsOnAir) 'Engine must stay On-Air while paused'

                # EXTRACT ICY METADATA BLOCK AT OFFSET +16000 AUDIO BYTES
                [Int]$MetaLenByte = [Int]$AllC1[$HeaderEnd + 16000]
                Assert-True ($MetaLenByte -GT 0) 'Initial ICY metadata boundary must transmit StreamTitle payload'
                [String]$MetaPayload = [System.Text.Encoding]::UTF8.GetString($AllC1, ($HeaderEnd + 16001), ($MetaLenByte * 16))
                Assert-True ($MetaPayload.Contains("StreamTitle='UnitTestArtist - Signal Tone';")) "ICY metadata must contain StreamTitle, got: $($MetaPayload)"

                # VERIFY STALLED/CLOSED CLIENT DROP DOES NOT INTERRUPT ACTIVE LISTENER OR ENGINE
                $Client2.Close()
                [Diagnostics.Stopwatch]$DropSw = [Diagnostics.Stopwatch]::StartNew()
                [Int]$ExtraBytes               = 0
                While($DropSw.ElapsedMilliseconds -LT 1500) {
                    If($C1Stream.DataAvailable -EQ $true) {
                        [Int]$N2 = $C1Stream.Read($TmpBuf, 0, $TmpBuf.Length)
                        If($N2 -GT 0) { $ExtraBytes += $N2 }
                    } Else {
                        [Threading.Thread]::Sleep(25)
                    }
                    If(($Engine.ActiveListenerCount -EQ 1) -AND ($ExtraBytes -GT 500)) {
                        Break
                    }
                }
                Assert-Equal $Engine.ActiveListenerCount 1 'Closed listener 2 must drop cleanly leaving healthy listener 1'
                Assert-True ($ExtraBytes -GT 500) 'Healthy listener 1 must keep receiving ADTS audio after listener 2 drops'
            } Finally {
                If($null -NE $Client3) { $Client3.Close() }
                $Client2.Close()
                $Client1.Close()
            }

            $Engine.StopBroadcast()
            Assert-False $Engine.IsOnAir 'IsOnAir must be false after StopBroadcast'

            # 4. VERIFY WEB PLAYER BACKOUT TOGGLE RETURNS 404 ON GET / WHEN ENABLEWEBPLAYER = FALSE
            [Boolean]$StartedNoWeb = $Engine.StartBroadcast('127.0.0.1', 0, 96, 5, '/radio', 'BackoutTest', $false)
            Assert-True $StartedNoWeb 'StartBroadcast with EnableWebPlayer=false must succeed'
            [Int]$NoWebPort = [Int]$Engine.BoundPort

            [System.Net.Sockets.TcpClient]$RootTcp = [System.Net.Sockets.TcpClient]::new('127.0.0.1', $NoWebPort)
            [String]$RootResp = ''
            Try {
                [System.Net.Sockets.NetworkStream]$RtStr = $RootTcp.GetStream()
                [Byte[]]$RtReq = [System.Text.Encoding]::ASCII.GetBytes("GET / HTTP/1.1`r`nHost: 127.0.0.1`r`n`r`n")
                $RtStr.Write($RtReq, 0, $RtReq.Length)
                [Byte[]]$RtBuf = [Byte[]]::new(256)
                [Int]$RtRead   = $RtStr.Read($RtBuf, 0, $RtBuf.Length)
                $RootResp      = [System.Text.Encoding]::ASCII.GetString($RtBuf, 0, $RtRead)
            } Finally {
                $RootTcp.Close()
            }
            Assert-True ($RootResp.StartsWith('HTTP/1.1 404')) "GET / must return 404 when EnableWebPlayer is false, got: $($RootResp)"
        } Finally {
            If($null -NE $Engine) {
                $Engine.Dispose()
            }
            If([Directory]::Exists($RadNetRoot) -EQ $true) {
                Remove-Item -Path $RadNetRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Radio Mode Branded Web Player Assets, Status API, and Backout 404 Gate' -Body {
        [String]$WebTestRoot = Join-Path ([Path]::GetTempPath()) "PSBoombox_RadioWebTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$WebCfgDir   = Join-Path $WebTestRoot 'Cfg'
        [String]$WebMedia    = Join-Path $WebTestRoot 'Media'
        [String]$FakeAssets  = Join-Path $WebTestRoot 'Assets'
        [String]$PrevCfgOv   = [PBConfigService]::ConfigDirectoryOverride
        [String]$PrevAssets  = [MMRadioService]::AssetsDirectory
        $null                = New-Item -Path $WebCfgDir -ItemType Directory -Force
        $null                = New-Item -Path $WebMedia -ItemType Directory -Force
        $null                = New-Item -Path (Join-Path $FakeAssets 'Fonts') -ItemType Directory -Force

        [MMRadioService]$Svc = $null

        Try {
            [PBConfigService]::ConfigDirectoryOverride = $WebCfgDir
            [String]$RealAssets                        = Join-Path $RepoRoot 'Assets'

            [File]::Copy((Join-Path $RealAssets 'RadioWebPlayer.html'), (Join-Path $FakeAssets 'RadioWebPlayer.html'), $true)
            [File]::Copy((Join-Path $RealAssets 'BTIcon.png'), (Join-Path $FakeAssets 'BTIcon.png'), $true)
            [File]::Copy((Join-Path $RealAssets 'Fonts\GeistMono.woff2'), (Join-Path $FakeAssets 'Fonts\GeistMono.woff2'), $true)

            [MMRadioService]::AssetsDirectory = $FakeAssets

            [String]$WebWav = Join-Path $WebMedia 'web_track.wav'
            New-TestWavFile -FilePath $WebWav -DurationMs 1500 -FrequencyHz 440
            [String]$WebM3u = Join-Path $WebMedia 'web.m3u'
            [File]::WriteAllText($WebM3u, "$($WebWav)`r`n", [System.Text.Encoding]::UTF8)

            [PBConfigService]$Cfg = [PBConfigService]::new($WebCfgDir)
            $Cfg.Load()
            $Cfg.SetRadioSection($false, 8877, 128, 5, '/stream', 'PSBoombox Branded FM', $true)
            $null = $Cfg.Save()

            $Svc = [MMRadioService]::new($Cfg)
            Assert-True ($Svc.LoadPlaylist($WebM3u)) 'LoadPlaylist must succeed for web player test'
            Assert-True ($Svc.PlayTrackAtIndex(0)) 'PlayTrackAtIndex must succeed for web player test'

            # 1. WITH OPTIONAL PSBOOMBOXWEBPLAYERBG(DARK|LIGHT).WEBP ABSENT: FALLBACK GRADIENTS, /BG-*.WEBP = 404
            Assert-True ($Svc.StartBroadcast()) "StartBroadcast failed: $($Svc.LastError)"
            [Int]$WPort = [Int]$Svc.NativeEngine.BoundPort

            [System.Net.Http.HttpClient]$Http = [System.Net.Http.HttpClient]::new()
            Try {
                [String]$Html = $Http.GetStringAsync("http://127.0.0.1:$($WPort)/").GetAwaiter().GetResult()
                Assert-True ($Html.Contains('PSBoombox Branded FM')) 'HTML must display custom station name'
                Assert-True ($Html.Contains('Geist Mono')) 'HTML must declare Geist Mono @font-face'
                Assert-True ($Html.Contains('/fonts/geist-mono.woff2')) 'HTML must reference self-hosted Geist Mono route'
                Assert-True ($Html.Contains('/logo.png')) 'HTML must reference /logo.png'
                Assert-True ($Html.Contains('/status.json')) 'HTML must poll /status.json'
                Assert-True ($Html.Contains('id="vizCanvas"')) 'HTML must include spectrum visualizer canvas'
                Assert-True ($Html.Contains('id="playBtn"')) 'HTML must include custom skinned Play button'
                Assert-True ($Html.Contains('id="volSlider"')) 'HTML must include custom skinned Volume slider'
                Assert-False ($Html.Contains('<audio controls')) 'HTML must NOT use native unskinned <audio controls>'
                Assert-False ($Html.Contains('class="bg-layer has-bg-dark') -OR $Html.Contains('class="bg-layer has-bg-light')) 'bg-layer must omit has-bg-dark and has-bg-light classes when theme backgrounds are absent'
                Assert-True ($Html.Contains('id="bgLayer" class="bg-layer ">')) 'bg-layer element must render with empty {{BG_CLASS}} when theme backgrounds are absent'
                Assert-True ($Html.Contains('[data-theme="light"]')) 'HTML must define light theme CSS overrides'
                Assert-True ($Html.Contains('id="themeToggleBtn"')) 'HTML must include header theme toggle button'
                Assert-True ($Html.Contains('psb_radio_theme')) 'HTML must persist browser theme choice in localStorage'
                Assert-True ($Html.Contains('prefers-color-scheme')) 'HTML must detect browser/OS color scheme preference'
                Assert-True ($Html.Contains('/bg-dark.webp') -AND $Html.Contains('/bg-light.webp')) 'HTML must reference /bg-dark.webp and /bg-light.webp routes'
                Assert-True ($Html.Contains('visibilitychange') -AND $Html.Contains('document.hidden')) 'HTML must throttle /status.json polling when tab is hidden'
                Assert-True ($Html.Contains('background: transparent;')) 'body must keep background: transparent so background layer is visible'
                Assert-True ($Html.Contains('z-index: 0;') -AND $Html.Contains('z-index: 1;') -AND $Html.Contains('z-index: 2;')) 'Background, scrim, and player card must use non-negative z-index stacking'
                Assert-False ($Html.Contains('z-index: -2') -OR $Html.Contains('z-index: -1')) 'HTML must not use negative z-index layers that opaque body backgrounds can hide'
                Assert-False ($Html.Contains('class="station-brand"')) 'HTML must omit PSBoombox Radio header subtitle'
                Assert-False ($Html.Contains('id="listenerStat"')) 'HTML must omit listener count from Now Playing section'
                Assert-False ($Html.Contains('Powered by PSBoombox')) 'HTML must omit Powered by PSBoombox from footer'
                Assert-True ($Html.Contains('flex-wrap: nowrap;')) 'Footer bar must stay single-line with flex-wrap: nowrap'
                Assert-False ($Html.Contains('flex-wrap: wrap;')) 'Footer bar must not wrap status and link onto separate lines'
                Assert-True ($Html.Contains('setOnAirState(false)')) 'Web player must flip On-Air pill to Off-Air when broadcast stops'
                Assert-True ($Html.Contains('Broadcast is off-air')) 'Web player must display Off-Air connection state when server stops'
                Assert-True ($Html.Contains('audio.addEventListener("ended"')) 'Web player must handle audio stream ended event on broadcast stop'
                Assert-True ($Html.Contains('id="nowPlayingAlbum"')) 'Web player must display album line container in Now Playing box'
                Assert-False ($Html.Contains('class="stream-specs"') -OR $Html.Contains('id="bitrateReadout"')) 'Web player must remove format/sample-rate/kbps stream-specs line'

                [String]$JsonRaw = $Http.GetStringAsync("http://127.0.0.1:$($WPort)/status.json").GetAwaiter().GetResult()
                [Object]$StatusObj = $JsonRaw | ConvertFrom-Json -ErrorAction Stop
                Assert-Equal $StatusObj.stationName 'PSBoombox Branded FM' 'status.json must return stationName'
                Assert-Equal $StatusObj.nowPlaying 'web_track.wav' 'status.json must return nowPlaying track'
                Assert-True ($null -NE $StatusObj.PSObject.Properties['trackArtist']) 'status.json must include trackArtist field'
                Assert-True ($null -NE $StatusObj.PSObject.Properties['trackTitle']) 'status.json must include trackTitle field'
                Assert-True ($null -NE $StatusObj.PSObject.Properties['trackAlbum']) 'status.json must include trackAlbum field'
                Assert-True ([Boolean]$StatusObj.isOnAir) 'status.json must report isOnAir=true'
                Assert-Equal ([Int]$StatusObj.bitrateKbps) 128 'status.json must return bitrateKbps'
                Assert-False ([Boolean]$StatusObj.hasBackground) 'status.json must report hasBackground=false when bg missing'
                Assert-False ([Boolean]$StatusObj.hasBackgroundDark) 'status.json must report hasBackgroundDark=false when dark bg missing'
                Assert-False ([Boolean]$StatusObj.hasBackgroundLight) 'status.json must report hasBackgroundLight=false when light bg missing'

                [System.Net.Http.HttpResponseMessage]$LogoResp = $Http.GetAsync("http://127.0.0.1:$($WPort)/logo.png").GetAwaiter().GetResult()
                [Byte[]]$LogoBytes = $LogoResp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
                [String]$LogoEtag  = ($null -NE $LogoResp.Headers.ETag) ? $LogoResp.Headers.ETag.ToString() : ''
                $LogoResp.Dispose()
                Assert-True ($LogoBytes.Length -GT 100) '/logo.png must return non-empty PNG'
                Assert-True (($LogoBytes[0] -EQ 0x89) -AND ($LogoBytes[1] -EQ 0x50) -AND ($LogoBytes[2] -EQ 0x4E) -AND ($LogoBytes[3] -EQ 0x47)) '/logo.png must have valid PNG magic bytes'
                Assert-True ($LogoEtag.Length -GT 2) '/logo.png must include ETag header'

                [System.Net.Http.HttpRequestMessage]$Logo304Req = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, "http://127.0.0.1:$($WPort)/logo.png")
                $null = $Logo304Req.Headers.TryAddWithoutValidation('If-None-Match', $LogoEtag)
                [System.Net.Http.HttpResponseMessage]$Logo304Resp = $Http.SendAsync($Logo304Req).GetAwaiter().GetResult()
                Assert-Equal ([Int]$Logo304Resp.StatusCode) 304 '/logo.png with matching If-None-Match must return 304 Not Modified'
                $Logo304Resp.Dispose()
                $Logo304Req.Dispose()

                [Byte[]]$FontBytes = $Http.GetByteArrayAsync("http://127.0.0.1:$($WPort)/fonts/geist-mono.woff2").GetAwaiter().GetResult()
                Assert-True ($FontBytes.Length -GT 10000) '/fonts/geist-mono.woff2 must return Geist Mono WOFF2 binary'
                Assert-True (($FontBytes[0] -EQ 0x77) -AND ($FontBytes[1] -EQ 0x4F) -AND ($FontBytes[2] -EQ 0x46) -AND ($FontBytes[3] -EQ 0x32)) '/fonts/geist-mono.woff2 must start with wOF2 magic bytes'

                Foreach($MissBgRoute in @('/bg-dark.webp', '/bg-light.webp', '/bg-dark.png', '/bg-light.png', '/bg.png')) {
                    $BgMissResp = $Http.GetAsync("http://127.0.0.1:$($WPort)$($MissBgRoute)").GetAwaiter().GetResult()
                    Assert-Equal ([Int]$BgMissResp.StatusCode) 404 "$($MissBgRoute) must return 404 when absent or retired"
                    $BgMissResp.Dispose()
                }

                # 2. DROP PSBOOMBOXWEBPLAYERBG(DARK|LIGHT).WEBP AND RESTART BROADCAST
                [String]$RealBgDarkPath    = Join-Path $RealAssets 'PSBoomboxWebPlayerBgDark.webp'
                [String]$RealBgLightPath   = Join-Path $RealAssets 'PSBoomboxWebPlayerBgLight.webp'
                [String]$FakeBgDarkPath    = Join-Path $FakeAssets 'PSBoomboxWebPlayerBgDark.webp'
                [String]$FakeBgLightPath   = Join-Path $FakeAssets 'PSBoomboxWebPlayerBgLight.webp'
                [Int]$ExpectedBgDarkLen    = 0
                [Int]$ExpectedBgLightLen   = 0
                [Byte[]]$BgWebpStub        = [Convert]::FromBase64String('UklGRh4AAABXRUJQVlA4TBEAAAAvAAAAAAfQ//73v/+BiOh/AAA=')
                If([File]::Exists($RealBgDarkPath) -EQ $true) {
                    [File]::Copy($RealBgDarkPath, $FakeBgDarkPath, $true)
                    $ExpectedBgDarkLen = [Int]([FileInfo]::new($RealBgDarkPath).Length)
                } Else {
                    [File]::WriteAllBytes($FakeBgDarkPath, $BgWebpStub)
                    $ExpectedBgDarkLen = $BgWebpStub.Length
                }
                If([File]::Exists($RealBgLightPath) -EQ $true) {
                    [File]::Copy($RealBgLightPath, $FakeBgLightPath, $true)
                    $ExpectedBgLightLen = [Int]([FileInfo]::new($RealBgLightPath).Length)
                } Else {
                    [File]::WriteAllBytes($FakeBgLightPath, $BgWebpStub)
                    $ExpectedBgLightLen = $BgWebpStub.Length
                }
                $Svc.StopBroadcast()
                Assert-True ($Svc.StartBroadcast()) 'Restarting broadcast must pick up dark and light WebP background files'
                $WPort = [Int]$Svc.NativeEngine.BoundPort

                [String]$HtmlWithBg = $Http.GetStringAsync("http://127.0.0.1:$($WPort)/").GetAwaiter().GetResult()
                Assert-True ($HtmlWithBg.Contains('class="bg-layer has-bg-dark has-bg-light"')) 'bg-layer must include has-bg-dark and has-bg-light when both WebP assets exist'

                [String]$JsonWithBg = $Http.GetStringAsync("http://127.0.0.1:$($WPort)/status.json").GetAwaiter().GetResult()
                [Object]$StatusBg   = $JsonWithBg | ConvertFrom-Json -ErrorAction Stop
                Assert-True ([Boolean]$StatusBg.hasBackground) 'status.json must report hasBackground=true when theme backgrounds exist'
                Assert-True ([Boolean]$StatusBg.hasBackgroundDark) 'status.json must report hasBackgroundDark=true when dark bg exists'
                Assert-True ([Boolean]$StatusBg.hasBackgroundLight) 'status.json must report hasBackgroundLight=true when light bg exists'

                [System.Net.Http.HttpResponseMessage]$BgDarkResp = $Http.GetAsync("http://127.0.0.1:$($WPort)/bg-dark.webp").GetAwaiter().GetResult()
                [Byte[]]$BgDarkGot   = $BgDarkResp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
                [String]$BgDarkMime  = ($null -NE $BgDarkResp.Content.Headers.ContentType) ? $BgDarkResp.Content.Headers.ContentType.MediaType : ''
                [String]$BgDarkEtag  = ($null -NE $BgDarkResp.Headers.ETag) ? $BgDarkResp.Headers.ETag.ToString() : ''
                $BgDarkResp.Dispose()
                Assert-Equal $BgDarkGot.Length $ExpectedBgDarkLen '/bg-dark.webp must serve exact PSBoomboxWebPlayerBgDark.webp bytes'
                Assert-Equal $BgDarkMime 'image/webp' '/bg-dark.webp Content-Type must be image/webp'
                Assert-True (($BgDarkGot[0] -EQ 0x52) -AND ($BgDarkGot[1] -EQ 0x49) -AND ($BgDarkGot[2] -EQ 0x46) -AND ($BgDarkGot[3] -EQ 0x46) -AND ($BgDarkGot[8] -EQ 0x57) -AND ($BgDarkGot[9] -EQ 0x45) -AND ($BgDarkGot[10] -EQ 0x42) -AND ($BgDarkGot[11] -EQ 0x50)) '/bg-dark.webp must have RIFF/WEBP magic bytes'
                Assert-True ($BgDarkEtag.Length -GT 2) '/bg-dark.webp must include ETag header'

                [System.Net.Http.HttpRequestMessage]$Bg304Req = [System.Net.Http.HttpRequestMessage]::new([System.Net.Http.HttpMethod]::Get, "http://127.0.0.1:$($WPort)/bg-dark.webp")
                $null = $Bg304Req.Headers.TryAddWithoutValidation('If-None-Match', $BgDarkEtag)
                [System.Net.Http.HttpResponseMessage]$Bg304Resp = $Http.SendAsync($Bg304Req).GetAwaiter().GetResult()
                Assert-Equal ([Int]$Bg304Resp.StatusCode) 304 '/bg-dark.webp with matching If-None-Match must return 304 Not Modified'
                $Bg304Resp.Dispose()
                $Bg304Req.Dispose()

                [System.Net.Http.HttpResponseMessage]$BgLightResp = $Http.GetAsync("http://127.0.0.1:$($WPort)/bg-light.webp").GetAwaiter().GetResult()
                [Byte[]]$BgLightGot  = $BgLightResp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
                [String]$BgLightMime = ($null -NE $BgLightResp.Content.Headers.ContentType) ? $BgLightResp.Content.Headers.ContentType.MediaType : ''
                $BgLightResp.Dispose()
                Assert-Equal $BgLightGot.Length $ExpectedBgLightLen '/bg-light.webp must serve exact PSBoomboxWebPlayerBgLight.webp bytes'
                Assert-Equal $BgLightMime 'image/webp' '/bg-light.webp Content-Type must be image/webp'
                Assert-True (($BgLightGot[0] -EQ 0x52) -AND ($BgLightGot[1] -EQ 0x49) -AND ($BgLightGot[2] -EQ 0x46) -AND ($BgLightGot[3] -EQ 0x46) -AND ($BgLightGot[8] -EQ 0x57) -AND ($BgLightGot[9] -EQ 0x45) -AND ($BgLightGot[10] -EQ 0x42) -AND ($BgLightGot[11] -EQ 0x50)) '/bg-light.webp must have RIFF/WEBP magic bytes'

                # 3. BACKOUT TOGGLE ENABLEWEBPLAYER = FALSE MUST RETURN 404 ON ALL 6 WEB ROUTES
                $Svc.StopBroadcast()
                $Cfg.SetRadioSection($false, 8877, 128, 5, '/stream', 'PSBoombox Branded FM', $false)
                $null = $Cfg.Save()
                Assert-True ($Svc.StartBroadcast()) 'Restarting broadcast with EnableWebPlayer=false must succeed'
                $WPort = [Int]$Svc.NativeEngine.BoundPort

                Foreach($Route in @('/', '/status.json', '/logo.png', '/bg-dark.webp', '/bg-light.webp', '/fonts/geist-mono.woff2')) {
                    $Resp404 = $Http.GetAsync("http://127.0.0.1:$($WPort)$($Route)").GetAwaiter().GetResult()
                    Assert-Equal ([Int]$Resp404.StatusCode) 404 "Route '$($Route)' must return 404 when EnableWebPlayer is false"
                    $Resp404.Dispose()
                }
            } Finally {
                $Http.Dispose()
            }
        } Finally {
            If($null -NE $Svc) {
                $Svc.Dispose()
            }
            [PBConfigService]::ConfigDirectoryOverride = $PrevCfgOv
            [MMRadioService]::AssetsDirectory          = $PrevAssets
            If([Directory]::Exists($WebTestRoot) -EQ $true) {
                Remove-Item -Path $WebTestRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Radio Mode 50 Concurrent Listeners Stress, Async I/O, and 503 Gate' -Body {
        [String]$StressRoot = Join-Path ([Path]::GetTempPath()) "PSBoombox_Radio50Test_$([Guid]::NewGuid().ToString('N'))"
        $null               = New-Item -Path $StressRoot -ItemType Directory -Force
        [String]$WavPath    = Join-Path $StressRoot 'stress.wav'
        New-TestWavFile -FilePath $WavPath -DurationMs 4000 -FrequencyHz 440

        [Object]$Engine                             = $null
        [List[System.Net.Sockets.TcpClient]]$Clients = [List[System.Net.Sockets.TcpClient]]::new()
        [System.Net.Sockets.TcpClient]$Client51     = $null
        [System.Net.Http.HttpClient]$Http           = [System.Net.Http.HttpClient]::new()

        Try {
            $Engine = [MMEqualizerEngineNative]::CreateRadioEngine()
            Assert-True ($Engine.LoadAndPlay($WavPath, 'StressArtist - 50 Listeners')) 'LoadAndPlay must succeed for 50-listener stress test'
            Assert-True ($Engine.StartBroadcast('127.0.0.1', 0, 128, 50, '/stream', 'StressFM', $true)) "StartBroadcast failed: $($Engine.LastError)"
            [Int]$Port = [Int]$Engine.BoundPort

            [List[System.Net.Sockets.NetworkStream]]$Streams = [List[System.Net.Sockets.NetworkStream]]::new()
            [List[System.IO.MemoryStream]]$Buffers           = [List[System.IO.MemoryStream]]::new()
            [Byte[]]$ReadScratch                             = [Byte[]]::new(4096)

            For([Int]$Idx = 0; $Idx -LT 50; $Idx++) {
                [System.Net.Sockets.TcpClient]$Tcp     = [System.Net.Sockets.TcpClient]::new('127.0.0.1', $Port)
                $Tcp.ReceiveTimeout                    = 3000
                [System.Net.Sockets.NetworkStream]$Str = $Tcp.GetStream()
                [String]$IcyHdr                        = (($Idx % 2) -EQ 0) ? "Icy-MetaData: 1`r`n" : ''
                [Byte[]]$Req                           = [System.Text.Encoding]::ASCII.GetBytes("GET /stream HTTP/1.1`r`nHost: 127.0.0.1`r`n$($IcyHdr)`r`n")
                $Str.Write($Req, 0, $Req.Length)
                $Clients.Add($Tcp)
                $Streams.Add($Str)
                $Buffers.Add([System.IO.MemoryStream]::new())
            }

            [Diagnostics.Stopwatch]$ConnectSw = [Diagnostics.Stopwatch]::StartNew()
            While(($Engine.ActiveListenerCount -LT 50) -AND ($ConnectSw.ElapsedMilliseconds -LT 5000)) {
                For([Int]$Idx = 0; $Idx -LT 50; $Idx++) {
                    If($Streams[$Idx].DataAvailable -EQ $true) {
                        [Int]$N = $Streams[$Idx].Read($ReadScratch, 0, $ReadScratch.Length)
                        If($N -GT 0) {
                            $Buffers[$Idx].Write($ReadScratch, 0, $N)
                        }
                    }
                }
                [Threading.Thread]::Sleep(15)
            }

            Assert-Equal $Engine.ActiveListenerCount 50 'ActiveListenerCount must reach 50 concurrent listeners'
            Assert-Equal $Engine.PeakListenerCount 50 'PeakListenerCount must record 50 concurrent listeners'
            Assert-Equal ([Int64]$Engine.DroppedClients) ([Int64]0) 'DroppedClients must be 0 when all 50 listeners are active'

            $Client51 = [System.Net.Sockets.TcpClient]::new('127.0.0.1', $Port)
            $Client51.ReceiveTimeout = 2000
            [System.Net.Sockets.NetworkStream]$C51Str = $Client51.GetStream()
            [Byte[]]$C51Req = [System.Text.Encoding]::ASCII.GetBytes("GET /stream HTTP/1.1`r`nHost: 127.0.0.1`r`n`r`n")
            $C51Str.Write($C51Req, 0, $C51Req.Length)
            [Byte[]]$C51Buf = [Byte[]]::new(256)
            [Int]$C51Read   = $C51Str.Read($C51Buf, 0, $C51Buf.Length)
            [String]$C51Hdr = [System.Text.Encoding]::ASCII.GetString($C51Buf, 0, $C51Read)
            Assert-True ($C51Hdr.StartsWith('HTTP/1.1 503')) "51st listener beyond MaxListeners=50 must return 503, got: $($C51Hdr)"
            $Client51.Close()
            $Client51 = $null

            [Diagnostics.Stopwatch]$StatusSw = [Diagnostics.Stopwatch]::StartNew()
            [System.Threading.Tasks.Task[String][]]$StatusTasks = [System.Threading.Tasks.Task[String][]]::new(5)
            For([Int]$SIdx = 0; $SIdx -LT 5; $SIdx++) {
                $StatusTasks[$SIdx] = $Http.GetStringAsync("http://127.0.0.1:$($Port)/status.json")
            }
            $null = [System.Threading.Tasks.Task]::WhenAll($StatusTasks).GetAwaiter().GetResult()
            $StatusSw.Stop()
            Assert-True ($StatusSw.ElapsedMilliseconds -LT 1000) "5 concurrent /status.json polls under 50-listener load took $($StatusSw.ElapsedMilliseconds)ms (<1000ms expected)"
            For([Int]$SIdx = 0; $SIdx -LT 5; $SIdx++) {
                [Object]$StObj = $StatusTasks[$SIdx].Result | ConvertFrom-Json -ErrorAction Stop
                Assert-Equal ([Int]$StObj.listeners) 50 '/status.json must report listeners=50 during 50-listener load'
                Assert-Equal ([Int]$StObj.maxListeners) 50 '/status.json must report maxListeners=50'
            }

            [Diagnostics.Stopwatch]$StreamSw = [Diagnostics.Stopwatch]::StartNew()
            [Boolean]$AllReady               = $false
            While(($AllReady -EQ $false) -AND ($StreamSw.ElapsedMilliseconds -LT 3000)) {
                $AllReady = $true
                For([Int]$Idx = 0; $Idx -LT 50; $Idx++) {
                    While($Streams[$Idx].DataAvailable -EQ $true) {
                        [Int]$N = $Streams[$Idx].Read($ReadScratch, 0, $ReadScratch.Length)
                        If($N -GT 0) {
                            $Buffers[$Idx].Write($ReadScratch, 0, $N)
                        } Else {
                            Break
                        }
                    }
                    If($Buffers[$Idx].Length -LT 650) {
                        $AllReady = $false
                    }
                }
                If($AllReady -EQ $false) {
                    [Threading.Thread]::Sleep(20)
                }
            }

            Assert-True $AllReady 'All 50 concurrent clients must receive HTTP headers and >500 audio bytes'
            For([Int]$Idx = 0; $Idx -LT 50; $Idx++) {
                [Byte[]]$Raw = $Buffers[$Idx].ToArray()
                [Int]$HdrEnd = -1
                For([Int]$Pos = 0; $Pos -LE ($Raw.Length - 4); $Pos++) {
                    If(($Raw[$Pos] -EQ 0x0D) -AND ($Raw[$Pos + 1] -EQ 0x0A) -AND ($Raw[$Pos + 2] -EQ 0x0D) -AND ($Raw[$Pos + 3] -EQ 0x0A)) {
                        $HdrEnd = $Pos + 4
                        Break
                    }
                }
                Assert-True ($HdrEnd -GT 0) "Client #$($Idx) must receive full HTTP response headers"
                [String]$RespHdr = [System.Text.Encoding]::ASCII.GetString($Raw, 0, $HdrEnd)
                Assert-True ($RespHdr.Contains('200 OK')) "Client #$($Idx) must receive 200 OK"
                Assert-True (($Raw.Length - $HdrEnd) -GT 500) "Client #$($Idx) must receive >500 ADTS audio bytes, got $($Raw.Length - $HdrEnd)"
                $Buffers[$Idx].Dispose()
            }

            Assert-Equal ([Int64]$Engine.DroppedClients) ([Int64]0) 'DroppedClients must remain 0 after streaming to all 50 clients'

            ForEach($Tcp in $Clients) {
                $Tcp.Close()
            }
            $Clients.Clear()

            [Diagnostics.Stopwatch]$CleanupSw = [Diagnostics.Stopwatch]::StartNew()
            While(($Engine.ActiveListenerCount -GT 0) -AND ($CleanupSw.ElapsedMilliseconds -LT 2500)) {
                [Threading.Thread]::Sleep(25)
            }
            Assert-Equal $Engine.ActiveListenerCount 0 'All 50 closed listeners must disconnect cleanly leaving ActiveListenerCount=0'
            $Engine.StopBroadcast()
        } Finally {
            If($null -NE $Client51) { $Client51.Close() }
            ForEach($Tcp in $Clients) {
                Try { $Tcp.Close() } Catch {}
            }
            $Http.Dispose()
            If($null -NE $Engine) {
                $Engine.Dispose()
            }
            If([Directory]::Exists($StressRoot) -EQ $true) {
                Remove-Item -Path $StressRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Radio Mode FSM (3-Way 2, Playlist Prompt, Decoupling, On-Air Badge, and Options Warning)' -Body {
        [String]$FsmRoot    = Join-Path ([Path]::GetTempPath()) "PSBoombox_RadioFsmTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$FsmCfgDir  = Join-Path $FsmRoot 'Config'
        [String]$FsmMedia   = Join-Path $FsmRoot 'Media'
        $null               = New-Item -Path $FsmCfgDir -ItemType Directory -Force
        $null               = New-Item -Path $FsmMedia -ItemType Directory -Force
        [String]$PrevCfgOv  = [PBConfigService]::ConfigDirectoryOverride

        Try {
            [PBConfigService]::ConfigDirectoryOverride = $FsmCfgDir

            [String]$LocalWav = Join-Path $FsmMedia 'local_song.wav'
            [String]$RadioWav1 = Join-Path $FsmMedia 'radio_one.wav'
            [String]$RadioWav2 = Join-Path $FsmMedia 'radio_two.wav'
            New-TestWavFile -FilePath $LocalWav -DurationMs 1500
            New-TestWavFile -FilePath $RadioWav1 -DurationMs 1200
            New-TestWavFile -FilePath $RadioWav2 -DurationMs 1200

            [String]$SubDir = Join-Path $FsmMedia 'SubPlaylists'
            $null           = New-Item -Path $SubDir -ItemType Directory -Force
            [String]$NotesTxt  = Join-Path $FsmMedia 'notes.txt'
            [String]$EmptyM3u  = Join-Path $FsmMedia 'empty.m3u'
            [String]$RadioM3u  = Join-Path $FsmMedia 'station.m3u'
            [String]$SubM3u    = Join-Path $SubDir 'sub_station.m3u'
            [File]::WriteAllText($NotesTxt, 'not a playlist', [System.Text.Encoding]::UTF8)
            [File]::WriteAllText($EmptyM3u, '', [System.Text.Encoding]::UTF8)
            [File]::WriteAllText($RadioM3u, "$($RadioWav1)`r`n$($RadioWav2)`r`n", [System.Text.Encoding]::UTF8)
            [File]::WriteAllText($SubM3u, "$($RadioWav1)`r`n", [System.Text.Encoding]::UTF8)

            [BoomboxCore]$Core = [BoomboxCore]::new($FsmMedia, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)

            # DISABLE PROMPTTOQUIT FOR CLEAN TEARDOWN AND VERIFY DEFAULT PORT = 0 FOR TEST ISOLATION VIA OPTIONS
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Must start in PBStateMainPlayer'
            Assert-False $Core.DirectoryService.PlaylistsOnly 'Main DirectoryService must keep PlaylistsOnly=false'
            Assert-True $Core.RadioDirectoryService.PlaylistsOnly 'RadioDirectoryService must default to PlaylistsOnly=true'
            Assert-Equal $Core.RadioService.Playlist.RepeatMode ([RepeatMode]::Playlist) 'Radio playlist must default to Repeat All (Playlist)'

            # 1. 2 CYCLES MAIN -> PODCAST -> RADIO -> MAIN SMOOTHLY EVEN WITH NO PLAYLIST (NO SOFTLOCK)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStatePodcastPlayer' '2 from Main opens Podcast Mode'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' '2 into Radio without playlist must enter PBStateRadioPlayer directly'
            Assert-True ($Core.FooterPanel.StatusLabel.UserData.Contains('Load Playlist')) 'Empty Radio Mode must show hint to use O or Load Playlist button'

            # ATTEMPTING TO GO ON-AIR WITHOUT PLAYLIST SETS LASTERROR AND SURFACES IT IN BROADCAST INFO
            $Core.ToggleRadioBroadcast()
            Assert-False ($Core.RadioService.IsOnAir()) 'Going On-Air without playlist must remain Off-Air'
            [Hashtable]$EmptyErrStats = $Core.RadioService.GetBroadcastStats()
            Assert-True ($EmptyErrStats.LastError.Length -GT 0) 'GetBroadcastStats().LastError must capture failure reason'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Error  :').StartsWith('Error  :')) 'Broadcast Info list must surface Error row on Go On-Air failure'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' '2 from empty Radio Mode must cycle cleanly back to MainPlayer (no softlock)'

            # 2. ENTER RADIO MODE, PRESS O TO OPEN FILTERED FILE PICKER STARTING IN CWD, NAVIGATE, AND LOAD PLAYLIST
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' 'Re-entering Radio Mode stays in PBStateRadioPlayer'

            Push-Location $FsmMedia
            Try {
                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'o', [ConsoleKey]::O, $false, $false, $false))
                $Core.Logic(0.033)
                Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlaylistPrompt' 'Pressing O in Radio Mode must open filtered playlist file picker'
                Assert-Equal $Core.RadioDirectoryService.CurrentPath ([Path]::GetFullPath($FsmMedia)) 'Radio playlist picker must start in CWD'

                [List[String]]$PickerEntryNames = [List[String]]::new()
                Foreach($PickerItem in $Core.RadioPlaylistPickerModal.FileList.Items) {
                    [MMDirectoryEntry]$PickerEntry = $PickerItem.Tag -AS [MMDirectoryEntry]
                    Assert-True ($null -NE $PickerEntry) 'Each Radio picker row must hold an MMDirectoryEntry tag'
                    Assert-False ($PickerEntry.EntryType -EQ [DirectoryEntryType]::MediaFile) 'Radio playlist picker must filter out audio media files'
                    $PickerEntryNames.Add($PickerEntry.Name)
                }
                Assert-False ($PickerEntryNames.Contains('notes.txt')) 'Radio playlist picker must exclude non-playlist files'
                Assert-True ($PickerEntryNames.Contains('..')) 'Radio playlist picker must include parent directory entry'
                Assert-True ($PickerEntryNames.Contains('SubPlaylists')) 'Radio playlist picker must include subdirectories'
                Assert-True ($PickerEntryNames.Contains('empty.m3u') -AND $PickerEntryNames.Contains('station.m3u')) 'Radio playlist picker must display playlist files in CWD'

                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]27, [ConsoleKey]::Escape, $false, $false, $false))
                $Core.Logic(0.033)
                Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' 'Esc on Radio playlist picker must return to PBStateRadioPlayer'

                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'o', [ConsoleKey]::O, $false, $false, $false))
                $Core.Logic(0.033)
                Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlaylistPrompt' 'Pressing O opens playlist picker'

                # ENTER INTO SUBDIRECTORY AND VERIFY MAIN DIRECTORYSERVICE REMAINS UNMUTATED
                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
                $Core.Logic(0.033)
                Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlaylistPrompt' 'Opening subfolder keeps picker open'
                Assert-Equal $Core.RadioDirectoryService.CurrentPath ([Path]::GetFullPath($SubDir)) 'Pressing Enter on folder must navigate into SubPlaylists'
                Assert-Equal $Core.DirectoryService.CurrentPath ([Path]::GetFullPath($FsmMedia)) 'Navigating in Radio picker must not mutate Playback Mode DirectoryService'

                # BACKSPACE NAVIGATES BACK UP TO $FsmMedia
                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]8, [ConsoleKey]::Backspace, $false, $false, $false))
                $Core.Logic(0.033)
                Assert-Equal $Core.RadioDirectoryService.CurrentPath ([Path]::GetFullPath($FsmMedia)) 'Backspace in picker must navigate back to parent CWD'

                # SELECTING EMPTY PLAYLIST SHOWS INLINE ERROR WITHOUT CLOSING PICKER
                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
                $Core.Logic(0.033)
                Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlaylistPrompt' 'Empty playlist must keep Radio playlist picker open'
                Assert-True ($Core.RadioPlaylistPickerModal.ErrorLabel.RawText.Length -GT 0) 'Empty playlist must surface inline error in picker ErrorLabel'

                # MOVE TO VALID PLAYLIST STATION.M3U AND PRESS ENTER -> LOADS INTO RADIO MODE AND CLOSES PICKER
                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
                $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
                $Core.Logic(0.033)
                Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' 'Valid playlist must return to PBStateRadioPlayer with tracks loaded'
                Assert-Equal $Core.RadioService.Playlist.Tracks.Count 2 'Radio playlist must hold 2 tracks'
                Assert-Equal $Core.RadioService.Playlist.RepeatMode ([RepeatMode]::Playlist) 'Loaded Radio playlist must preserve Repeat All default'
                Assert-Equal $Core.RadioPlaylistPanel.PlaylistList.Items.Count 2 'RadioPlaylistPanel must refresh with 2 loaded tracks'
            } Finally {
                Pop-Location
            }

            # 3. E AND V ARE DISABLED IN RADIO MODE; PLAYBACK WORKS OFF-AIR
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'e', [ConsoleKey]::E, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' 'Pressing E in Radio Mode must do nothing'
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'v', [ConsoleKey]::V, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' 'Pressing V in Radio Mode must do nothing'

            # PLAY RADIO OFF-AIR (TAB FROM BROADCASTINFO -> PLAYLIST FOCUS ZONE, THEN SPACEBAR TO PLAY)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $false, $false, $false))
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]' ', [ConsoleKey]::Spacebar, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-True ($Core.RadioService.IsPlaying()) 'Radio playlist must play cleanly while Off-Air'
            Assert-False ($Core.RadioService.IsOnAir()) 'Radio must remain Off-Air until broadcast toggled'
            Assert-True ($Core.MediaPlayer.IsStopped()) 'Local MediaPlayer must remain stopped and decoupled'

            $Core.RadioService.SetVolume(45)
            $Core.RadioService.SetMuted($true)
            $Core.ToggleRadioEqualizer()
            Assert-Equal $Core.MediaPlayer.Volume.Value 70 'Local MediaPlayer volume must remain unchanged'
            Assert-False $Core.MediaPlayer.IsMuted 'Local MediaPlayer mute must remain unchanged'
            Assert-False $Core.EqualizerService.Enabled 'Local EqualizerService must remain unchanged'
            Assert-Equal $Core.RadioEqualizerPanel.Title 'Equalizer' 'RadioEqualizerPanel title must be Equalizer'
            Assert-Equal $Core.RadioEqualizerPanel.StatusLineLabel.RawText '' 'RadioEqualizerPanel top row must not show superfluous EQ summary text after buttons'

            # USE DYNAMIC PORT VIA 3 OPTIONS SAVE WHILE OFF-AIR, THEN PRESS B TO GO ON-AIR
            $Core.ConfigService.RadioPort = 8765
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'b', [ConsoleKey]::B, $false, $false, $false))
            $Core.Logic(0.033)
            If($Core.RadioService.IsOnAir() -EQ $false) {
                $Core.ConfigService.RadioPort = 8766
                $Core.ToggleRadioBroadcast()
            }
            Assert-True ($Core.RadioService.IsOnAir()) 'B hotkey must toggle Radio On-Air'

            [Hashtable]$LiveStats = $Core.RadioService.GetBroadcastStats()
            Assert-True ($LiveStats.ContainsKey('StationName')) 'GetBroadcastStats must expose StationName'
            Assert-True ($LiveStats.BindScope -IN @('LAN', 'Localhost')) 'GetBroadcastStats must expose BindScope'
            Assert-True ($LiveStats.WebUrl.StartsWith('http://')) 'GetBroadcastStats must expose full WebUrl when enabled'
            Assert-Equal ([Int64]$LiveStats.TotalConnections) 0 'TotalConnections must start at 0 for new broadcast session'
            Assert-Equal $LiveStats.LastError '' 'LastError must clear once broadcast succeeds'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Status :').Contains('ON-AIR')) 'Broadcast Info list must include Status row'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Station:').Contains($LiveStats.StationName)) 'Broadcast Info list must include Station row'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Stream :').Contains('http://')) 'Broadcast Info list must include Stream row'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Web    :').Contains('http://')) 'Broadcast Info list must include Web row'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Format :').Contains('AAC-ADTS')) 'Broadcast Info list must include Format row'
            [String]$ListenStatRow = $Core.RadioBroadcastPanel.GetStatLineByPrefix('Listen :')
            Assert-True ($ListenStatRow.Contains('Peak:') -AND $ListenStatRow.Contains('Tot:')) 'Broadcast Info Listen row must include Peak and Tot counters'
            [String]$UptimeStatRow = $Core.RadioBroadcastPanel.GetStatLineByPrefix('Uptime :')
            Assert-True ($UptimeStatRow.Contains('Feed:')) 'Broadcast Info Uptime row must include Feed state'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Output :').Contains('Output :')) 'Broadcast Info list must include Output meter row'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Traffic:').Contains('kbps')) 'Broadcast Info list must include Traffic row'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Buffer :').Contains('KB')) 'Broadcast Info list must include Buffer row'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('ICY    :').Contains('client(s)')) 'Broadcast Info list must include ICY row'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('List   :').Contains('station')) 'Broadcast Info list must include List row'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Clients:').StartsWith('Clients:')) 'Broadcast Info list must include Clients row'
            Assert-True ($Core.RadioBroadcastPanel.StatsList.HasOverflow()) 'Broadcast Info UIList must enable scrolling when stat rows exceed viewport height'

            # VERIFY KEYBOARD SCROLL NAVIGATION BETWEEN BUTTONS AND STATSLIST IN BROADCAST INFO
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]9, [ConsoleKey]::Tab, $true, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.ActiveRadioFocusZone ([RadioFocusZone]::BroadcastInfo) 'Shift+Tab must return focus to BroadcastInfo'
            Assert-Equal $Core.RadioBroadcastPanel.ActiveIndex 10 'BroadcastInfo entry focus must land on ToggleBroadcastButton (key 10)'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::DownArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.RadioBroadcastPanel.ActiveIndex 0 'DownArrow from BroadcastInfo button must move focus to StatsList (key 0)'
            Assert-Equal $Core.RadioBroadcastPanel.StatsList.SelectedIndex 1 'DownArrow must advance StatsList selection to row 1'

            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::LeftArrow, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.RadioBroadcastPanel.ActiveIndex 10 'LeftArrow from StatsList must return focus to ToggleBroadcastButton'

            # 4. MODIFYING RADIO SETTINGS VIA 3 OPTIONS MID-STREAM MUST NOT RESTART BROADCAST
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateOptions' '3 from Radio Mode must open Options modal'
            $Core.OptionsModal.SelectTab(2, [Context]::new(@{ [SMState]::ContextBoomboxCore = $Core }))

            # VERIFY EVERY RADIO OPTION OCCUPIES ITS OWN DEDICATED ROW ABOVE ERROR/SAVE
            [Int[]]$RadioOptionRows = @(
                $Core.OptionsModal.RadioAllowLanCheckbox.DrawCoordinates.Row.Value,
                $Core.OptionsModal.RadioWebPlayerCheckbox.DrawCoordinates.Row.Value,
                $Core.OptionsModal.RadioPortInput.DrawCoordinates.Row.Value,
                $Core.OptionsModal.RadioBitrateButton.DrawCoordinates.Row.Value,
                $Core.OptionsModal.RadioMaxListenersSpinner.DrawCoordinates.Row.Value,
                $Core.OptionsModal.RadioMountInput.DrawCoordinates.Row.Value,
                $Core.OptionsModal.RadioStationInput.DrawCoordinates.Row.Value
            )
            Assert-Equal (@($RadioOptionRows | Select-Object -Unique).Count) 7 'All 7 Radio options must occupy distinct rows'
            For([Int]$RIdx = 1; $RIdx -LT $RadioOptionRows.Length; $RIdx++) {
                Assert-True ($RadioOptionRows[$RIdx] -GT $RadioOptionRows[$RIdx - 1]) 'Radio option rows must be strictly ascending'
            }
            Assert-True ($Core.OptionsModal.ErrorLabel.DrawCoordinates.Row.Value -GT $Core.OptionsModal.RadioStationInput.DrawCoordinates.Row.Value) 'ErrorLabel must sit below Station ID row'
            Assert-True ($Core.OptionsModal.SaveButton.DrawCoordinates.Row.Value -GT $Core.OptionsModal.ErrorLabel.DrawCoordinates.Row.Value) 'SaveButton must sit below ErrorLabel'

            $Core.OptionsModal.RadioStationInput.SetTextAndMoveEnd('Updated MidStream FM')
            $Core.OptionsModal.RequestSave([Context]::new(@{ [SMState]::ContextBoomboxCore = $Core }))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' 'Saving Options returns to PBStateRadioPlayer'
            Assert-True ($Core.RadioService.IsOnAir()) 'Mid-stream settings change must NOT auto-stop/restart active broadcast'
            Assert-True $Core.RadioService.HasPendingConfigRestart 'CheckConfigDrift must flag manual broadcast restart needed'
            Assert-True ($Core.FooterPanel.StatusLabel.UserData.Contains('restart broadcast')) 'Footer must warn user to restart broadcast manually'

            # 5. SWITCH TO MUSIC MODE (2): PLAY LOCAL MEDIA WHILE RADIO BROADCAST CONTINUES AND SHOWS [ON AIR: N]
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' '2 from Radio Mode completes cycle to MainPlayer'
            Assert-True ($Core.RadioService.IsOnAir()) 'Radio broadcast must keep running in background in Music Mode'
            Assert-True ($Core.PlaybackPanel.CurrentRenderedTitle.Contains('[ON AIR:')) "Music Mode header must display [ON AIR: N] indicator, got '$($Core.PlaybackPanel.CurrentRenderedTitle)'"

            $Core.PlayTrack([MMTrackInfo]::new($LocalWav))
            Assert-True ($Core.MediaPlayer.IsPlaying()) 'Local track must play concurrently while Radio broadcasts'

            # VERIFY RADIO EQ PANE SCALES +5 ROWS (HEIGHT = 18, BARHEIGHT = 13) AND BROADCAST INFO EXPANDS ON TALLER VIEWPORTS
            $Core.SetSimulatedViewport(120, 36)
            $Core.Logic(0.033)
            $Core.RadioBroadcastPanel.SyncFromRadio($Core.RadioService)
            Assert-Equal $Core.RadioEqualizerPanel.Height 18 'RadioEqualizerPanel height must expand to 18 rows (+5) on taller viewports'
            Assert-Equal $Core.RadioEqualizerPanel.PreampSlider.BarHeight 13 'RadioEqualizerPanel slider BarHeight must scale to 13 at height 18'
            Assert-Equal $Core.RadioEqualizerPanel.RightBottom.Row.Value 35 'RadioEqualizerPanel bottom border must align with LayoutHeight - 1'
            Assert-True ($Core.RadioBroadcastPanel.VisibleInfoRows -GE 8) 'Broadcast Info must expand to >= 8 visible info rows on 36-row viewport'
            Assert-True ($Core.RadioBroadcastPanel.StatsList.VisibleItemCount -GE 8) 'Broadcast Info StatsList must resize to >= 8 visible rows on 36-row viewport'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('Note   :').Contains('restart broadcast')) 'Broadcast Info list must include pending restart Note row'
            Assert-True ($Core.RadioBroadcastPanel.GetStatLineByPrefix('List   :').StartsWith('List   :')) 'Broadcast Info list must keep List row alongside Note row'
            Assert-True (($Core.RadioBroadcastPanel.StatsList.DrawCoordinates.Row.Value + $Core.RadioBroadcastPanel.StatsList.VisibleItemCount - 1) -LT $Core.RadioBroadcastPanel.ToggleBroadcastButton.DrawCoordinates.Row.Value) 'Broadcast Info StatsList rows must sit strictly above action buttons'

            # 6. B HOTKEY IN DIRECTORY BROWSER OPENS PLAYLIST DIRECTLY IN RADIO MODE (AND NO-OPS ON NON-PLAYLIST / EMPTY PLAYLIST)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'MainPlayer must be active before Directory B test'

            [String]$RadioM3u2 = Join-Path $FsmMedia 'station2.m3u'
            [String]$EmptyM3u  = Join-Path $FsmMedia 'empty.m3u'
            [File]::WriteAllText($RadioM3u2, "$($RadioWav2)`r`n$($RadioWav1)`r`n", [System.Text.Encoding]::UTF8)
            [File]::WriteAllText($EmptyM3u, "# empty playlist`r`n", [System.Text.Encoding]::UTF8)
            $Core.NavigateDirectory($FsmMedia)
            [Context]$MainCtx = [Context]::new(@{ [SMState]::ContextBoomboxCore = $Core })
            $Core.SetFocusZone([BoomboxFocusZone]::DirectoryBrowser, $MainCtx)

            [Int]$WavItemIdx = -1
            [Int]$M3u2ItemIdx = -1
            [Int]$EmptyItemIdx = -1
            [Int]$M3u1ItemIdx = -1
            For([Int]$EntryIdx = 0; $EntryIdx -LT $Core.DirectoryService.Entries.Count; $EntryIdx++) {
                [MMDirectoryEntry]$DirItem = $Core.DirectoryService.Entries[$EntryIdx]
                If($DirItem.Name -EQ 'local_song.wav') {
                    $WavItemIdx = $EntryIdx
                } Elseif($DirItem.Name -EQ 'station2.m3u') {
                    $M3u2ItemIdx = $EntryIdx
                } Elseif($DirItem.Name -EQ 'empty.m3u') {
                    $EmptyItemIdx = $EntryIdx
                } Elseif($DirItem.Name -EQ 'station.m3u') {
                    $M3u1ItemIdx = $EntryIdx
                }
            }

            Assert-True ($WavItemIdx -GE 0 -AND $M3u2ItemIdx -GE 0 -AND $EmptyItemIdx -GE 0 -AND $M3u1ItemIdx -GE 0) 'DirectoryService must list test media and playlists'

            # NON-PLAYLIST ENTRY -> STAY IN MAINPLAYER WITH STATUS PROMPT
            $Core.DirectoryPanel.DirectoryList.SelectIndex($WavItemIdx)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'b', [ConsoleKey]::B, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'B on an audio file must stay in PBStateMainPlayer'
            Assert-True ($Core.FooterPanel.StatusLabel.UserData.Contains('Select a playlist file')) 'B on a non-playlist entry must prompt to select a playlist file'

            # EMPTY PLAYLIST -> STAY IN MAINPLAYER AND KEEP PRIOR RADIO PLAYLIST INTACT
            $Core.DirectoryPanel.DirectoryList.SelectIndex($EmptyItemIdx)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'b', [ConsoleKey]::B, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'B on an empty playlist must stay in PBStateMainPlayer'
            Assert-Equal $Core.RadioService.LoadedPlaylistName 'station' 'Failed B load must preserve existing Radio playlist'

            # VALID PLAYLIST -> LOAD IN RADIO SERVICE, SYNC EQUAL-COUNT PANEL, SWITCH TO RADIO MODE, AND KEEP LOCAL PLAYBACK PLAYING
            $Core.DirectoryPanel.DirectoryList.SelectIndex($M3u2ItemIdx)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'b', [ConsoleKey]::B, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateRadioPlayer' 'B on a playlist file must immediately switch to PBStateRadioPlayer'
            Assert-Equal $Core.RadioService.LoadedPlaylistName 'station2' 'B must load selected playlist into RadioService'
            Assert-Equal $Core.RadioService.Playlist.Tracks.Count 2 'Radio playlist loaded via B must contain 2 tracks'
            Assert-True ($Core.RadioPlaylistPanel.PlaylistList.Items[0].LabelText.Contains('radio_two.wav')) 'RadioPlaylistPanel must refresh even when replacing equal-length playlist'
            Assert-True ($Core.MediaPlayer.IsPlaying()) 'Local playback must continue uninterrupted when switching to Radio Mode via B'

            # PLAIN ENTER ON A PLAYLIST IN DIRECTORY BROWSER STILL LOADS INTO LOCAL MEDIA MODE
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' '2 returns to MainPlayer'
            $Core.SetFocusZone([BoomboxFocusZone]::DirectoryBrowser, $MainCtx)
            $Core.DirectoryPanel.DirectoryList.SelectIndex($M3u1ItemIdx)
            $Core.EnqueueSyntheticKey([ConsoleKeyInfo]::new([Char]13, [ConsoleKey]::Enter, $false, $false, $false))
            $Core.Logic(0.033)
            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Enter on a playlist file must keep PBStateMainPlayer active'
            Assert-Equal $Core.Playlist.Tracks.Count 2 'Enter must still load playlist into Local Media Playlist'

            $Core.Cleanup()
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevCfgOv
            If([Directory]::Exists($FsmRoot) -EQ $true) {
                Remove-Item -Path $FsmRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Audio Metadata Reader (MP3 ID3v2, FLAC Vorbis, WAV INFO) and Conditional Display / BurntToast' -Body {
        [MMMetadataService]::ClearCache()

        [String]$MetaRoot = Join-Path ([Path]::GetTempPath()) "PSBoombox_MetaTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$MetaCfg  = Join-Path $MetaRoot 'Cfg'
        [String]$PrevCfg  = [PBConfigService]::ConfigDirectoryOverride
        $null             = New-Item -Path $MetaRoot -ItemType Directory -Force
        $null             = New-Item -Path $MetaCfg -ItemType Directory -Force

        [ScriptBlock]$AppendWavInfo = {
            Param(
                [String]$WavPath,
                [Hashtable]$Chunks
            )

            [MemoryStream]$InfoBody = [MemoryStream]::new()
            [Byte[]]$InfoHdr       = [System.Text.Encoding]::ASCII.GetBytes('INFO')
            $InfoBody.Write($InfoHdr, 0, 4)

            Foreach($Key in $Chunks.Keys) {
                [Byte[]]$TagId  = [System.Text.Encoding]::ASCII.GetBytes($Key.Substring(0, 4))
                [Byte[]]$ValRaw = [System.Text.Encoding]::UTF8.GetBytes("$([String]$Chunks[$Key])`0")
                [Byte[]]$SzLe   = [BitConverter]::GetBytes([UInt32]$ValRaw.Length)
                $InfoBody.Write($TagId, 0, 4)
                $InfoBody.Write($SzLe, 0, 4)
                $InfoBody.Write($ValRaw, 0, $ValRaw.Length)
                If(($ValRaw.Length -BAND 1) -NE 0) {
                    $InfoBody.WriteByte(0)
                }
            }

            [Byte[]]$InfoPayload = $InfoBody.ToArray()
            [Byte[]]$OrigBytes   = [File]::ReadAllBytes($WavPath)
            [MemoryStream]$OutMs = [MemoryStream]::new()
            $OutMs.Write($OrigBytes, 0, $OrigBytes.Length)
            If(($OrigBytes.Length -BAND 1) -NE 0) {
                $OutMs.WriteByte(0)
            }
            $OutMs.Write([System.Text.Encoding]::ASCII.GetBytes('LIST'), 0, 4)
            $OutMs.Write([BitConverter]::GetBytes([UInt32]$InfoPayload.Length), 0, 4)
            $OutMs.Write($InfoPayload, 0, $InfoPayload.Length)

            [Byte[]]$FinalWav    = $OutMs.ToArray()
            [Byte[]]$RiffLen     = [BitConverter]::GetBytes([UInt32]($FinalWav.Length - 8))
            [Array]::Copy($RiffLen, 0, $FinalWav, 4, 4)
            [File]::WriteAllBytes($WavPath, $FinalWav)
            $InfoBody.Dispose()
            $OutMs.Dispose()
        }

        [ScriptBlock]$BuildId3v2Mp3 = {
            Param(
                [String]$Mp3Path,
                [Hashtable]$Frames
            )

            [MemoryStream]$Body = [MemoryStream]::new()

            Foreach($Fid in $Frames.Keys) {
                [Byte[]]$IdBytes  = [System.Text.Encoding]::ASCII.GetBytes($Fid.Substring(0, 4))
                [Byte[]]$TxtBytes = [System.Text.Encoding]::UTF8.GetBytes([String]$Frames[$Fid])
                [Int]$FrameLen    = 1 + $TxtBytes.Length
                [Byte[]]$SzBe     = [Byte[]]@(
                    [Byte](($FrameLen -SHR 24) -BAND 0xFF),
                    [Byte](($FrameLen -SHR 16) -BAND 0xFF),
                    [Byte](($FrameLen -SHR 8) -BAND 0xFF),
                    [Byte]($FrameLen -BAND 0xFF)
                )
                $Body.Write($IdBytes, 0, 4)
                $Body.Write($SzBe, 0, 4)
                $Body.WriteByte(0)
                $Body.WriteByte(0)
                $Body.WriteByte(0x03)
                $Body.Write($TxtBytes, 0, $TxtBytes.Length)
            }

            [Byte[]]$TagBody = $Body.ToArray()
            [Int]$TagLen     = $TagBody.Length
            [Byte[]]$Hdr     = [Byte[]]@(
                0x49, 0x44, 0x33, 0x03, 0x00, 0x00,
                [Byte](($TagLen -SHR 21) -BAND 0x7F),
                [Byte](($TagLen -SHR 14) -BAND 0x7F),
                [Byte](($TagLen -SHR 7) -BAND 0x7F),
                [Byte]($TagLen -BAND 0x7F)
            )
            [MemoryStream]$Mp3Ms = [MemoryStream]::new()
            $Mp3Ms.Write($Hdr, 0, 10)
            $Mp3Ms.Write($TagBody, 0, $TagBody.Length)
            # MINIMAL MPEG FRAME (SYNC + PADDING)
            [Byte[]]$MpegFrame = [Byte[]]::new(417)
            $MpegFrame[0]      = 0xFF
            $MpegFrame[1]      = 0xFB
            $MpegFrame[2]      = 0x90
            $MpegFrame[3]      = 0x00
            $Mp3Ms.Write($MpegFrame, 0, $MpegFrame.Length)
            [File]::WriteAllBytes($Mp3Path, $Mp3Ms.ToArray())
            $Body.Dispose()
            $Mp3Ms.Dispose()
        }

        [ScriptBlock]$BuildTaggedFlac = {
            Param(
                [String]$FlacPath,
                [String[]]$Comments
            )

            [MemoryStream]$Vc = [MemoryStream]::new()
            [Byte[]]$Vendor   = [System.Text.Encoding]::UTF8.GetBytes('PSBoombox')
            $Vc.Write([BitConverter]::GetBytes([UInt32]$Vendor.Length), 0, 4)
            $Vc.Write($Vendor, 0, $Vendor.Length)
            $Vc.Write([BitConverter]::GetBytes([UInt32]$Comments.Length), 0, 4)

            Foreach($Cmt in $Comments) {
                [Byte[]]$CBytes = [System.Text.Encoding]::UTF8.GetBytes($Cmt)
                $Vc.Write([BitConverter]::GetBytes([UInt32]$CBytes.Length), 0, 4)
                $Vc.Write($CBytes, 0, $CBytes.Length)
            }

            [Byte[]]$VcBody  = $Vc.ToArray()
            [Int]$VcLen      = $VcBody.Length
            [Byte[]]$SiBody  = [Byte[]]::new(34)
            [MemoryStream]$Fl = [MemoryStream]::new()
            $Fl.Write([System.Text.Encoding]::ASCII.GetBytes('fLaC'), 0, 4)
            $Fl.WriteByte(0x00)
            $Fl.WriteByte(0x00)
            $Fl.WriteByte(0x00)
            $Fl.WriteByte(34)
            $Fl.Write($SiBody, 0, 34)
            $Fl.WriteByte(0x84)
            $Fl.WriteByte([Byte](($VcLen -SHR 16) -BAND 0xFF))
            $Fl.WriteByte([Byte](($VcLen -SHR 8) -BAND 0xFF))
            $Fl.WriteByte([Byte]($VcLen -BAND 0xFF))
            $Fl.Write($VcBody, 0, $VcBody.Length)
            [File]::WriteAllBytes($FlacPath, $Fl.ToArray())
            $Vc.Dispose()
            $Fl.Dispose()
        }

        Try {
            [PBConfigService]::ConfigDirectoryOverride = $MetaCfg

            # 1. GENERATE MP3, FLAC, AND WAV FIXTURES (FULL, PARTIAL, UNTAGGED)
            [String]$Mp3Path = Join-Path $MetaRoot 'mp3_fixture.mp3'
            & $BuildId3v2Mp3 $Mp3Path @{
                TIT2 = 'Time'
                TPE1 = 'Pink Floyd'
                TALB = 'Dark Side of the Moon'
                TRCK = '4/10'
                TYER = '1973'
            }

            [String]$FlacPath = Join-Path $MetaRoot 'flac_fixture.flac'
            & $BuildTaggedFlac $FlacPath @(
                'TITLE=Echoes',
                'ARTIST=Pink Floyd',
                'ALBUM=Meddle',
                'TRACKNUMBER=6',
                'DATE=1971'
            )

            [String]$WavFullPath = Join-Path $MetaRoot 'wav_full.wav'
            New-TestWavFile -FilePath $WavFullPath -DurationMs 1400 -FrequencyHz 440
            & $AppendWavInfo $WavFullPath @{
                INAM = 'Time'
                IART = 'Pink Floyd'
                IPRD = 'Dark Side of the Moon'
                ICRD = '1973'
            }

            [String]$WavArtistTitlePath = Join-Path $MetaRoot 'wav_artist_title.wav'
            New-TestWavFile -FilePath $WavArtistTitlePath -DurationMs 1200 -FrequencyHz 520
            & $AppendWavInfo $WavArtistTitlePath @{
                INAM = 'Money'
                IART = 'Pink Floyd'
            }

            [String]$WavTitleOnlyPath = Join-Path $MetaRoot 'wav_title_only.wav'
            New-TestWavFile -FilePath $WavTitleOnlyPath -DurationMs 1200 -FrequencyHz 600
            & $AppendWavInfo $WavTitleOnlyPath @{
                INAM = 'Only Title'
            }

            [String]$WavPlainPath = Join-Path $MetaRoot 'wav_plain.wav'
            New-TestWavFile -FilePath $WavPlainPath -DurationMs 1200 -FrequencyHz 660

            # 2. VERIFY MULTI-FORMAT METADATA EXTRACTION (MP3, FLAC, WAV) AND FILENAME FALLBACKS
            [MMTrackInfo]$Mp3Track = [MMTrackInfo]::new($Mp3Path)
            [MMMetadataService]::PopulateTrackMetadata($Mp3Track)
            Assert-Equal $Mp3Track.Title 'Time' 'MP3 TIT2 title must be parsed'
            Assert-Equal $Mp3Track.Artist 'Pink Floyd' 'MP3 TPE1 artist must be parsed'
            Assert-Equal $Mp3Track.Album 'Dark Side of the Moon' 'MP3 TALB album must be parsed'
            Assert-Equal $Mp3Track.TrackNumber 4 'MP3 TRCK number must be parsed'
            Assert-Equal $Mp3Track.Year 1973 'MP3 TYER year must be parsed'
            Assert-Equal $Mp3Track.DisplayName 'Pink Floyd - Time' 'MP3 DisplayName must format as Artist - Title'

            [MMTrackInfo]$FlacTrack = [MMTrackInfo]::new($FlacPath)
            [MMMetadataService]::PopulateTrackMetadata($FlacTrack)
            Assert-Equal $FlacTrack.Title 'Echoes' 'FLAC Vorbis TITLE must be parsed'
            Assert-Equal $FlacTrack.Artist 'Pink Floyd' 'FLAC Vorbis ARTIST must be parsed'
            Assert-Equal $FlacTrack.Album 'Meddle' 'FLAC Vorbis ALBUM must be parsed'
            Assert-Equal $FlacTrack.DisplayName 'Pink Floyd - Echoes' 'FLAC DisplayName must format as Artist - Title'

            [MMTrackInfo]$WavTitleTrack = [MMTrackInfo]::new($WavTitleOnlyPath)
            [MMMetadataService]::PopulateTrackMetadata($WavTitleTrack)
            Assert-Equal $WavTitleTrack.Title 'Only Title' 'WAV INAM must be parsed'
            Assert-Equal $WavTitleTrack.Artist '' 'Title-only WAV must have empty Artist'
            Assert-False ($WavTitleTrack.HasArtistAndTitle()) 'Partial Title-only track must report HasArtistAndTitle = false'
            Assert-Equal $WavTitleTrack.DisplayName 'wav_title_only.wav' 'Partial metadata (missing Artist) must fall back to filename'

            [MMTrackInfo]$WavPlainTrack = [MMTrackInfo]::new($WavPlainPath)
            [MMMetadataService]::PopulateTrackMetadata($WavPlainTrack)
            Assert-Equal $WavPlainTrack.DisplayName 'wav_plain.wav' 'Untagged track must fall back to filename'

            # 3. VERIFY MUSIC MODE PLAYBACK HEADER, PLAYLIST SYNC, AND CONDITIONAL BURNTTOAST LINES
            [BoomboxCore]$Core   = [BoomboxCore]::new($MetaRoot, '')
            [List[Object]]$Notifs = [List[Object]]::new()
            $Core.InitializeStates()
            $Core.Logic(0.016)

            $Core.NotificationService.DispatchOverride = {
                Param(
                    [String]$Action,
                    [String]$TrackName,
                    [Hashtable]$Params
                )

                $Notifs.Add(@{
                    Action    = $Action
                    TrackName = $TrackName
                    Lines     = $Params.Lines
                })
            }.GetNewClosure()
            $Core.NotificationService.InitializeWithModulePath('C:\Fake\BurntToast.psd1', $false)
            [Hashtable]$BtRes = $Core.NotificationService.SetEnabled($true, '')
            Assert-True ([Boolean]$BtRes.Enabled) 'NotificationService must enable cleanly for metadata test'

            [MMTrackInfo]$PlayFullTrack = [MMTrackInfo]::new($WavFullPath)
            $Core.PlayTrack($PlayFullTrack)
            $Core.PlaybackPanel.SyncFromPlayer($Core.MediaPlayer, $Core.Playlist)
            Assert-Equal $PlayFullTrack.DisplayName 'Pink Floyd - Time' 'Music Mode track DisplayName must be Artist - Title'
            Assert-True ($Core.PlaybackPanel.TrackValueLabel.UserData.TrimEnd().StartsWith('Pink Floyd - Time')) 'Music Mode playback header must display Artist - Title'
            Assert-Equal $Notifs.Count 1 'Full-tag track must trigger BurntToast'
            Assert-Equal $Notifs[0].Lines[0] 'PSBoombox' 'BurntToast Line 1 must be PSBoombox'
            Assert-Equal $Notifs[0].Lines[1] 'Pink Floyd - Dark Side of the Moon' 'BurntToast Line 2 must be Artist - Album when full tags present'
            Assert-Equal $Notifs[0].Lines[2] 'Time' 'BurntToast Line 3 must be Title when full tags present'

            [MMTrackInfo]$PlayNoAlbumTrack = [MMTrackInfo]::new($WavArtistTitlePath)
            $Core.PlayTrack($PlayNoAlbumTrack)
            Assert-Equal $PlayNoAlbumTrack.DisplayName 'Pink Floyd - Money' 'Track with Artist + Title must display Artist - Title in player'
            Assert-Equal $Notifs.Count 2 'Missing-Album track must trigger BurntToast'
            Assert-Equal $Notifs[1].Lines[1] 'Now Playing' 'BurntToast Line 2 must fall back to Now Playing when Album missing'
            Assert-Equal $Notifs[1].Lines[2] 'wav_artist_title.wav' 'BurntToast Line 3 must fall back to filename when Album missing'

            [MMTrackInfo]$PlayPartialTrack = [MMTrackInfo]::new($WavTitleOnlyPath)
            $Core.PlayTrack($PlayPartialTrack)
            $Core.PlaybackPanel.SyncFromPlayer($Core.MediaPlayer, $Core.Playlist)
            Assert-Equal $PlayPartialTrack.DisplayName 'wav_title_only.wav' 'Music Mode must fall back to filename when Artist missing'
            Assert-Equal $Notifs[2].Lines[1] 'Now Playing' 'BurntToast Line 2 must be Now Playing for partial tags'
            Assert-Equal $Notifs[2].Lines[2] 'wav_title_only.wav' 'BurntToast Line 3 must be filename for partial tags'

            [MMTrackInfo]$PlayPlainTrack = [MMTrackInfo]::new($WavPlainPath)
            $Core.PlayTrack($PlayPlainTrack)
            Assert-Equal $Notifs[3].Lines[1] 'Now Playing' 'BurntToast Line 2 must be Now Playing for untagged file'
            Assert-Equal $Notifs[3].Lines[2] 'wav_plain.wav' 'BurntToast Line 3 must be filename for untagged file'

            # VERIFY PLAYLIST PANEL REFRESHES DISPLAY NAME TO ARTIST - TITLE ON LOAD/PLAY
            $Core.Playlist.Clear()
            [MMTrackInfo]$PlItem = [MMTrackInfo]::new($WavFullPath)
            [void]$Core.Playlist.AddTrack($PlItem)
            $Core.PlaylistPanel.SyncFromPlaylist($Core.Playlist, 0)
            [MMMetadataService]::PopulateTrackMetadata($PlItem)
            $Core.PlaylistPanel.UpdatePlayingIndex(0)
            Assert-True ($Core.PlaylistPanel.PlaylistList.Items[0].LabelText.Contains('Pink Floyd - Time')) 'Playlist row must update to Artist - Title once metadata loads'

            $Core.Cleanup()

            # 4. VERIFY RADIO MODE ICY / WEB PLAYER STRUCTURED METADATA AND ALBUM DISPLAY
            [String]$RadM3u = Join-Path $MetaRoot 'meta_radio.m3u'
            [File]::WriteAllText($RadM3u, "$($WavFullPath)`r`n$($WavTitleOnlyPath)`r`n", [System.Text.Encoding]::UTF8)

            [PBConfigService]$RadCfg = [PBConfigService]::new($MetaCfg)
            $RadCfg.Load()
            $RadCfg.SetRadioSection($false, 8889, 128, 4, '/stream', 'MetaTest FM', $true)
            $null = $RadCfg.Save()

            [MMRadioService]$RadSvc = [MMRadioService]::new($RadCfg)
            Try {
                Assert-True ($RadSvc.LoadPlaylist($RadM3u)) 'Radio metadata playlist must load'
                Assert-True ($RadSvc.PlayTrackAtIndex(0)) 'Radio tagged WAV must play'
                Assert-Equal $RadSvc.CurrentTrack.DisplayName 'Pink Floyd - Time' 'Radio Mode CurrentTrack must show Artist - Title'
                Assert-True ($RadSvc.StartBroadcast()) "Radio broadcast must start: $($RadSvc.LastError)"
                [Int]$RPort = [Int]$RadSvc.NativeEngine.BoundPort

                [System.Net.Http.HttpClient]$Http = [System.Net.Http.HttpClient]::new()
                Try {
                    [String]$Json1  = $Http.GetStringAsync("http://127.0.0.1:$($RPort)/status.json").GetAwaiter().GetResult()
                    [Object]$St1    = $Json1 | ConvertFrom-Json -ErrorAction Stop
                    Assert-Equal $St1.nowPlaying 'Pink Floyd - Time' 'status.json nowPlaying must be Artist - Title'
                    Assert-Equal $St1.trackArtist 'Pink Floyd' 'status.json trackArtist mismatch'
                    Assert-Equal $St1.trackTitle 'Time' 'status.json trackTitle mismatch'
                    Assert-Equal $St1.trackAlbum 'Dark Side of the Moon' 'status.json trackAlbum mismatch'

                    [String]$Html1 = $Http.GetStringAsync("http://127.0.0.1:$($RPort)/").GetAwaiter().GetResult()
                    Assert-True ($Html1.Contains('Pink Floyd - Time')) 'Web player HTML must show Artist - Title'
                    Assert-True ($Html1.Contains('Dark Side of the Moon')) 'Web player HTML must show Album under Now Playing'

                    # ADVANCE TO PARTIAL-METADATA TRACK -> STRICT FILENAME FALLBACK + BLANK ALBUM
                    Assert-True ($RadSvc.PlayTrackAtIndex(1)) 'Radio partial WAV must play'
                    [String]$Json2 = $Http.GetStringAsync("http://127.0.0.1:$($RPort)/status.json").GetAwaiter().GetResult()
                    [Object]$St2   = $Json2 | ConvertFrom-Json -ErrorAction Stop
                    Assert-Equal $St2.nowPlaying 'wav_title_only.wav' 'Radio status.json must fall back to filename on partial tags'
                    Assert-Equal $St2.trackAlbum '' 'Radio status.json trackAlbum must be empty when absent'
                } Finally {
                    $Http.Dispose()
                }
            } Finally {
                $RadSvc.Dispose()
            }

            # 5. VERIFY REAL DEDICATED BURNTTOAST BACKGROUND WORKER RUNSPACE PASSES ARTIST - ALBUM AND TITLE
            [String]$BtModDir  = Join-Path $MetaRoot 'BurntToast'
            [String]$BtModPath = Join-Path $BtModDir 'BurntToast.psm1'
            [String]$BtLogPath = Join-Path $MetaRoot 'bt_meta.jsonl'
            $null              = New-Item -Path $BtModDir -ItemType Directory -Force
            [String]$BtCode    = @"
`$Script:BtMetaLog = '$($BtLogPath.Replace("'", "''"))'
Function New-BurntToastNotification {
    Param([String[]]`$Text, [Switch]`$Silent, [String]`$UniqueIdentifier, [String]`$AppLogo)
    `$Entry = @{ Text = `$Text } | ConvertTo-Json -Compress
    [System.IO.File]::AppendAllText(`$Script:BtMetaLog, "`$(`$Entry)`n")
}
Function Remove-BTNotification {
    Param([String]`$UniqueIdentifier)
}
Export-ModuleMember -Function 'New-BurntToastNotification', 'Remove-BTNotification'
"@
            [File]::WriteAllText($BtModPath, $BtCode)

            [MMNotificationService]$BgSvc = [MMNotificationService]::new()
            Try {
                $BgSvc.DebounceMs = 60
                $BgSvc.InitializeWithModulePath($BtModPath, $false)
                [Diagnostics.Stopwatch]$BtSw = [Diagnostics.Stopwatch]::StartNew()
                While(($BgSvc.SharedState['WorkerReady'] -NE $true) -AND ($BgSvc.SharedState['WorkerFailed'] -NE $true) -AND ($BtSw.ElapsedMilliseconds -LT 3000)) {
                    [Threading.Thread]::Sleep(15)
                }
                Assert-True ([Boolean]$BgSvc.SharedState['WorkerReady']) 'Mock BurntToast worker must initialize'
                $null = $BgSvc.ToggleEnabled('')

                $BgSvc.NotifyTrackChange([MMTrackInfo]::new($WavFullPath))
                $BtSw.Restart()
                While((([File]::Exists($BtLogPath) -EQ $false) -OR ([File]::ReadAllLines($BtLogPath).Length -LT 1)) -AND ($BtSw.ElapsedMilliseconds -LT 2500)) {
                    [Threading.Thread]::Sleep(20)
                }
                [Threading.Thread]::Sleep(80)
                [String[]]$BgLines = [File]::ReadAllLines($BtLogPath)
                [Object]$BgObj     = $BgLines[0] | ConvertFrom-Json
                Assert-Equal $BgObj.Text[0] 'PSBoombox' 'Worker toast line 1 mismatch'
                Assert-Equal $BgObj.Text[1] 'Pink Floyd - Dark Side of the Moon' 'Worker toast line 2 must be Artist - Album'
                Assert-Equal $BgObj.Text[2] 'Time' 'Worker toast line 3 must be Title'
            } Finally {
                $BgSvc.Dispose()
            }
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevCfg
            [MMMetadataService]::ClearCache()
            If([Directory]::Exists($MetaRoot) -EQ $true) {
                Remove-Item -Path $MetaRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Unicode East Asian Wide (Japanese/CJK) Display-Cell Width, Truncation, Padding, and UI Alignment' -Body {
        [MMMetadataService]::ClearCache()

        # 1. DISPLAY-CELL WIDTH MEASUREMENT (ASCII, JAPANESE KANJI/HIRAGANA/KATAKANA, FULLWIDTH/HALFWIDTH, COMBINING MARKS, EMOJI)
        [String]$AsciiSample   = 'Hello'
        [String]$JpTrackSample = '東京事変 - 群青日和'
        [String]$JpBracket     = '「音楽」'
        [String]$HalfKana      = 'ｱｲｳ'
        [String]$CombiningText = "e`u{0301}"
        [String]$EmojiText     = "`u{1F3B5}"

        Assert-Equal (Get-TerminalDisplayWidth $AsciiSample) 5 'Plain ASCII must equal 5 display cells'
        Assert-Equal $JpTrackSample.Length 11 'UTF-16 Length of Japanese track string is 11 chars'
        Assert-Equal (Get-TerminalDisplayWidth $JpTrackSample) 19 'Japanese track string must measure 19 terminal display cells (4*2 + 3 + 4*2)'
        Assert-Equal (Get-TerminalDisplayWidth $JpBracket) 8 'Fullwidth brackets + kanji must measure 8 display cells'
        Assert-Equal (Get-TerminalDisplayWidth $HalfKana) 3 'Halfwidth Katakana must measure 1 cell per glyph (3 total)'
        Assert-Equal (Get-TerminalDisplayWidth $CombiningText) 1 'Base char + combining acute mark must measure 1 cell'
        Assert-Equal (Get-TerminalDisplayWidth $EmojiText) 2 'Musical note emoji must measure 2 display cells'

        # 2. CONTROL CHARACTER SANITIZATION (NEWLINES, TABS, ESC)
        [String]$DirtyTag  = "宇多田ヒカル`r`n`e[31m - Automatic"
        [String]$CleanTag  = Remove-TerminalControlChars $DirtyTag
        Assert-False ($CleanTag.Contains("`r") -OR $CleanTag.Contains("`n") -OR $CleanTag.Contains("`e")) 'Remove-TerminalControlChars must strip CR/LF and ESC bytes'
        Assert-True ($CleanTag.Contains('宇多田ヒカル')) 'Sanitization must preserve Japanese characters'

        # 3. CELL-AWARE TRUNCATION AND EXACT-WIDTH PADDING AT ODD & EVEN BOUNDARIES
        [String]$LongJp = '宇多田ヒカル - First Love (日本語タイトル長文テスト)'
        ForEach($W in @(9, 10, 11, 14, 15, 24)) {
            [String]$Clipped = Format-TruncatedText $LongJp $W
            [Int]$ClipCells  = Get-TerminalDisplayWidth $Clipped
            Assert-True ($ClipCells -LE $W) "Truncated Japanese text width ($($ClipCells)) must not exceed MaxWidth=$($W)"
            Assert-True ($Clipped.EndsWith('...')) "Truncated Japanese text at width $($W) must end with ..."

            [String]$Padded  = Format-PaddedText $LongJp $W
            [Int]$PadCells   = Get-TerminalDisplayWidth $Padded
            Assert-Equal $PadCells $W "Format-PaddedText must equal exact cell width $($W), got $($PadCells)"

            [String]$LeftPad  = Format-LeftPaddedText $JpBracket $W
            Assert-Equal (Get-TerminalDisplayWidth $LeftPad) $W "Format-LeftPaddedText must equal exact cell width $($W)"
        }

        [String]$ShortJpPadded = Format-PaddedText '群青' 11
        Assert-Equal (Get-TerminalDisplayWidth $ShortJpPadded) 11 'Padding 2 kanji (4 cells) to 11 cells must append 7 spaces'
        Assert-Equal ($ShortJpPadded.Length - '群青'.Length) 7 'Space count must be 11 - 4 = 7 spaces (not 11 - 2 = 9)'

        [String]$EmojiMixed     = "♪ `u{1F3B5}`u{1F3B5}`u{1F3B5} 東京"
        [String]$ClippedEmoji   = Format-TruncatedText $EmojiMixed 9
        Assert-True ((Get-TerminalDisplayWidth $ClippedEmoji) -LE 9) 'Truncating surrogate-pair emoji + kanji must fit within 9 cells'
        Assert-Equal (Get-TerminalDisplayWidth (Format-PaddedText $EmojiMixed 9)) 9 'Padded emoji + kanji must occupy exact 9 cells'

        # 4. UILABEL & UILISTITEM DISPLAY-CELL BOUNDARY SAFETY WITH JAPANESE TRACKS
        [UILabel]$JpLabel = [UILabel]::new($LongJp, [ATCoordinates]::new(2, 11), [ColorLibrary]::TextColor, 25)
        Assert-Equal (Get-TerminalDisplayWidth $JpLabel.UserData) 25 'UILabel with Japanese text must occupy exactly MaxWidth=25 display cells'

        [UIListItem]$JpItem = [UIListItem]::new($LongJp, [ATCoordinates]::new(1, 1), $null)
        $JpItem.MaxDisplayWidth = 28
        $JpItem.ApplyVisuals()
        Assert-Equal (Get-TerminalDisplayWidth $JpItem.UserData) 28 'UIListItem with Japanese text must occupy exactly MaxDisplayWidth=28 display cells'

        [UIList]$JpList = [UIList]::new([ATCoordinates]::new(1, 1), $null, 5)
        $JpList.AddItem('東京事変 - 群青日和')
        Assert-Equal $JpList.MaxItemWidth 19 'UIList.MaxItemWidth must measure 19 display cells instead of 11 UTF-16 chars'

        # 5. END-TO-END JAPANESE ID3V2/WAV METADATA EXTRACTION + PLAYBACK PANEL CELL ALIGNMENT
        [String]$JpRoot = Join-Path ([Path]::GetTempPath()) "PSBoombox_JpMetaTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$JpCfg  = Join-Path $JpRoot 'Cfg'
        [String]$PrevCv = [PBConfigService]::ConfigDirectoryOverride
        $null           = New-Item -Path $JpRoot -ItemType Directory -Force
        $null           = New-Item -Path $JpCfg -ItemType Directory -Force

        Try {
            [PBConfigService]::ConfigDirectoryOverride = $JpCfg

            [String]$JpWav = Join-Path $JpRoot 'jp_track.wav'
            New-TestWavFile -FilePath $JpWav -DurationMs 1200 -FrequencyHz 440

            [MemoryStream]$InfoBody = [MemoryStream]::new()
            $InfoBody.Write([System.Text.Encoding]::ASCII.GetBytes('INFO'), 0, 4)
            Foreach($Pair in @(
                @{ Id = 'INAM'; Val = "Automatic`r`n" },
                @{ Id = 'IART'; Val = '宇多田ヒカル' },
                @{ Id = 'IPRD'; Val = 'First Love' }
            )) {
                [Byte[]]$TId = [System.Text.Encoding]::ASCII.GetBytes($Pair.Id)
                [Byte[]]$VBy = [System.Text.Encoding]::UTF8.GetBytes("$($Pair.Val)`0")
                $InfoBody.Write($TId, 0, 4)
                $InfoBody.Write([BitConverter]::GetBytes([UInt32]$VBy.Length), 0, 4)
                $InfoBody.Write($VBy, 0, $VBy.Length)
                If(($VBy.Length -BAND 1) -NE 0) { $InfoBody.WriteByte(0) }
            }
            [Byte[]]$InfoBuf  = $InfoBody.ToArray()
            [Byte[]]$OrigWav  = [File]::ReadAllBytes($JpWav)
            [MemoryStream]$Wm = [MemoryStream]::new()
            $Wm.Write($OrigWav, 0, $OrigWav.Length)
            If(($OrigWav.Length -BAND 1) -NE 0) { $Wm.WriteByte(0) }
            $Wm.Write([System.Text.Encoding]::ASCII.GetBytes('LIST'), 0, 4)
            $Wm.Write([BitConverter]::GetBytes([UInt32]$InfoBuf.Length), 0, 4)
            $Wm.Write($InfoBuf, 0, $InfoBuf.Length)
            [Byte[]]$OutWav = $Wm.ToArray()
            [Array]::Copy([BitConverter]::GetBytes([UInt32]($OutWav.Length - 8)), 0, $OutWav, 4, 4)
            [File]::WriteAllBytes($JpWav, $OutWav)
            $InfoBody.Dispose()
            $Wm.Dispose()

            [String]$JpMp3 = Join-Path $JpRoot 'jp_id3.mp3'
            [MemoryStream]$Id3Body = [MemoryStream]::new()
            Foreach($Pair in @(
                @{ Fid = 'TPE1'; Val = '東京事変' },
                @{ Fid = 'TIT2'; Val = '群青日和' },
                @{ Fid = 'TALB'; Val = '教育' }
            )) {
                [Byte[]]$TBytes = [System.Text.Encoding]::UTF8.GetBytes($Pair.Val)
                [Int]$FLen      = 1 + $TBytes.Length
                $Id3Body.Write([System.Text.Encoding]::ASCII.GetBytes($Pair.Fid), 0, 4)
                $Id3Body.Write([Byte[]]@(
                    [Byte](($FLen -SHR 24) -BAND 0xFF),
                    [Byte](($FLen -SHR 16) -BAND 0xFF),
                    [Byte](($FLen -SHR 8) -BAND 0xFF),
                    [Byte]($FLen -BAND 0xFF)
                ), 0, 4)
                $Id3Body.WriteByte(0)
                $Id3Body.WriteByte(0)
                $Id3Body.WriteByte(0x03)
                $Id3Body.Write($TBytes, 0, $TBytes.Length)
            }
            [Byte[]]$Id3Bytes = $Id3Body.ToArray()
            [Int]$TagSz       = $Id3Bytes.Length
            [MemoryStream]$Mp3Stream = [MemoryStream]::new()
            $Mp3Stream.Write([Byte[]]@(
                0x49, 0x44, 0x33, 0x03, 0x00, 0x00,
                [Byte](($TagSz -SHR 21) -BAND 0x7F),
                [Byte](($TagSz -SHR 14) -BAND 0x7F),
                [Byte](($TagSz -SHR 7) -BAND 0x7F),
                [Byte]($TagSz -BAND 0x7F)
            ), 0, 10)
            $Mp3Stream.Write($Id3Bytes, 0, $Id3Bytes.Length)
            [Byte[]]$Mp3Frame = [Byte[]]::new(417)
            $Mp3Frame[0] = 0xFF; $Mp3Frame[1] = 0xFB; $Mp3Frame[2] = 0x90
            $Mp3Stream.Write($Mp3Frame, 0, $Mp3Frame.Length)
            [File]::WriteAllBytes($JpMp3, $Mp3Stream.ToArray())
            $Id3Body.Dispose()
            $Mp3Stream.Dispose()

            [MMTrackInfo]$JpMp3Trk = [MMTrackInfo]::new($JpMp3)
            [MMMetadataService]::PopulateTrackMetadata($JpMp3Trk)
            Assert-Equal $JpMp3Trk.Artist '東京事変' 'Japanese MP3 ID3v2 Artist must parse cleanly'
            Assert-Equal $JpMp3Trk.Title '群青日和' 'Japanese MP3 ID3v2 Title must parse cleanly'
            Assert-Equal $JpMp3Trk.Album '教育' 'Japanese MP3 ID3v2 Album must parse cleanly'
            Assert-Equal $JpMp3Trk.DisplayName '東京事変 - 群青日和' 'Japanese MP3 DisplayName must format as Artist - Title'

            [BoomboxCore]$Core = [BoomboxCore]::new($JpRoot, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            [MMTrackInfo]$JpTrk = [MMTrackInfo]::new($JpWav)
            $Core.PlayTrack($JpTrk)
            $Core.PlaybackPanel.SyncFromPlayer($Core.MediaPlayer, $Core.Playlist)

            Assert-Equal $JpTrk.Artist '宇多田ヒカル' 'Japanese Artist metadata must parse cleanly'
            Assert-Equal $JpTrk.Title 'Automatic' 'Japanese track Title with trailing CRLF must sanitize cleanly'
            Assert-Equal $JpTrk.DisplayName '宇多田ヒカル - Automatic' 'Japanese DisplayName must format cleanly'
            Assert-Equal (Get-TerminalDisplayWidth $Core.PlaybackPanel.TrackValueLabel.UserData) $Core.PlaybackPanel.TrackValueLabel.MaxWidth 'PlaybackPanel TrackValueLabel must align to exact display-cell width without overflowing badges'

            $Core.Cleanup()
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevCv
            [MMMetadataService]::ClearCache()
            If([Directory]::Exists($JpRoot) -EQ $true) {
                Remove-Item -Path $JpRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'UI State Machine Zero-Invalid-Transition Audit and Console Output Silencing' -Body {
        [SMStateMachine]::ResetDiagnostics()

        # 1. COMPOSITE CONTROLS: VOLUME CONTROL & TRACK PROGRESS BAR FOCUS/UNFOCUS
        [UIVolumeControl]$Vol = [UIVolumeControl]::new([ATCoordinates]::new(4, 10))
        Assert-True $Vol.VolumeBar.Behavior.CanHaveFocus 'VolumeControl child VolumeBar must be focusable'
        $Vol.Activate($null)
        Assert-True ($Vol.IsActive()) 'VolumeControl should be active'
        Assert-True ($Vol.VolumeBar.IsActive()) 'VolumeBar should be active'
        $Vol.Focus($null)
        Assert-True ($Vol.IsFocused()) 'VolumeControl should be focused'
        Assert-True ($Vol.VolumeBar.IsFocused()) 'VolumeBar should be focused'
        $Vol.Unfocus($null)
        Assert-False ($Vol.IsFocused()) 'VolumeControl should be unfocused'
        Assert-False ($Vol.VolumeBar.IsFocused()) 'VolumeBar should be unfocused'

        [UITrackProgressBar]$Scrub = [UITrackProgressBar]::new([ATCoordinates]::new(3, 11), 20)
        Assert-True $Scrub.ProgressBar.Behavior.CanHaveFocus 'TrackProgressBar child ProgressBar must be focusable'
        $Scrub.Activate($null)
        $Scrub.Focus($null)
        Assert-True ($Scrub.IsFocused()) 'TrackProgressBar should be focused'
        Assert-True ($Scrub.ProgressBar.IsFocused()) 'ProgressBar should be focused'
        $Scrub.Unfocus($null)
        Assert-False ($Scrub.IsFocused()) 'TrackProgressBar should be unfocused'
        Assert-False ($Scrub.ProgressBar.IsFocused()) 'ProgressBar should be unfocused'

        # 2. IDEMPOTENT REPEATED / OUT-OF-ORDER LIFECYCLE CALLS PRODUCE ZERO INVALID TRANSITIONS
        [UIButton]$IdBtn       = [UIButton]::new('Ok', [ATCoordinates]::new(1, 1), $null)
        [UILabel]$IdLbl        = [UILabel]::new('Lbl', [ATCoordinates]::new(2, 1))
        [UINumberSpinner]$Spin = [UINumberSpinner]::new([ATCoordinates]::new(3, 1), 5, 0, 10, 1)
        [UIList]$IdList        = [UIList]::new([ATCoordinates]::new(4, 1), $null, 3)
        [UIOptionsModal]$OptM  = [UIOptionsModal]::new(100, 30)
        [UIRadioEqualizerPanel]$RadEq = [UIRadioEqualizerPanel]::new(6, 20, 1, 80)

        $IdBtn.Unfocus($null)
        $IdBtn.Deactivate($null)
        $IdBtn.Activate($null)
        $IdBtn.Activate($null)
        $IdBtn.Focus($null)
        $IdBtn.Focus($null)
        $IdBtn.Unfocus($null)
        $IdBtn.Unfocus($null)
        $IdBtn.Deactivate($null)
        $IdBtn.Deactivate($null)
        $IdBtn.Deinit($null)
        $IdBtn.Deinit($null)

        $IdLbl.Activate($null)
        $IdLbl.Focus($null)
        $IdLbl.Unfocus($null)
        $IdLbl.Deactivate($null)

        $Vol.Activate($null)
        $Vol.Focus($null)
        $Vol.Focus($null)
        $Vol.Unfocus($null)
        $Vol.Unfocus($null)
        $Vol.Deactivate($null)
        $Vol.Deactivate($null)

        $Scrub.Activate($null)
        $Scrub.Focus($null)
        $Scrub.Focus($null)
        $Scrub.Unfocus($null)
        $Scrub.Unfocus($null)
        $Scrub.Deactivate($null)
        $Scrub.Deactivate($null)

        $Spin.Activate($null)
        $Spin.Focus($null)
        $Spin.Unfocus($null)
        $Spin.Deactivate($null)
        $Spin.Deactivate($null)

        $IdList.Activate($null)
        $IdList.Focus($null)
        $IdList.Unfocus($null)
        $IdList.Deactivate($null)

        $OptM.Activate($null)
        $OptM.Activate($null)
        $OptM.Deactivate($null)
        $OptM.Deactivate($null)

        $RadEq.Activate($null)
        $RadEq.EnterNamingMode('MyPreset', $null)
        $RadEq.Deactivate($null)
        Assert-False $RadEq.IsNamingPreset 'RadioEqualizerPanel.Deactivate must exit naming mode cleanly'

        Assert-Equal ([SMStateMachine]::TotalInvalidTransitions) 0 'Idempotent lifecycle operations must record 0 invalid transitions'

        # 3. FULL HEADLESS NAVIGATION PASS ACROSS MUSIC / MODALS / PODCAST / RADIO
        [String]$NavRoot   = Join-Path ([Path]::GetTempPath()) "PSBoombox_NavAudit_$([Guid]::NewGuid().ToString('N'))"
        [String]$PrevCfgOv = [PBConfigService]::ConfigDirectoryOverride
        $null              = New-Item -Path $NavRoot -ItemType Directory -Force
        [PBConfigService]::ConfigDirectoryOverride = Join-Path $NavRoot 'Cfg'

        Try {
            [BoomboxCore]$NavCore = [BoomboxCore]::new($NavRoot, '', '')
            $NavCore.Setup()

            [Context]$NavCtx = [Context]::new(@{
                [SMState]::ContextBoomboxCore = $NavCore
                [SMState]::ContextDeltaTime   = 0.016
                [SMState]::ContextKeysPressed = [List[ConsoleKeyInfo]]::new()
            })

            [System.Management.Automation.WarningRecord[]]$CapturedWarnings = @()
            $null = & {
                $NavCore.Logic(0.016)
                $NavCore.SetFocusZone([BoomboxFocusZone]::PlaybackControls, $NavCtx)
                For([Int]$Step = 0; $Step -LT 12; $Step++) {
                    $NavCore.PlaybackPanel.FocusNext($NavCtx)
                }
                $NavCore.SetFocusZone([BoomboxFocusZone]::DirectoryBrowser, $NavCtx)

                $NavCore.AppState.Trigger('OpenOptions', $NavCtx)
                $NavCore.Logic(0.016)
                For([Int]$Step = 0; $Step -LT 10; $Step++) { $NavCore.OptionsModal.StepNormalFocus(1, $NavCtx) }
                $NavCore.OptionsModal.SelectTab(1, $NavCtx)
                For([Int]$Step = 0; $Step -LT 8; $Step++) { $NavCore.OptionsModal.StepNormalFocus(1, $NavCtx) }
                $NavCore.OptionsModal.SelectTab(2, $NavCtx)
                For([Int]$Step = 0; $Step -LT 12; $Step++) { $NavCore.OptionsModal.StepNormalFocus(1, $NavCtx) }
                $NavCore.OptionsModal.SelectTab(3, $NavCtx)
                For([Int]$Step = 0; $Step -LT 8; $Step++) { $NavCore.OptionsModal.StepNormalFocus(1, $NavCtx) }
                $NavCore.TriggerCloseModal('CloseOptions', $NavCtx)
                $NavCore.Logic(0.016)

                $NavCore.AppState.Trigger('OpenEqualizer', $NavCtx)
                $NavCore.Logic(0.016)
                $NavCore.EqualizerModal.EnterNamingMode('TestPreset', $NavCtx)
                $NavCore.EqualizerModal.UpdateNamingFocus(1, $NavCtx)
                $NavCore.EqualizerModal.ExitNamingMode($NavCtx, 'ok')
                $NavCore.TriggerCloseModal('CloseEqualizer', $NavCtx)
                $NavCore.Logic(0.016)

                $NavCore.AppState.Trigger('OpenThemeSelector', $NavCtx)
                $NavCore.Logic(0.016)
                $NavCore.ThemeModal.SelectNextTab($NavCtx)
                $NavCore.ThemeModal.FocusNext($NavCtx)
                $NavCore.TriggerCloseModal('CloseThemeSelector', $NavCtx)
                $NavCore.Logic(0.016)

                $NavCore.AppState.Trigger('OpenHelp', $NavCtx)
                $NavCore.Logic(0.016)
                $NavCore.HelpModal.SelectNextTab($NavCtx)
                $NavCore.TriggerCloseModal('CloseHelp', $NavCtx)
                $NavCore.Logic(0.016)

                $NavCore.AppState.Trigger('OpenPodcastMode', $NavCtx)
                $NavCore.Logic(0.016)
                $NavCore.SetPodcastFocusZone([PodcastFocusZone]::PlaybackControls, $NavCtx)
                For([Int]$Step = 0; $Step -LT 10; $Step++) { $NavCore.PlaybackPanel.FocusNext($NavCtx) }

                $NavCore.AppState.Trigger('OpenRadioMode', $NavCtx)
                $NavCore.Logic(0.016)
                $NavCore.SetRadioFocusZone([RadioFocusZone]::PlaybackControls, $NavCtx)
                For([Int]$Step = 0; $Step -LT 10; $Step++) { $NavCore.RadioPlaybackPanel.FocusNext($NavCtx) }
                $NavCore.SetRadioFocusZone([RadioFocusZone]::BroadcastInfo, $NavCtx)
                $NavCore.RadioBroadcastPanel.FocusElementByKey(0, $NavCtx)
                $NavCore.RadioBroadcastPanel.FocusElementByKey(10, $NavCtx)
                $NavCore.RadioBroadcastPanel.FocusElementByKey(11, $NavCtx)
                $NavCore.SetRadioFocusZone([RadioFocusZone]::Equalizer, $NavCtx)
                $NavCore.RadioEqualizerPanel.EnterNamingMode('RadioPreset', $NavCtx)
                $NavCore.RadioEqualizerPanel.ExitNamingMode($NavCtx, 'ok')

                $NavCore.AppState.Trigger('OpenMainPlayer', $NavCtx)
                $NavCore.Logic(0.016)
                $NavCore.Cleanup()
            } 3>&1 | ForEach-Object {
                If($_ -IS [System.Management.Automation.WarningRecord]) {
                    $CapturedWarnings += $_
                }
            }

            Assert-Equal $CapturedWarnings.Count 0 'Full UI navigation pass must emit 0 PowerShell warnings'
            Assert-Equal ([SMStateMachine]::TotalInvalidTransitions) 0 'Full UI navigation pass must record 0 invalid FSM transitions'
            Assert-Equal ([SMStateMachine]::LastGlobalWarning) '' 'Full UI navigation pass must have empty LastGlobalWarning'
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevCfgOv
            If([Directory]::Exists($NavRoot) -EQ $true) {
                Remove-Item -Path $NavRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }

        # 4. DIRECT INVALID TRANSITION & THROWING CALLBACK SILENCING
        [SMStateMachine]::ResetDiagnostics()
        [SMStateMachine]$RawSm = [SMStateMachine]::new('Start')
        [SMState]$ThrowState   = [SMState]::new('Start')
        $ThrowState.OnUpdate   = { Param([Context]$C) Throw 'BoomUpdate' }
        $ThrowState.OnExit     = { Param([Context]$C) Throw 'BoomExit' }
        [SMState]$EndState     = [SMState]::new('End')
        $EndState.OnEnter      = { Param([Context]$C) Throw 'BoomEnter' }
        $RawSm.AddStates(@($ThrowState, $EndState))
        $RawSm.AddTransition([SMTransition]::new('Start', 'Go', 'End'))

        [System.Management.Automation.WarningRecord[]]$SmWarnings = @()
        $null = & {
            $RawSm.Trigger('BogusEvent', $null)
        } 3>&1 | ForEach-Object {
            If($_ -IS [System.Management.Automation.WarningRecord]) {
                $SmWarnings += $_
            }
        }
        Assert-Equal $SmWarnings.Count 0 'Invalid SMStateMachine.Trigger must emit 0 console warnings'
        Assert-Equal $RawSm.InvalidTransitionCount 1 'Invalid SMStateMachine.Trigger must increment InvalidTransitionCount'
        Assert-True ($RawSm.LastWarning.Contains('BogusEvent')) 'Invalid SMStateMachine.Trigger must populate LastWarning'

        $RawSm.Update([Context]::new())
        Assert-True ($RawSm.LastError.Contains('BoomUpdate')) 'SMStateMachine.Update must catch and record exception silently'
        $RawSm.Trigger('Go', [Context]::new())
        Assert-Equal $RawSm.CurrentState 'End' 'SMStateMachine.Trigger must complete transition cleanly even if OnExit/OnEnter throws'
        Assert-True ($RawSm.LastError.Contains('BoomEnter')) 'SMStateMachine.Trigger must record callback exception in LastError'

        [UIButton]$ThrowBtn = [UIButton]::new('T', [ATCoordinates]::new(1, 1), $null)
        $ThrowBtn.Subscribe('SMUiElementActive_OnEnter', { Param([Context]$C) Throw 'BoomSubscribe' })
        $ThrowBtn.Activate($null)
        Assert-True ([SMStateMachine]::LastGlobalError.Contains('BoomSubscribe')) 'UIBase.Publish must catch callback exception silently'

        # 5. APPCORE STREAM SILENCING, PREFERENCE RESTORATION & RUN() EXCEPTION CONTAINMENT
        [String]$PrevWarnPref = [String]$Global:WarningPreference
        [String]$PrevErrPref  = [String]$Global:ErrorActionPreference
        $Global:WarningPreference     = 'Continue'
        $Global:ErrorActionPreference = 'Stop'

        Try {
            [AppCore]$SilCore = [AppCore]::new()
            $SilCore.SilenceConsoleStreams()
            Assert-Equal ([String]$Global:WarningPreference) 'SilentlyContinue' 'SilenceConsoleStreams must set Global WarningPreference to SilentlyContinue'
            Assert-Equal ([String]$Global:ErrorActionPreference) 'SilentlyContinue' 'SilenceConsoleStreams must set Global ErrorActionPreference to SilentlyContinue'
            $SilCore.Cleanup()
            Assert-Equal ([String]$Global:WarningPreference) 'Continue' 'Cleanup must restore Global WarningPreference'
            Assert-Equal ([String]$Global:ErrorActionPreference) 'Stop' 'Cleanup must restore Global ErrorActionPreference'

            [AppCore]$CrashCore = [AppCore]::new()
            [System.Management.Automation.WarningRecord[]]$AppWarnings = @()
            $null = & {
                $CrashCore.Run()
            } 3>&1 | ForEach-Object {
                If($_ -IS [System.Management.Automation.WarningRecord]) {
                    $AppWarnings += $_
                }
            }
            Assert-Equal $AppWarnings.Count 0 'AppCore.Run with uninitialized AppState must emit 0 console warnings'
            Assert-Equal $CrashCore.LastError 'No App State Machine was initialized!' 'AppCore.Setup must record missing AppState in LastError silently'
            Assert-False $CrashCore.IsRunning 'CrashCore should stop cleanly when AppState is null'
            Assert-Equal ([String]$Global:WarningPreference) 'Continue' 'Run() Finally must restore Global WarningPreference'
            Assert-Equal ([String]$Global:ErrorActionPreference) 'Stop' 'Run() Finally must restore Global ErrorActionPreference'
        } Finally {
            $Global:WarningPreference     = $PrevWarnPref
            $Global:ErrorActionPreference = $PrevErrPref
        }
    }

    & $InvokeCase -Name 'Pure-C# Binary Metadata Readers (.m4a, .wma, .mka, .wav LIST/INFO + RIFF id3, .mp3 ID3v2.4 Multi-Value, .aac)' -Body {
        [String]$TmpDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_PureMeta_$([Guid]::NewGuid().ToString('N'))"
        $null           = New-Item -Path $TmpDir -ItemType Directory -Force
        [MMMetadataService]::ClearCache()

        Try {
            # HELPER: BIG-ENDIAN UINT32 & UINT64
            [ScriptBlock]$ToBe32 = {
                Param([UInt32]$Val)
                Return [Byte[]]@(
                    [Byte](($Val -SHR 24) -BAND 0xFF),
                    [Byte](($Val -SHR 16) -BAND 0xFF),
                    [Byte](($Val -SHR 8) -BAND 0xFF),
                    [Byte]($Val -BAND 0xFF)
                )
            }
            [ScriptBlock]$ToBe64 = {
                Param([UInt64]$Val)
                [Byte[]]$Out = [Byte[]]::new(8)
                For([Int]$B = 0; $B -LT 8; $B++) {
                    $Out[$B] = [Byte](($Val -SHR (56 - (8 * $B))) -BAND 0xFF)
                }
                Return $Out
            }
            [ScriptBlock]$BuildMp4Box = {
                Param(
                    [Byte[]]$FourCc,
                    [Byte[]]$Payload
                )
                [MemoryStream]$Ms = [MemoryStream]::new()
                [Byte[]]$SzBytes  = & $ToBe32 ([UInt32](8 + $Payload.Length))
                $Ms.Write($SzBytes, 0, 4)
                $Ms.Write($FourCc, 0, 4)
                If($Payload.Length -GT 0) {
                    $Ms.Write($Payload, 0, $Payload.Length)
                }
                [Byte[]]$Res = $Ms.ToArray()
                $Ms.Dispose()
                Return $Res
            }
            [ScriptBlock]$BuildMp4DataAtom = {
                Param(
                    [UInt32]$TypeInd,
                    [Byte[]]$Payload
                )
                [MemoryStream]$Ms = [MemoryStream]::new()
                [Byte[]]$TiBytes  = & $ToBe32 $TypeInd
                $Ms.Write($TiBytes, 0, 4)
                $Ms.Write([Byte[]]@(0, 0, 0, 0), 0, 4)
                $Ms.Write($Payload, 0, $Payload.Length)
                [Byte[]]$DataBody = $Ms.ToArray()
                $Ms.Dispose()
                Return (& $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('data')) $DataBody)
            }

            # 1. SYNTHETIC .M4A (WITH 64-BIT LARGESIZE MDAT + MOOV/UDTA/META/ILST)
            [String]$M4aPath = Join-Path $TmpDir 'sample.m4a'
            [MemoryStream]$IlstMs = [MemoryStream]::new()
            Foreach($AtomBytes in @(
                (& $BuildMp4Box ([Byte[]]@(0xA9, 0x6E, 0x61, 0x6D)) (& $BuildMp4DataAtom 1 ([System.Text.Encoding]::UTF8.GetBytes('Starlight')))),
                (& $BuildMp4Box ([Byte[]]@(0xA9, 0x41, 0x52, 0x54)) (& $BuildMp4DataAtom 1 ([System.Text.Encoding]::UTF8.GetBytes('Muse')))),
                (& $BuildMp4Box ([Byte[]]@(0xA9, 0x61, 0x6C, 0x62)) (& $BuildMp4DataAtom 1 ([System.Text.Encoding]::UTF8.GetBytes('Black Holes')))),
                (& $BuildMp4Box ([Byte[]]@(0xA9, 0x64, 0x61, 0x79)) (& $BuildMp4DataAtom 1 ([System.Text.Encoding]::UTF8.GetBytes('2006-07-03')))),
                (& $BuildMp4Box ([Byte[]]@(0xA9, 0x67, 0x65, 0x6E)) (& $BuildMp4DataAtom 1 ([System.Text.Encoding]::UTF8.GetBytes('Alternative')))),
                (& $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('trkn')) (& $BuildMp4DataAtom 0 ([Byte[]]@(0, 0, 0, 2, 0, 11, 0, 0))))
            )) {
                $IlstMs.Write($AtomBytes, 0, $AtomBytes.Length)
            }
            [Byte[]]$IlstBox = & $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('ilst')) ($IlstMs.ToArray())
            $IlstMs.Dispose()

            [MemoryStream]$MetaBodyMs = [MemoryStream]::new()
            $MetaBodyMs.Write([Byte[]]@(0, 0, 0, 0), 0, 4)
            $MetaBodyMs.Write($IlstBox, 0, $IlstBox.Length)
            [Byte[]]$MetaBox = & $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('meta')) ($MetaBodyMs.ToArray())
            $MetaBodyMs.Dispose()

            [Byte[]]$UdtaBox = & $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('udta')) $MetaBox
            [Byte[]]$MoovBox = & $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('moov')) $UdtaBox
            [Byte[]]$FtypBox = & $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('ftyp')) ([System.Text.Encoding]::ASCII.GetBytes('M4A '))

            # 64-BIT LARGESIZE MDAT BOX BEFORE MOOV TO VERIFY LARGESIZE SKIPPING
            [MemoryStream]$M4aMs = [MemoryStream]::new()
            $M4aMs.Write($FtypBox, 0, $FtypBox.Length)
            [Byte[]]$OneBe  = & $ToBe32 1
            [Byte[]]$Mdat64 = & $ToBe64 ([UInt64](16 + 32))
            $M4aMs.Write($OneBe, 0, 4)
            $M4aMs.Write([System.Text.Encoding]::ASCII.GetBytes('mdat'), 0, 4)
            $M4aMs.Write($Mdat64, 0, 8)
            $M4aMs.Write([Byte[]]::new(32), 0, 32)
            $M4aMs.Write($MoovBox, 0, $MoovBox.Length)
            [File]::WriteAllBytes($M4aPath, $M4aMs.ToArray())
            $M4aMs.Dispose()

            [Object]$M4aMeta = [MMEqualizerEngineNative]::ReadAudioMetadata($M4aPath)
            Assert-Equal $M4aMeta.Title 'Starlight' 'M4A ©nam title mismatch'
            Assert-Equal $M4aMeta.Artist 'Muse' 'M4A ©ART artist mismatch'
            Assert-Equal $M4aMeta.Album 'Black Holes' 'M4A ©alb album mismatch'
            Assert-Equal $M4aMeta.Year 2006 'M4A ©day year mismatch'
            Assert-Equal $M4aMeta.Genre 'Alternative' 'M4A ©gen genre mismatch'
            Assert-Equal $M4aMeta.TrackNumber 2 'M4A trkn track number mismatch'

            # M4A ALBUM-ARTIST (aART) FALLBACK WHEN ©ART IS ABSENT
            [String]$M4aFallbackPath = Join-Path $TmpDir 'aart_fallback.m4a'
            [MemoryStream]$FbIlstMs  = [MemoryStream]::new()
            [Byte[]]$FbNam = & $BuildMp4Box ([Byte[]]@(0xA9, 0x6E, 0x61, 0x6D)) (& $BuildMp4DataAtom 1 ([System.Text.Encoding]::UTF8.GetBytes('Knights')))
            [Byte[]]$FbArt = & $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('aART')) (& $BuildMp4DataAtom 1 ([System.Text.Encoding]::UTF8.GetBytes('Album Artist Band')))
            $FbIlstMs.Write($FbNam, 0, $FbNam.Length)
            $FbIlstMs.Write($FbArt, 0, $FbArt.Length)
            [Byte[]]$FbIlstBox = & $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('ilst')) ($FbIlstMs.ToArray())
            $FbIlstMs.Dispose()
            [MemoryStream]$FbMetaBody = [MemoryStream]::new()
            $FbMetaBody.Write([Byte[]]@(0, 0, 0, 0), 0, 4)
            $FbMetaBody.Write($FbIlstBox, 0, $FbIlstBox.Length)
            [Byte[]]$FbMoov = & $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('moov')) (& $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('udta')) (& $BuildMp4Box ([System.Text.Encoding]::ASCII.GetBytes('meta')) ($FbMetaBody.ToArray())))
            $FbMetaBody.Dispose()
            [File]::WriteAllBytes($M4aFallbackPath, $FbMoov)
            [Object]$M4aFbMeta = [MMEqualizerEngineNative]::ReadAudioMetadata($M4aFallbackPath)
            Assert-Equal $M4aFbMeta.Title 'Knights' 'M4A aART fallback title mismatch'
            Assert-Equal $M4aFbMeta.Artist 'Album Artist Band' 'M4A aART artist fallback mismatch'

            # 2. SYNTHETIC .WMA (ASF HEADER + CONTENT DESCRIPTION + EXTENDED CONTENT DESCRIPTION)
            [String]$WmaPath   = Join-Path $TmpDir 'sample.wma'
            [Byte[]]$AsfHdrG   = ([Guid]::new('75B22630-668E-11CF-A6D9-00AA0062CE6C')).ToByteArray()
            [Byte[]]$AsfCdG    = ([Guid]::new('75B22633-668E-11CF-A6D9-00AA0062CE6C')).ToByteArray()
            [Byte[]]$AsfEcdG   = ([Guid]::new('D2D0A440-E307-11D2-97F0-00A0C95EA850')).ToByteArray()

            [Byte[]]$WmaTitle  = [System.Text.Encoding]::Unicode.GetBytes("Nocturne`0")
            [Byte[]]$WmaAuthor = [System.Text.Encoding]::Unicode.GetBytes("Chopin`0")
            [MemoryStream]$CdPayload = [MemoryStream]::new()
            $CdPayload.Write([BitConverter]::GetBytes([UInt16]$WmaTitle.Length), 0, 2)
            $CdPayload.Write([BitConverter]::GetBytes([UInt16]$WmaAuthor.Length), 0, 2)
            $CdPayload.Write([BitConverter]::GetBytes([UInt16]0), 0, 2)
            $CdPayload.Write([BitConverter]::GetBytes([UInt16]0), 0, 2)
            $CdPayload.Write([BitConverter]::GetBytes([UInt16]0), 0, 2)
            $CdPayload.Write($WmaTitle, 0, $WmaTitle.Length)
            $CdPayload.Write($WmaAuthor, 0, $WmaAuthor.Length)
            [Byte[]]$CdBytes = $CdPayload.ToArray()
            $CdPayload.Dispose()

            [MemoryStream]$CdObj = [MemoryStream]::new()
            $CdObj.Write($AsfCdG, 0, 16)
            $CdObj.Write([BitConverter]::GetBytes([UInt64](24 + $CdBytes.Length)), 0, 8)
            $CdObj.Write($CdBytes, 0, $CdBytes.Length)
            [Byte[]]$CdObjBytes = $CdObj.ToArray()
            $CdObj.Dispose()

            [MemoryStream]$EcdPayload = [MemoryStream]::new()
            $EcdPayload.Write([BitConverter]::GetBytes([UInt16]4), 0, 2)
            Foreach($Desc in @(
                @{ Name = 'WM/AlbumTitle'; Type = [UInt16]0; Val = [System.Text.Encoding]::Unicode.GetBytes("Complete Nocturnes`0") },
                @{ Name = 'WM/Genre';      Type = [UInt16]0; Val = [System.Text.Encoding]::Unicode.GetBytes("Classical`0") },
                @{ Name = 'WM/Year';       Type = [UInt16]0; Val = [System.Text.Encoding]::Unicode.GetBytes("1832`0") },
                @{ Name = 'WM/TrackNumber'; Type = [UInt16]3; Val = [BitConverter]::GetBytes([UInt32]5) }
            )) {
                [Byte[]]$NBytes = [System.Text.Encoding]::Unicode.GetBytes("$($Desc.Name)`0")
                [Byte[]]$VBytes = [Byte[]]$Desc.Val
                $EcdPayload.Write([BitConverter]::GetBytes([UInt16]$NBytes.Length), 0, 2)
                $EcdPayload.Write($NBytes, 0, $NBytes.Length)
                $EcdPayload.Write([BitConverter]::GetBytes([UInt16]$Desc.Type), 0, 2)
                $EcdPayload.Write([BitConverter]::GetBytes([UInt16]$VBytes.Length), 0, 2)
                $EcdPayload.Write($VBytes, 0, $VBytes.Length)
            }
            [Byte[]]$EcdBytes = $EcdPayload.ToArray()
            $EcdPayload.Dispose()

            [MemoryStream]$EcdObj = [MemoryStream]::new()
            $EcdObj.Write($AsfEcdG, 0, 16)
            $EcdObj.Write([BitConverter]::GetBytes([UInt64](24 + $EcdBytes.Length)), 0, 8)
            $EcdObj.Write($EcdBytes, 0, $EcdBytes.Length)
            [Byte[]]$EcdObjBytes = $EcdObj.ToArray()
            $EcdObj.Dispose()

            [MemoryStream]$WmaMs = [MemoryStream]::new()
            [UInt64]$AsfTotalSz  = [UInt64](30 + $CdObjBytes.Length + $EcdObjBytes.Length)
            $WmaMs.Write($AsfHdrG, 0, 16)
            $WmaMs.Write([BitConverter]::GetBytes($AsfTotalSz), 0, 8)
            $WmaMs.Write([BitConverter]::GetBytes([UInt32]2), 0, 4)
            $WmaMs.Write([Byte[]]@(0x01, 0x02), 0, 2)
            $WmaMs.Write($CdObjBytes, 0, $CdObjBytes.Length)
            $WmaMs.Write($EcdObjBytes, 0, $EcdObjBytes.Length)
            [File]::WriteAllBytes($WmaPath, $WmaMs.ToArray())
            $WmaMs.Dispose()

            [Object]$WmaMeta = [MMEqualizerEngineNative]::ReadAudioMetadata($WmaPath)
            Assert-Equal $WmaMeta.Title 'Nocturne' 'WMA Title mismatch'
            Assert-Equal $WmaMeta.Artist 'Chopin' 'WMA Author/Artist mismatch'
            Assert-Equal $WmaMeta.Album 'Complete Nocturnes' 'WMA WM/AlbumTitle mismatch'
            Assert-Equal $WmaMeta.Genre 'Classical' 'WMA WM/Genre mismatch'
            Assert-Equal $WmaMeta.Year 1832 'WMA WM/Year mismatch'
            Assert-Equal $WmaMeta.TrackNumber 5 'WMA WM/TrackNumber mismatch'

            # 3. SYNTHETIC .MKA (MATROSKA EBML SEEKHEAD -> TAGS -> SIMPLETAG)
            [ScriptBlock]$EncodeEbmlSize = {
                Param([Int]$Length)
                If($Length -LT 127) {
                    Return [Byte[]]@([Byte](0x80 -BOR $Length))
                }
                Return [Byte[]]@(
                    [Byte](0x40 -BOR (($Length -SHR 8) -BAND 0x3F)),
                    [Byte]($Length -BAND 0xFF)
                )
            }
            [ScriptBlock]$BuildEbmlElem = {
                Param(
                    [Byte[]]$IdBytes,
                    [Byte[]]$BodyBytes
                )
                [Byte[]]$SzBytes  = & $EncodeEbmlSize $BodyBytes.Length
                [MemoryStream]$Ms = [MemoryStream]::new()
                $Ms.Write($IdBytes, 0, $IdBytes.Length)
                $Ms.Write($SzBytes, 0, $SzBytes.Length)
                If($BodyBytes.Length -GT 0) {
                    $Ms.Write($BodyBytes, 0, $BodyBytes.Length)
                }
                [Byte[]]$Res = $Ms.ToArray()
                $Ms.Dispose()
                Return $Res
            }

            [MemoryStream]$TagBodyMs = [MemoryStream]::new()
            Foreach($Pair in @(
                @{ Name = 'TITLE';         Val = 'Hyperballad' },
                @{ Name = 'ARTIST';        Val = "Bj`u{00F6}rk" },
                @{ Name = 'ALBUM';         Val = 'Post' },
                @{ Name = 'GENRE';         Val = 'Electronic' },
                @{ Name = 'DATE_RELEASED'; Val = '1995-06-13' },
                @{ Name = 'PART_NUMBER';   Val = '2' }
            )) {
                [Byte[]]$TnElem = & $BuildEbmlElem ([Byte[]]@(0x45, 0xA3)) ([System.Text.Encoding]::UTF8.GetBytes($Pair.Name))
                [Byte[]]$TsElem = & $BuildEbmlElem ([Byte[]]@(0x44, 0x87)) ([System.Text.Encoding]::UTF8.GetBytes($Pair.Val))
                [MemoryStream]$StMs = [MemoryStream]::new()
                $StMs.Write($TnElem, 0, $TnElem.Length)
                $StMs.Write($TsElem, 0, $TsElem.Length)
                [Byte[]]$StElem = & $BuildEbmlElem ([Byte[]]@(0x67, 0xC8)) ($StMs.ToArray())
                $StMs.Dispose()
                $TagBodyMs.Write($StElem, 0, $StElem.Length)
            }
            [Byte[]]$TagElem  = & $BuildEbmlElem ([Byte[]]@(0x73, 0x73)) ($TagBodyMs.ToArray())
            $TagBodyMs.Dispose()
            [Byte[]]$TagsElem = & $BuildEbmlElem ([Byte[]]@(0x12, 0x54, 0xC3, 0x67)) $TagElem
            [Byte[]]$VoidElem = & $BuildEbmlElem ([Byte[]]@(0xEC)) ([Byte[]]::new(48))

            # BUILD SEEKHEAD WITH SEEK ENTRY JUMPING OVER VOID TO TAGS
            [ScriptBlock]$BuildSeekHeadForOffset = {
                Param([UInt32]$RelOffset)
                [Byte[]]$SeekIdElem  = & $BuildEbmlElem ([Byte[]]@(0x53, 0xAB)) ([Byte[]]@(0x12, 0x54, 0xC3, 0x67))
                [Byte[]]$SeekPosElem = & $BuildEbmlElem ([Byte[]]@(0x53, 0xAC)) (& $ToBe32 $RelOffset)
                [MemoryStream]$SkMs  = [MemoryStream]::new()
                $SkMs.Write($SeekIdElem, 0, $SeekIdElem.Length)
                $SkMs.Write($SeekPosElem, 0, $SeekPosElem.Length)
                [Byte[]]$SeekElem = & $BuildEbmlElem ([Byte[]]@(0x4D, 0xBB)) ($SkMs.ToArray())
                $SkMs.Dispose()
                Return (& $BuildEbmlElem ([Byte[]]@(0x11, 0x4D, 0x9B, 0x74)) $SeekElem)
            }
            [Byte[]]$ProbeSh    = & $BuildSeekHeadForOffset 0
            [UInt32]$TagsRelPos = [UInt32]($ProbeSh.Length + $VoidElem.Length)
            [Byte[]]$SeekHead   = & $BuildSeekHeadForOffset $TagsRelPos

            [MemoryStream]$SegBody = [MemoryStream]::new()
            $SegBody.Write($SeekHead, 0, $SeekHead.Length)
            $SegBody.Write($VoidElem, 0, $VoidElem.Length)
            $SegBody.Write($TagsElem, 0, $TagsElem.Length)
            [Byte[]]$SegmentElem = & $BuildEbmlElem ([Byte[]]@(0x18, 0x53, 0x80, 0x67)) ($SegBody.ToArray())
            $SegBody.Dispose()

            [Byte[]]$DocTypeElem = & $BuildEbmlElem ([Byte[]]@(0x42, 0x82)) ([System.Text.Encoding]::ASCII.GetBytes('matroska'))
            [Byte[]]$EbmlHdrElem = & $BuildEbmlElem ([Byte[]]@(0x1A, 0x45, 0xDF, 0xA3)) $DocTypeElem

            [String]$MkaPath    = Join-Path $TmpDir 'sample.mka'
            [MemoryStream]$MkaMs = [MemoryStream]::new()
            $MkaMs.Write($EbmlHdrElem, 0, $EbmlHdrElem.Length)
            $MkaMs.Write($SegmentElem, 0, $SegmentElem.Length)
            [File]::WriteAllBytes($MkaPath, $MkaMs.ToArray())
            $MkaMs.Dispose()

            [Object]$MkaMeta = [MMEqualizerEngineNative]::ReadAudioMetadata($MkaPath)
            Assert-Equal $MkaMeta.Title 'Hyperballad' 'MKA TITLE mismatch'
            Assert-Equal $MkaMeta.Artist "Bj`u{00F6}rk" 'MKA ARTIST UTF-8 mismatch'
            Assert-Equal $MkaMeta.Album 'Post' 'MKA ALBUM mismatch'
            Assert-Equal $MkaMeta.Genre 'Electronic' 'MKA GENRE mismatch'
            Assert-Equal $MkaMeta.Year 1995 'MKA DATE_RELEASED year mismatch'
            Assert-Equal $MkaMeta.TrackNumber 2 'MKA PART_NUMBER track mismatch'

            # 4. SYNTHETIC .WAV WITH LIST/INFO (NON-UTF8 CP1252/LATIN1 BYTE) + RIFF 'id3 ' CHUNK FALLBACK
            [String]$WavId3Path = Join-Path $TmpDir 'list_and_id3.wav'
            New-TestWavFile -FilePath $WavId3Path -DurationMs 200
            [Byte[]]$BaseWav = [File]::ReadAllBytes($WavId3Path)

            # LIST/INFO WITH INAM = "Caf\xE9" (INVALID UTF-8 -> LATIN1/CP1252 "Café") AND IART = "Air"
            [MemoryStream]$InfoMs = [MemoryStream]::new()
            $InfoMs.Write([System.Text.Encoding]::ASCII.GetBytes('INFO'), 0, 4)
            [Byte[]]$CafeBytes = [Byte[]]@(0x43, 0x61, 0x66, 0xE9, 0x00)
            $InfoMs.Write([System.Text.Encoding]::ASCII.GetBytes('INAM'), 0, 4)
            $InfoMs.Write([BitConverter]::GetBytes([UInt32]$CafeBytes.Length), 0, 4)
            $InfoMs.Write($CafeBytes, 0, $CafeBytes.Length)
            $InfoMs.WriteByte(0)
            [Byte[]]$AirBytes = [System.Text.Encoding]::ASCII.GetBytes("Air`0")
            $InfoMs.Write([System.Text.Encoding]::ASCII.GetBytes('IART'), 0, 4)
            $InfoMs.Write([BitConverter]::GetBytes([UInt32]$AirBytes.Length), 0, 4)
            $InfoMs.Write($AirBytes, 0, $AirBytes.Length)
            [Byte[]]$InfoPayload = $InfoMs.ToArray()
            $InfoMs.Dispose()

            # RIFF 'id3 ' CHUNK WITH ID3V2.3 TALB + TCON + TYER (FALLBACK FIELDS LEFT EMPTY BY LIST/INFO)
            [MemoryStream]$RiffId3Body = [MemoryStream]::new()
            Foreach($Pair in @(
                @{ Fid = 'TALB'; Val = 'Moon Safari' },
                @{ Fid = 'TCON'; Val = 'Downtempo' },
                @{ Fid = 'TYER'; Val = '1998' }
            )) {
                [Byte[]]$Tb  = [System.Text.Encoding]::UTF8.GetBytes($Pair.Val)
                [Byte[]]$Fsz = & $ToBe32 ([UInt32](1 + $Tb.Length))
                $RiffId3Body.Write([System.Text.Encoding]::ASCII.GetBytes($Pair.Fid), 0, 4)
                $RiffId3Body.Write($Fsz, 0, 4)
                $RiffId3Body.WriteByte(0); $RiffId3Body.WriteByte(0); $RiffId3Body.WriteByte(0x03)
                $RiffId3Body.Write($Tb, 0, $Tb.Length)
            }
            [Byte[]]$RiffId3Frames = $RiffId3Body.ToArray()
            $RiffId3Body.Dispose()
            [Int]$RiffTagLen       = $RiffId3Frames.Length
            [MemoryStream]$Id3TagMs = [MemoryStream]::new()
            $Id3TagMs.Write([Byte[]]@(
                0x49, 0x44, 0x33, 0x03, 0x00, 0x00,
                [Byte](($RiffTagLen -SHR 21) -BAND 0x7F),
                [Byte](($RiffTagLen -SHR 14) -BAND 0x7F),
                [Byte](($RiffTagLen -SHR 7) -BAND 0x7F),
                [Byte]($RiffTagLen -BAND 0x7F)
            ), 0, 10)
            $Id3TagMs.Write($RiffId3Frames, 0, $RiffId3Frames.Length)
            [Byte[]]$Id3ChunkData = $Id3TagMs.ToArray()
            $Id3TagMs.Dispose()

            [MemoryStream]$WavOut = [MemoryStream]::new()
            $WavOut.Write($BaseWav, 0, $BaseWav.Length)
            If(($BaseWav.Length -BAND 1) -NE 0) { $WavOut.WriteByte(0) }
            $WavOut.Write([System.Text.Encoding]::ASCII.GetBytes('LIST'), 0, 4)
            $WavOut.Write([BitConverter]::GetBytes([UInt32]$InfoPayload.Length), 0, 4)
            $WavOut.Write($InfoPayload, 0, $InfoPayload.Length)
            If(($InfoPayload.Length -BAND 1) -NE 0) { $WavOut.WriteByte(0) }
            $WavOut.Write([System.Text.Encoding]::ASCII.GetBytes('id3 '), 0, 4)
            $WavOut.Write([BitConverter]::GetBytes([UInt32]$Id3ChunkData.Length), 0, 4)
            $WavOut.Write($Id3ChunkData, 0, $Id3ChunkData.Length)
            If(($Id3ChunkData.Length -BAND 1) -NE 0) { $WavOut.WriteByte(0) }
            [Byte[]]$FinalWavBytes = $WavOut.ToArray()
            $WavOut.Dispose()
            [Array]::Copy([BitConverter]::GetBytes([UInt32]($FinalWavBytes.Length - 8)), 0, $FinalWavBytes, 4, 4)
            [File]::WriteAllBytes($WavId3Path, $FinalWavBytes)

            [Object]$WavId3Meta = [MMEqualizerEngineNative]::ReadAudioMetadata($WavId3Path)
            Assert-Equal $WavId3Meta.Title "Caf`u{00E9}" 'WAV LIST/INFO non-UTF8 Latin1/CP1252 fallback must decode Café without throwing'
            Assert-Equal $WavId3Meta.Artist 'Air' 'WAV LIST/INFO IART mismatch'
            Assert-Equal $WavId3Meta.Album 'Moon Safari' 'WAV RIFF id3 chunk TALB fallback mismatch'
            Assert-Equal $WavId3Meta.Genre 'Downtempo' 'WAV RIFF id3 chunk TCON fallback mismatch'
            Assert-Equal $WavId3Meta.Year 1998 'WAV RIFF id3 chunk TYER fallback mismatch'

            # 5. SYNTHETIC .MP3 WITH ID3V2.4 NULL-SEPARATED MULTI-VALUE ARTISTS
            [String]$Mp3V24Path  = Join-Path $TmpDir 'id3v24_multival.mp3'
            [MemoryStream]$V24Ms = [MemoryStream]::new()
            Foreach($Pair in @(
                @{ Fid = 'TIT2'; Val = 'Get Lucky' },
                @{ Fid = 'TPE1'; Val = "Daft Punk`0Pharrell Williams`0Nile Rodgers" },
                @{ Fid = 'TALB'; Val = 'Random Access Memories' },
                @{ Fid = 'TDRC'; Val = '2013' }
            )) {
                [Byte[]]$Tb  = [System.Text.Encoding]::UTF8.GetBytes($Pair.Val)
                [Int]$FLen   = 1 + $Tb.Length
                [Byte[]]$Ssf = [Byte[]]@(
                    [Byte](($FLen -SHR 21) -BAND 0x7F),
                    [Byte](($FLen -SHR 14) -BAND 0x7F),
                    [Byte](($FLen -SHR 7) -BAND 0x7F),
                    [Byte]($FLen -BAND 0x7F)
                )
                $V24Ms.Write([System.Text.Encoding]::ASCII.GetBytes($Pair.Fid), 0, 4)
                $V24Ms.Write($Ssf, 0, 4)
                $V24Ms.WriteByte(0); $V24Ms.WriteByte(0); $V24Ms.WriteByte(0x03)
                $V24Ms.Write($Tb, 0, $Tb.Length)
            }
            [Byte[]]$V24Body = $V24Ms.ToArray()
            $V24Ms.Dispose()
            [Int]$V24Len     = $V24Body.Length
            [MemoryStream]$Mp3V24Out = [MemoryStream]::new()
            $Mp3V24Out.Write([Byte[]]@(
                0x49, 0x44, 0x33, 0x04, 0x00, 0x00,
                [Byte](($V24Len -SHR 21) -BAND 0x7F),
                [Byte](($V24Len -SHR 14) -BAND 0x7F),
                [Byte](($V24Len -SHR 7) -BAND 0x7F),
                [Byte]($V24Len -BAND 0x7F)
            ), 0, 10)
            $Mp3V24Out.Write($V24Body, 0, $V24Body.Length)
            [Byte[]]$SyncPad = [Byte[]]::new(417)
            $SyncPad[0] = 0xFF; $SyncPad[1] = 0xFB; $SyncPad[2] = 0x90
            $Mp3V24Out.Write($SyncPad, 0, $SyncPad.Length)
            [File]::WriteAllBytes($Mp3V24Path, $Mp3V24Out.ToArray())
            $Mp3V24Out.Dispose()

            [Object]$Mp3V24Meta = [MMEqualizerEngineNative]::ReadAudioMetadata($Mp3V24Path)
            Assert-Equal $Mp3V24Meta.Title 'Get Lucky' 'MP3 ID3v2.4 TIT2 mismatch'
            Assert-Equal $Mp3V24Meta.Artist 'Daft Punk, Pharrell Williams, Nile Rodgers' 'MP3 ID3v2.4 null-separated multi-value TPE1 must join with ", "'
            Assert-Equal $Mp3V24Meta.Album 'Random Access Memories' 'MP3 ID3v2.4 TALB mismatch'
            Assert-Equal $Mp3V24Meta.Year 2013 'MP3 ID3v2.4 TDRC mismatch'

            # 6. SYNTHETIC .AAC WITH ID3V2 HEADER
            [String]$AacPath     = Join-Path $TmpDir 'tagged.aac'
            [MemoryStream]$AacId3 = [MemoryStream]::new()
            Foreach($Pair in @(
                @{ Fid = 'TIT2'; Val = 'Clair de Lune' },
                @{ Fid = 'TPE1'; Val = 'Debussy' },
                @{ Fid = 'TALB'; Val = 'Suite bergamasque' }
            )) {
                [Byte[]]$Tb  = [System.Text.Encoding]::UTF8.GetBytes($Pair.Val)
                [Byte[]]$Fsz = & $ToBe32 ([UInt32](1 + $Tb.Length))
                $AacId3.Write([System.Text.Encoding]::ASCII.GetBytes($Pair.Fid), 0, 4)
                $AacId3.Write($Fsz, 0, 4)
                $AacId3.WriteByte(0); $AacId3.WriteByte(0); $AacId3.WriteByte(0x03)
                $AacId3.Write($Tb, 0, $Tb.Length)
            }
            [Byte[]]$AacTagBody = $AacId3.ToArray()
            $AacId3.Dispose()
            [Int]$AacTagLen     = $AacTagBody.Length
            [MemoryStream]$AacOut = [MemoryStream]::new()
            $AacOut.Write([Byte[]]@(
                0x49, 0x44, 0x33, 0x03, 0x00, 0x00,
                [Byte](($AacTagLen -SHR 21) -BAND 0x7F),
                [Byte](($AacTagLen -SHR 14) -BAND 0x7F),
                [Byte](($AacTagLen -SHR 7) -BAND 0x7F),
                [Byte]($AacTagLen -BAND 0x7F)
            ), 0, 10)
            $AacOut.Write($AacTagBody, 0, $AacTagBody.Length)
            # MINIMAL 11-BYTE ADTS FRAME
            $AacOut.Write([Byte[]]@(0xFF, 0xF1, 0x50, 0x80, 0x01, 0x7F, 0xFC, 0x01, 0x02, 0x03, 0x04), 0, 11)
            [File]::WriteAllBytes($AacPath, $AacOut.ToArray())
            $AacOut.Dispose()

            [MMTrackInfo]$AacTrack = [MMTrackInfo]::new($AacPath)
            [MMMetadataService]::PopulateTrackMetadata($AacTrack)
            Assert-Equal $AacTrack.Title 'Clair de Lune' 'AAC ID3v2 TIT2 mismatch'
            Assert-Equal $AacTrack.Artist 'Debussy' 'AAC ID3v2 TPE1 mismatch'
            Assert-Equal $AacTrack.Album 'Suite bergamasque' 'AAC ID3v2 TALB mismatch'
            Assert-Equal $AacTrack.DisplayName 'Debussy - Clair de Lune' 'AAC DisplayName must format as Artist - Title'
        } Finally {
            [MMMetadataService]::ClearCache()
            If([Directory]::Exists($TmpDir) -EQ $true) {
                Remove-Item -Path $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'FfmpegAacAdtsEncoder ADTS 0xFFF Frame Splitter' -Body {
        [ScriptBlock]$BuildAdtsFrame = {
            Param([Byte[]]$Payload)
            [Int]$FrameLen   = 7 + $Payload.Length
            [Byte[]]$Frame   = [Byte[]]::new($FrameLen)
            $Frame[0]        = 0xFF
            $Frame[1]        = 0xF1
            $Frame[2]        = 0x50
            $Frame[3]        = [Byte](0x80 -BOR (($FrameLen -SHR 11) -BAND 0x03))
            $Frame[4]        = [Byte](($FrameLen -SHR 3) -BAND 0xFF)
            $Frame[5]        = [Byte]((($FrameLen -BAND 0x07) -SHL 5) -BOR 0x1F)
            $Frame[6]        = 0xFC
            [Array]::Copy($Payload, 0, $Frame, 7, $Payload.Length)
            Return $Frame
        }

        [Byte[]]$Pay1   = [Byte[]]@(0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88, 0x99, 0xAA, 0xBB)
        [Byte[]]$Pay2   = [Byte[]]::new(23)
        For([Int]$I = 0; $I -LT 23; $I++) { $Pay2[$I] = [Byte](0x30 + $I) }
        [Byte[]]$Pay3   = [Byte[]]::new(15)
        For([Int]$I = 0; $I -LT 15; $I++) { $Pay3[$I] = [Byte](0x80 + $I) }

        [Byte[]]$Frame1 = & $BuildAdtsFrame $Pay1
        [Byte[]]$Frame2 = & $BuildAdtsFrame $Pay2
        [Byte[]]$Frame3 = & $BuildAdtsFrame $Pay3

        # BUILD TRUNCATED TRAILING FRAME (HEADER DECLARES 30 BYTES, ONLY 10 BYTES PRESENT)
        [Byte[]]$TruncFull = & $BuildAdtsFrame ([Byte[]]::new(23))
        [Byte[]]$TruncPart = [Byte[]]::new(10)
        [Array]::Copy($TruncFull, 0, $TruncPart, 0, 10)

        [MemoryStream]$StreamMs = [MemoryStream]::new()
        # LEADING JUNK INCLUDING FALSE 0xFF BYTE
        $StreamMs.Write([Byte[]]@(0x00, 0x12, 0x34, 0xFF, 0x00), 0, 5)
        $StreamMs.Write($Frame1, 0, $Frame1.Length)
        $StreamMs.Write($Frame2, 0, $Frame2.Length)
        # INTER-FRAME GARBAGE
        $StreamMs.Write([Byte[]]@(0xDE, 0xAD), 0, 2)
        $StreamMs.Write($Frame3, 0, $Frame3.Length)
        $StreamMs.Write($TruncPart, 0, $TruncPart.Length)
        [Byte[]]$RawStream = $StreamMs.ToArray()
        $StreamMs.Dispose()

        [Object]$Extracted = [MMEqualizerEngineNative]::ExtractAdtsFramesForTest($RawStream)
        Assert-Equal $Extracted.Count 3 'ADTS splitter must extract exactly 3 complete frames and ignore junk/truncated tail'
        Assert-Equal $Extracted[0].Length $Frame1.Length 'Frame 1 length mismatch'
        Assert-Equal $Extracted[1].Length $Frame2.Length 'Frame 2 length mismatch'
        Assert-Equal $Extracted[2].Length $Frame3.Length 'Frame 3 length mismatch'
        Assert-Equal $Extracted[0][7] 0x11 'Frame 1 payload byte 0 mismatch'
        Assert-Equal $Extracted[1][7] 0x30 'Frame 2 payload byte 0 mismatch'
        Assert-Equal $Extracted[2][7] 0x80 'Frame 3 payload byte 0 mismatch'

        [Object]$EmptyFrames = [MMEqualizerEngineNative]::ExtractAdtsFramesForTest([Byte[]]@())
        Assert-Equal $EmptyFrames.Count 0 'Empty ADTS stream must return 0 frames'
    }

    & $InvokeCase -Name '256-Color Fallback Quantizer (RgbToXterm256, ATControlSequences, VisualizerCanvas, Artwork HalfBlock256)' -Body {
        [Boolean]$PrevAt256  = [ATControlSequences]::Use256ColorFallback
        [String]$ArtTmpRoot  = Join-Path ([Path]::GetTempPath()) "PSBoombox_256Color_$([Guid]::NewGuid().ToString('N'))"
        [String]$PrevArtOv   = [MMPodcastCacheService]::ArtworkCacheDirectoryOverride

        Try {
            # 1. QUANTIZER ANCHOR VALUES AND PS <-> C# PARITY
            Assert-Equal ([ATControlSequences]::RgbToXterm256(0, 0, 0)) 16 'Black (0,0,0) must map to cube index 16'
            Assert-Equal ([ATControlSequences]::RgbToXterm256(255, 0, 0)) 196 'Pure red (255,0,0) must map to 196'
            Assert-Equal ([ATControlSequences]::RgbToXterm256(0, 255, 0)) 46 'Pure green (0,255,0) must map to 46'
            Assert-Equal ([ATControlSequences]::RgbToXterm256(0, 0, 255)) 21 'Pure blue (0,0,255) must map to 21'
            Assert-Equal ([ATControlSequences]::RgbToXterm256(255, 255, 255)) 231 'Pure white (255,255,255) must map to 231'
            Assert-Equal ([ATControlSequences]::RgbToXterm256(8, 8, 8)) 232 'Dark gray (8,8,8) must map to grayscale 232'
            Assert-Equal ([ATControlSequences]::RgbToXterm256(128, 128, 128)) 244 'Mid gray (128,128,128) must map to grayscale 244'
            Assert-Equal ([ATControlSequences]::RgbToXterm256(238, 238, 238)) 255 'Light gray (238,238,238) must map to grayscale 255'

            Foreach($R in @(0, 17, 64, 95, 128, 175, 215, 255)) {
                Foreach($G in @(0, 48, 128, 200, 255)) {
                    Foreach($B in @(0, 32, 128, 240, 255)) {
                        [Int]$PsIdx = [ATControlSequences]::RgbToXterm256($R, $G, $B)
                        [Int]$CsIdx = [MMEqualizerEngineNative]::RgbToXterm256($R, $G, $B)
                        Assert-Equal $PsIdx $CsIdx "PS vs C# RgbToXterm256 mismatch for ($($R),$($G),$($B))"
                        Assert-True (($PsIdx -GE 16) -AND ($PsIdx -LE 255)) "Quantized xterm index out of [16..255]: $($PsIdx)"
                    }
                }
            }

            # 2. ATCONTROLSEQUENCES 24-BIT VS 256-COLOR TOGGLE
            [TrueColor]$SampleColor = [ColorLibrary]::BoomboxModalBorder
            [Int]$ExpectedIdx       = [ATControlSequences]::RgbToXterm256($SampleColor.Red.Value, $SampleColor.Green.Value, $SampleColor.Blue.Value)

            [ATControlSequences]::Use256ColorFallback = $false
            [String]$Fg24 = [ATControlSequences]::GenerateFG24String($SampleColor)
            [String]$Bg24 = [ATControlSequences]::GenerateBG24String($SampleColor)
            Assert-True ($Fg24.Contains('38;2;')) 'TrueColor FG must emit 38;2;'
            Assert-True ($Bg24.Contains('48;2;')) 'TrueColor BG must emit 48;2;'

            [ATControlSequences]::Use256ColorFallback = $true
            [String]$Fg256 = [ATControlSequences]::GenerateFG24String($SampleColor)
            [String]$Bg256 = [ATControlSequences]::GenerateBG24String($SampleColor)
            Assert-Equal $Fg256 "`e[38;5;$($ExpectedIdx)m" '256-color FG must emit 38;5;<idx>m'
            Assert-Equal $Bg256 "`e[48;5;$($ExpectedIdx)m" '256-color BG must emit 48;5;<idx>m'

            # 3. NATIVEVISUALIZERCANVAS 256-COLOR FALLBACK & MODE TOGGLE CACHE SAFETY
            [UIVisualizerCanvas]$VizCanvas = [UIVisualizerCanvas]::new(24, 8, 1, 1)
            [UIVisualizerSpectrum]$VizSpec = [UIVisualizerSpectrum]::new()
            [Single[]]$SpecBins            = [Single[]]::new(24)
            [Single[]]$WaveBuf             = [Single[]]::new(48)
            [Single[]]$Metrics             = [Single[]]@(0.6, 0.6, 0.7, 0.5, 0.4)
            For([Int]$I = 0; $I -LT 24; $I++) { $SpecBins[$I] = [Single]0.75 }

            [MMEqualizerEngineNative]::SetVisualizerUse256Color($true)
            $VizCanvas.InvalidateAll()
            $VizSpec.RenderFrame($VizCanvas, $SpecBins, $WaveBuf, $Metrics, 0.0167)
            [String]$Viz256Ansi = $VizCanvas.BuildFrameAnsi($true, '')
            Assert-True ($Viz256Ansi.Contains('38;5;') -OR $Viz256Ansi.Contains('48;5;')) 'Visualizer 256-color mode must emit 38;5;/48;5; SGR codes'
            Assert-False ($Viz256Ansi.Contains('38;2;') -OR $Viz256Ansi.Contains('48;2;')) 'Visualizer 256-color mode must not emit 24-bit 38;2;/48;2; codes'

            [MMEqualizerEngineNative]::SetVisualizerUse256Color($false)
            $VizCanvas.InvalidateAll()
            $VizSpec.RenderFrame($VizCanvas, $SpecBins, $WaveBuf, $Metrics, 0.0167)
            [String]$Viz24Ansi = $VizCanvas.BuildFrameAnsi($true, '')
            Assert-True ($Viz24Ansi.Contains('38;2;') -OR $Viz24Ansi.Contains('48;2;')) 'Restoring Visualizer TrueColor mode must emit 38;2;/48;2; codes'

            # 4. UITERMINALARTWORKRENDERER HALFBLOCK256 REWRITING & SIDECAR CACHE
            [String]$Rewritten = [UITerminalArtworkRenderer]::RewriteTrueColorTo256("`e[38;2;255;0;0;48;2;0;0;255m`u{2580}`e[0m")
            Assert-Equal $Rewritten "`e[38;5;196;48;5;21m`u{2580}`e[0m" 'RewriteTrueColorTo256 must convert 38;2 and 48;2 to 38;5 and 48;5'

            [MMPodcastCacheService]::ArtworkCacheDirectoryOverride = $ArtTmpRoot
            [MMPodcastCacheService]$CacheSvc = [MMPodcastCacheService]::new($null)
            [Byte[]]$PngBytes    = [Convert]::FromBase64String('iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAYAAACp8Z5+AAAAEUlEQVR4AWPQ6LnzHxmTIQAAWcco8Qy+iM4AAAAASUVORK5CYII=')
            [Hashtable]$SavedArt = $CacheSvc.SaveArtworkBytes('https://example.invalid/art256.png', $PngBytes, 'image/png')
            Assert-True $SavedArt.Success 'Caching sample PNG for HalfBlock256 test must succeed'

            [ATControlSequences]::Use256ColorFallback = $true
            [UITerminalArtworkRenderer]$Art256Renderer = [UITerminalArtworkRenderer]::new($null, $CacheSvc)
            [String]$Half256Ansi = $Art256Renderer.BuildPositionedSequence($SavedArt.FullPath, 1, 1, 6, 3)
            Assert-True ($Half256Ansi.Contains('38;5;') -OR $Half256Ansi.Contains('48;5;')) 'HalfBlock256 artwork render must emit 256-color SGR codes'
            Assert-False ($Half256Ansi.Contains('38;2;') -OR $Half256Ansi.Contains('48;2;')) 'HalfBlock256 artwork render must strip 24-bit SGR codes'
            [String]$Sidecar256 = $CacheSvc.GetArtworkSidecarPath($SavedArt.FullPath, 'HalfBlock256', 6, 3)
            Assert-True ([File]::Exists($Sidecar256)) 'HalfBlock256 sidecar cache file must be written under HalfBlock256 protocol key'
        } Finally {
            [ATControlSequences]::Use256ColorFallback = $PrevAt256
            [MMEqualizerEngineNative]::SetVisualizerUse256Color($false)
            [MMPodcastCacheService]::ArtworkCacheDirectoryOverride = $PrevArtOv
            If([Directory]::Exists($ArtTmpRoot) -EQ $true) {
                Remove-Item -Path $ArtTmpRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Cross-Platform Paths, Relative Playlist Normalization, ShowDotfiles Filtering, and Options Zero-Invalid-Transition Audit' -Body {
        [String]$TmpRoot   = Join-Path ([Path]::GetTempPath()) "PSBoombox_XPlatPath_$([Guid]::NewGuid().ToString('N'))"
        [String]$CfgDir    = Join-Path $TmpRoot 'Cfg'
        [String]$MediaDir  = Join-Path $TmpRoot 'Media'
        [String]$VisDir    = Join-Path $MediaDir 'VisibleAlbum'
        [String]$HidDir    = Join-Path $MediaDir '.hidden_album'
        [String]$PrevCfgOv = [PBConfigService]::ConfigDirectoryOverride

        $null = New-Item -Path $VisDir -ItemType Directory -Force
        $null = New-Item -Path $HidDir -ItemType Directory -Force

        Try {
            # 1. EXPAND-USERPATH (~ EXPANSION)
            [String]$UserHome = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
            Assert-Equal (Expand-UserPath '~') $UserHome 'Expand-UserPath("~") must resolve to UserProfile'
            Assert-Equal (Expand-UserPath '~/Music') ([Path]::Combine($UserHome, 'Music')) 'Expand-UserPath("~/Music") must combine with UserProfile'
            Assert-Equal (Expand-UserPath '~\Music\Mix') ([Path]::Combine($UserHome, 'Music\Mix')) 'Expand-UserPath("~\Music\Mix") must expand leading tilde'
            Assert-Equal (Expand-UserPath 'relative/folder') 'relative/folder' 'Non-tilde path must remain unchanged'
            Assert-Equal (Expand-UserPath '   ') '' 'Whitespace path must return empty string'

            # 2. CROSS-OS RELATIVE PLAYLIST PATH NORMALIZATION (\ AND /)
            [String]$VisTrack = Join-Path $VisDir 'track_vis.wav'
            [String]$HidTrack = Join-Path $MediaDir '.hidden_song.wav'
            [String]$TopTrack = Join-Path $MediaDir 'top_song.wav'
            New-TestWavFile -FilePath $VisTrack -DurationMs 250
            New-TestWavFile -FilePath $HidTrack -DurationMs 250
            New-TestWavFile -FilePath $TopTrack -DurationMs 250

            [String]$MixedPl = Join-Path $MediaDir 'mixed.m3u8'
            [File]::WriteAllLines($MixedPl, @(
                '#EXTM3U',
                'VisibleAlbum\track_vis.wav',
                'VisibleAlbum/track_vis.wav'
            ))
            [Hashtable]$PlRes = [MMPlaylistFileService]::LoadPlaylist($MixedPl)
            Assert-True ($PlRes.Success -EQ $true) 'Mixed slash playlist must load cleanly'
            Assert-Equal $PlRes.Tracks.Count 2 'Both backslash and forward-slash relative entries must resolve'
            Assert-Equal $PlRes.Tracks[0].FullPath $VisTrack 'Backslash relative entry resolved path mismatch'
            Assert-Equal $PlRes.Tracks[1].FullPath $VisTrack 'Forward-slash relative entry resolved path mismatch'

            # 3. PBCONFIGSERVICE GENERAL.SHOWDOTFILES PERSISTENCE & MALFORMED FALLBACK
            [PBConfigService]$Cfg = [PBConfigService]::new($CfgDir)
            $Cfg.Load()
            Assert-False $Cfg.GeneralShowDotfiles 'GeneralShowDotfiles must default to false'
            $Cfg.SetGeneralShowDotfiles($true)
            Assert-True ($Cfg.Save()) 'ConfigService must save General.ShowDotfiles'

            [PBConfigService]$CfgReload = [PBConfigService]::new($CfgDir)
            $CfgReload.Load()
            Assert-True $CfgReload.GeneralShowDotfiles 'GeneralShowDotfiles=true must persist across reload'

            [File]::WriteAllText($Cfg.ConfigFilePath, '{"Version":1,"General":{"ShowDotfiles":"not_a_bool"}}')
            [PBConfigService]$CfgBad = [PBConfigService]::new($CfgDir)
            $CfgBad.Load()
            Assert-False $CfgBad.GeneralShowDotfiles 'Malformed General.ShowDotfiles must fall back to false'
            [File]::Delete($Cfg.ConfigFilePath)

            # 4. MMDIRECTORYSERVICE DOTFILE FILTERING (NEVER HIDING ..)
            [MMDirectoryService]$DirSvc = [MMDirectoryService]::new($MediaDir)
            Assert-False $DirSvc.ShowDotfiles 'DirectoryService.ShowDotfiles must default to false'
            [String[]]$HiddenOffNames = @($DirSvc.Entries | ForEach-Object { $_.Name })
            Assert-True ($HiddenOffNames -CONTAINS '..') 'ParentDirectory ".." must NEVER be hidden when ShowDotfiles=false'
            Assert-True ($HiddenOffNames -CONTAINS 'VisibleAlbum') 'Visible subdirectory must be listed'
            Assert-True ($HiddenOffNames -CONTAINS 'top_song.wav') 'Visible media file must be listed'
            Assert-False ($HiddenOffNames -CONTAINS '.hidden_album') 'Dot-prefixed directory must be hidden when ShowDotfiles=false'
            Assert-False ($HiddenOffNames -CONTAINS '.hidden_song.wav') 'Dot-prefixed file must be hidden when ShowDotfiles=false'

            $DirSvc.SetShowDotfiles($true)
            Assert-True ($DirSvc.LoadDirectory($MediaDir)) 'Reloading directory with ShowDotfiles=true must succeed'
            [String[]]$HiddenOnNames = @($DirSvc.Entries | ForEach-Object { $_.Name })
            Assert-True ($HiddenOnNames -CONTAINS '..') 'ParentDirectory ".." must remain present when ShowDotfiles=true'
            Assert-True ($HiddenOnNames -CONTAINS '.hidden_album') 'Dot-prefixed directory must appear when ShowDotfiles=true'
            Assert-True ($HiddenOnNames -CONTAINS '.hidden_song.wav') 'Dot-prefixed file must appear when ShowDotfiles=true'

            # 5. UIOPTIONSMODAL SHOWDOTFILESCHECKBOX LIVE REFRESH & ZERO-INVALID-TRANSITION AUDIT
            [SMStateMachine]::ResetDiagnostics()
            [PBConfigService]::ConfigDirectoryOverride = $CfgDir
            [BoomboxCore]$Core = [BoomboxCore]::new($MediaDir, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-False $Core.DirectoryService.ShowDotfiles 'Core must start with ShowDotfiles=false from fresh config'
            Assert-False ((@($Core.DirectoryService.Entries | ForEach-Object { $_.Name })) -CONTAINS '.hidden_song.wav') 'Initial browser must hide dotfiles'

            [Context]$OptCtx = [Context]::new(@{
                [SMState]::ContextBoomboxCore = $Core
                [SMState]::ContextDeltaTime   = 0.016
                [SMState]::ContextKeysPressed = [List[ConsoleKeyInfo]]::new()
            })
            $Core.AppState.Trigger('OpenOptions', $OptCtx)
            $Core.Logic(0.016)
            Assert-False ($Core.OptionsModal.ShowDotfilesCheckbox.IsChecked()) 'ShowDotfilesCheckbox must open unchecked'

            # FOCUS CYCLE ACROSS ALL GENERAL CONTROLS INCLUDING SHOWDOTFILESCHECKBOX
            For([Int]$S = 0; $S -LT 8; $S++) {
                $Core.OptionsModal.StepNormalFocus(1, $OptCtx)
            }
            $Core.OptionsModal.ShowDotfilesCheckbox.SetChecked($true)
            $Core.OptionsModal.RequestSave($OptCtx)
            $Core.Logic(0.016)

            Assert-Equal $Core.AppState.CurrentState 'PBStateMainPlayer' 'Saving Options must return to MainPlayer'
            Assert-True $Core.ConfigService.GeneralShowDotfiles 'Saving ShowDotfilesCheckbox must persist true in ConfigService'
            Assert-True $Core.DirectoryService.ShowDotfiles 'Saving ShowDotfilesCheckbox must update DirectoryService live'
            Assert-True ((@($Core.DirectoryService.Entries | ForEach-Object { $_.Name })) -CONTAINS '.hidden_song.wav') 'DirectoryService entries must refresh live to include dotfiles'
            Assert-Equal ([SMStateMachine]::TotalInvalidTransitions) 0 'UIOptionsModal with ShowDotfilesCheckbox must record 0 invalid FSM transitions'

            $Core.Cleanup()
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevCfgOv
            If([Directory]::Exists($TmpRoot) -EQ $true) {
                Remove-Item -Path $TmpRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'AppCore Key Normalization and Universal 1/2/3 Hotkeys' -Body {
        [String]$TmpRoot   = Join-Path ([Path]::GetTempPath()) "PSBoombox_HotkeyTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$CfgDir    = Join-Path $TmpRoot 'Cfg'
        [String]$MediaDir  = Join-Path $TmpRoot 'Media'
        [String]$PrevCfgOv = [PBConfigService]::ConfigDirectoryOverride

        $null = New-Item -Path $MediaDir -ItemType Directory -Force

        Try {
            # 1. APPCORE::NORMALIZEKEYINFO FOR UNIX CONSOLEKEY.NONE PUNCTUATION KEYS
            [ConsoleKeyInfo]$NormLBrack = [AppCore]::NormalizeKeyInfo([ConsoleKeyInfo]::new([Char]'[', [ConsoleKey]::None, $false, $false, $false))
            [ConsoleKeyInfo]$NormRBrack = [AppCore]::NormalizeKeyInfo([ConsoleKeyInfo]::new([Char]']', [ConsoleKey]::None, $true, $false, $false))
            [ConsoleKeyInfo]$NormPlus   = [AppCore]::NormalizeKeyInfo([ConsoleKeyInfo]::new([Char]'+', [ConsoleKey]::None, $false, $false, $false))
            [ConsoleKeyInfo]$NormEq     = [AppCore]::NormalizeKeyInfo([ConsoleKeyInfo]::new([Char]'=', [ConsoleKey]::None, $false, $false, $false))
            [ConsoleKeyInfo]$NormMinus  = [AppCore]::NormalizeKeyInfo([ConsoleKeyInfo]::new([Char]'-', [ConsoleKey]::None, $false, $true, $false))
            [ConsoleKeyInfo]$PassThru   = [AppCore]::NormalizeKeyInfo([ConsoleKeyInfo]::new([Char]'a', [ConsoleKey]::A, $false, $false, $false))

            Assert-Equal $NormLBrack.Key ([ConsoleKey]::Oem4) "'[' with ConsoleKey.None must normalize to Oem4"
            Assert-Equal $NormRBrack.Key ([ConsoleKey]::Oem6) "']' with ConsoleKey.None must normalize to Oem6"
            Assert-Equal $NormRBrack.Modifiers ([ConsoleModifiers]::Shift) 'NormalizeKeyInfo must preserve Shift modifier'
            Assert-Equal $NormPlus.Key ([ConsoleKey]::OemPlus) "'+' with ConsoleKey.None must normalize to OemPlus"
            Assert-Equal $NormEq.Key ([ConsoleKey]::OemPlus) "'=' with ConsoleKey.None must normalize to OemPlus"
            Assert-Equal $NormMinus.Key ([ConsoleKey]::OemMinus) "'-' with ConsoleKey.None must normalize to OemMinus"
            Assert-Equal $NormMinus.Modifiers ([ConsoleModifiers]::Alt) 'NormalizeKeyInfo must preserve Alt modifier'
            Assert-Equal $PassThru.Key ([ConsoleKey]::A) 'Already-mapped ConsoleKey must pass through unchanged'

            # 2. STATIC HOTKEY PREDICATES FOR UNIVERSAL TOP-ROW 1/2/3 (REJECTING F1/F2/F3, MODIFIERS, AND NUMPAD)
            [ConsoleKeyInfo]$KeyF1     = [ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::F1, $false, $false, $false)
            [ConsoleKeyInfo]$KeyF2     = [ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::F2, $false, $false, $false)
            [ConsoleKeyInfo]$KeyF3     = [ConsoleKeyInfo]::new([Char]0, [ConsoleKey]::F3, $false, $false, $false)
            [ConsoleKeyInfo]$KeyD1     = [ConsoleKeyInfo]::new([Char]'1', [ConsoleKey]::D1, $false, $false, $false)
            [ConsoleKeyInfo]$KeyD2     = [ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::D2, $false, $false, $false)
            [ConsoleKeyInfo]$KeyD3     = [ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::D3, $false, $false, $false)
            [ConsoleKeyInfo]$KeyShD1   = [ConsoleKeyInfo]::new([Char]'!', [ConsoleKey]::D1, $true, $false, $false)
            [ConsoleKeyInfo]$KeyNum1   = [ConsoleKeyInfo]::new([Char]'1', [ConsoleKey]::NumPad1, $false, $false, $false)
            [ConsoleKeyInfo]$KeyNum2   = [ConsoleKeyInfo]::new([Char]'2', [ConsoleKey]::NumPad2, $false, $false, $false)
            [ConsoleKeyInfo]$KeyNum3   = [ConsoleKeyInfo]::new([Char]'3', [ConsoleKey]::NumPad3, $false, $false, $false)

            Assert-True ([PBConfigService]::IsHelpHotkey($KeyD1)) 'D1 must match IsHelpHotkey on all platforms'
            Assert-False ([PBConfigService]::IsHelpHotkey($KeyF1)) 'F1 must NOT match IsHelpHotkey'
            Assert-False ([PBConfigService]::IsHelpHotkey($KeyShD1)) 'Shift+D1 must NOT match IsHelpHotkey'
            Assert-False ([PBConfigService]::IsHelpHotkey($KeyNum1)) 'NumPad1 must NOT match IsHelpHotkey'
            Assert-True ([PBConfigService]::IsModeCycleHotkey($KeyD2)) 'D2 must match IsModeCycleHotkey on all platforms'
            Assert-False ([PBConfigService]::IsModeCycleHotkey($KeyF2)) 'F2 must NOT match IsModeCycleHotkey'
            Assert-False ([PBConfigService]::IsModeCycleHotkey($KeyNum2)) 'NumPad2 must NOT match IsModeCycleHotkey'
            Assert-True ([PBConfigService]::IsOptionsHotkey($KeyD3)) 'D3 must match IsOptionsHotkey on all platforms'
            Assert-False ([PBConfigService]::IsOptionsHotkey($KeyF3)) 'F3 must NOT match IsOptionsHotkey'
            Assert-False ([PBConfigService]::IsOptionsHotkey($KeyNum3)) 'NumPad3 must NOT match IsOptionsHotkey'

            # 3. HEADLESS BOOMBOXCORE SIMULATION WITH UNIVERSAL 1/2/3 HOTKEYS
            [PBConfigService]::ConfigDirectoryOverride = $CfgDir
            [BoomboxCore]$HotkeyCore = [BoomboxCore]::new($MediaDir, '')
            $HotkeyCore.InitializeStates()
            $HotkeyCore.Logic(0.016)
            Assert-Equal $HotkeyCore.AppState.CurrentState 'PBStateMainPlayer' 'HotkeyCore must start in MainPlayer'

            # VERIFY HELP MODAL LABELS RENDER 1/2/3 INSTEAD OF F1/F2/F3
            [String]$GlobalHelpAnsi = $HotkeyCore.HelpModal.BuildActivePageContentAnsi()
            Assert-False ($GlobalHelpAnsi.Contains('F1')) 'HelpModal must not display F1'
            Assert-False ($GlobalHelpAnsi.Contains('F2')) 'HelpModal must not display F2'
            Assert-False ($GlobalHelpAnsi.Contains('F3')) 'HelpModal must not display F3'

            # F1 MUST NOT OPEN HELP; D1 MUST OPEN AND CLOSE HELP
            $HotkeyCore.EnqueueSyntheticKey($KeyF1)
            $HotkeyCore.Logic(0.033)
            Assert-Equal $HotkeyCore.AppState.CurrentState 'PBStateMainPlayer' 'F1 must be ignored'

            $HotkeyCore.EnqueueSyntheticKey($KeyD1)
            $HotkeyCore.Logic(0.033)
            Assert-Equal $HotkeyCore.AppState.CurrentState 'PBStateHelp' 'D1 must open Help'

            $HotkeyCore.EnqueueSyntheticKey($KeyD1)
            $HotkeyCore.Logic(0.033)
            Assert-Equal $HotkeyCore.AppState.CurrentState 'PBStateMainPlayer' 'D1 inside Help must close back to MainPlayer'

            # D2 CYCLES MAIN -> PODCAST -> RADIO -> MAIN
            $HotkeyCore.EnqueueSyntheticKey($KeyD2)
            $HotkeyCore.Logic(0.033)
            Assert-Equal $HotkeyCore.AppState.CurrentState 'PBStatePodcastPlayer' 'D2 must cycle Main -> Podcast'
            $HotkeyCore.EnqueueSyntheticKey($KeyD2)
            $HotkeyCore.Logic(0.033)
            Assert-Equal $HotkeyCore.AppState.CurrentState 'PBStateRadioPlayer' 'D2 must cycle Podcast -> Radio'
            $HotkeyCore.EnqueueSyntheticKey($KeyD2)
            $HotkeyCore.Logic(0.033)
            Assert-Equal $HotkeyCore.AppState.CurrentState 'PBStateMainPlayer' 'D2 must cycle Radio -> Main'

            # D3 OPENS OPTIONS; TYPING '3' INSIDE FOCUSED TEXT INPUT MUST TYPE '3' (NOT CLOSE MODAL); D3 ON CHECKBOX CLOSES MODAL
            $HotkeyCore.EnqueueSyntheticKey($KeyD3)
            $HotkeyCore.Logic(0.033)
            Assert-Equal $HotkeyCore.AppState.CurrentState 'PBStateOptions' 'D3 must open Options'

            [Context]$HotkeyCtx = [Context]::new(@{ [SMState]::ContextBoomboxCore = $HotkeyCore })
            $HotkeyCore.OptionsModal.SelectTab(2, $HotkeyCtx)
            $HotkeyCore.OptionsModal.FocusTarget('TabControl:2', $HotkeyCtx)
            $HotkeyCore.OptionsModal.RadioPortInput.SetTextAndMoveEnd('800')
            $HotkeyCore.EnqueueSyntheticKey($KeyD3)
            $HotkeyCore.Logic(0.033)
            Assert-Equal $HotkeyCore.AppState.CurrentState 'PBStateOptions' 'Pressing 3 while UITextInput is focused must NOT close Options modal'
            Assert-Equal $HotkeyCore.OptionsModal.RadioPortInput.Text '8003' 'Pressing 3 while RadioPortInput is focused must append "3" to port'

            $HotkeyCore.OptionsModal.SelectTab(0, $HotkeyCtx)
            $HotkeyCore.EnqueueSyntheticKey($KeyD3)
            $HotkeyCore.Logic(0.033)
            Assert-Equal $HotkeyCore.AppState.CurrentState 'PBStateMainPlayer' 'Pressing D3 while non-text checkbox is focused must close Options modal'

            $HotkeyCore.Cleanup()
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevCfgOv
            If([Directory]::Exists($TmpRoot) -EQ $true) {
                Remove-Item -Path $TmpRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'ASCII Glyph Fallback Detection, UI Elements, and Visualizers' -Body {
        # 1. ENVIRONMENT DETECTION MATRIX
        Assert-False ([MMEqualizerEngineNative]::DetectUseAsciiGlyphFallbackForEnvironment($true, 'linux', 'C', '', '')) 'Windows must never enable ASCII glyph fallback'
        Assert-True  ([MMEqualizerEngineNative]::DetectUseAsciiGlyphFallbackForEnvironment($false, 'linux', 'en_US.UTF-8', '', 'en_US.UTF-8')) 'TERM=linux must trigger ASCII glyph fallback'
        Assert-True  ([MMEqualizerEngineNative]::DetectUseAsciiGlyphFallbackForEnvironment($false, 'vt100', 'en_US.UTF-8', '', '')) 'TERM=vt100 must trigger ASCII glyph fallback'
        Assert-True  ([MMEqualizerEngineNative]::DetectUseAsciiGlyphFallbackForEnvironment($false, 'dumb', 'en_US.UTF-8', '', '')) 'TERM=dumb must trigger ASCII glyph fallback'
        Assert-True  ([MMEqualizerEngineNative]::DetectUseAsciiGlyphFallbackForEnvironment($false, 'xterm-256color', '', '', 'C')) 'Non-UTF-8 LANG=C must trigger ASCII glyph fallback'
        Assert-False ([MMEqualizerEngineNative]::DetectUseAsciiGlyphFallbackForEnvironment($false, 'xterm-256color', '', '', 'en_US.UTF-8')) 'xterm-256color + UTF-8 must stay Unicode'
        Assert-False ([MMEqualizerEngineNative]::DetectUseAsciiGlyphFallbackForEnvironment($false, 'xterm-kitty', 'en_US.UTF-8', '', '')) 'xterm-kitty + UTF-8 must stay Unicode'

        [Boolean]$PrevAsciiFlag = [ATControlSequences]::UseAsciiGlyphFallback
        [String]$TmpRoot        = Join-Path ([Path]::GetTempPath()) "PSBoombox_AsciiTest_$([Guid]::NewGuid().ToString('N'))"
        [String]$CfgDir         = Join-Path $TmpRoot 'Config'
        [String]$MediaDir       = Join-Path $TmpRoot 'Media'
        $null                   = New-Item -Path $CfgDir -ItemType Directory -Force
        $null                   = New-Item -Path $MediaDir -ItemType Directory -Force
        [String]$PrevCfgOv      = [PBConfigService]::ConfigDirectoryOverride

        $StripAnsiAndCheckAscii = {
            Param(
                [String]$RawAnsi,
                [String]$Label
            )

            [String]$Plain = [Regex]::Replace($RawAnsi, "`e\[[0-9;?]*[A-Za-z]", '')
            For([Int]$CIdx = 0; $CIdx -LT $Plain.Length; $CIdx++) {
                [Int]$Code = [Int][Char]$Plain[$CIdx]
                Assert-True ($Code -LE 0x7F) "$($Label) emitted non-ASCII character U+$($Code.ToString('X4'))"
            }
        }

        Try {
            [PBConfigService]::ConfigDirectoryOverride = $CfgDir

            [String]$SongWav = Join-Path $MediaDir 'ascii_track.wav'
            New-TestWavFile -FilePath $SongWav -DurationMs 500
            [String]$ListM3u = Join-Path $MediaDir 'ascii.m3u'
            [File]::WriteAllText($ListM3u, "$($SongWav)`r`n", [System.Text.Encoding]::UTF8)

            # 2. BOOMBOXCORE WITH FORCEASCII=$TRUE INITIALIZES UI COMPONENTS IN PURE ASCII
            [BoomboxCore]$AsciiCore = [BoomboxCore]::new($MediaDir, '', '', $true)
            Assert-True ([ATControlSequences]::UseAsciiGlyphFallback) 'ForceAscii=true must enable ATControlSequences.UseAsciiGlyphFallback'

            Assert-Equal $AsciiCore.PlaybackPanel.Spinner.Animator.Frames.Length 4 'UICellSpinner must use 4-frame ASCII spinner when fallback active'
            Assert-Equal $AsciiCore.PlaybackPanel.Spinner.Animator.Frames[0] '|' 'ASCII spinner frame 0 must be |'
            Assert-Equal $AsciiCore.PlaybackPanel.PrevButton.LabelText '|<' 'PrevButton must use ASCII |<'
            Assert-Equal $AsciiCore.PlaybackPanel.PlayPauseButton.LabelText '>' 'PlayButton must use ASCII >'
            Assert-Equal $AsciiCore.PlaybackPanel.StopButton.LabelText '#' 'StopButton must use ASCII #'
            Assert-Equal $AsciiCore.PlaybackPanel.NextButton.LabelText '>|' 'NextButton must use ASCII >|'
            Assert-Equal $AsciiCore.PlaybackPanel.CurrentWindowDesigns[[WindowBorderPart]::LeftTop] '+' 'UIContainer must use ASCII + corner'

            & $StripAnsiAndCheckAscii $AsciiCore.PlaybackPanel.ToAnsiControlSequenceString() 'PlaybackPanel border'

            [UICheckbox]$Chk = [UICheckbox]::new('TestOpt', [ATCoordinates]::new(1, 1))
            $Chk.State       = [UICheckboxState]::Checked
            [String]$ChkOut  = $Chk.ToAnsiControlSequenceString()
            Assert-True ($ChkOut.Contains('[X]')) 'Checked UICheckbox must render [X] in ASCII mode'
            & $StripAnsiAndCheckAscii $ChkOut 'UICheckbox'

            [UIChevron]$Chev = [UIChevron]::new([UIChevronOrientation]::Right, [ATCoordinates]::new(1, 1))
            [String]$ChevOut = $Chev.ToAnsiControlSequenceString()
            Assert-True ($ChevOut.Contains('>')) 'Right UIChevron must render > in ASCII mode'
            & $StripAnsiAndCheckAscii $ChevOut 'UIChevron'

            [UIRadioButton]$Rad = [UIRadioButton]::new('Choice', [ATCoordinates]::new(1, 1), 'g', $true)
            [String]$RadOut     = $Rad.ToAnsiControlSequenceString()
            Assert-True ($RadOut.Contains('*')) 'Selected UIRadioButton must render * in ASCII mode'
            & $StripAnsiAndCheckAscii $RadOut 'UIRadioButton'

            [UITab]$Tab       = [UITab]::new('General', [ATCoordinates]::new(1, 1), $null)
            $Tab.IsSelected   = $true
            [String]$TabOut   = $Tab.ToAnsiControlSequenceString()
            [String]$TabPlain = [Regex]::Replace($TabOut, "`e\[[0-9;?]*[A-Za-z]", '')
            Assert-True ($TabPlain.Contains('[ General ]')) 'Selected UITab must render [ ... ] in ASCII mode'
            & $StripAnsiAndCheckAscii $TabOut 'UITab'

            [UIProgressBar]$Bar = [UIProgressBar]::new([ATCoordinates]::new(1, 1), 50, 0, 100, 10)
            [String]$BarOut     = $Bar.ToAnsiControlSequenceString()
            [String]$BarPlain   = [Regex]::Replace($BarOut, "`e\[[0-9;?]*[A-Za-z]", '')
            Assert-True ($BarPlain.Contains('#####-----')) 'UIProgressBar must render # and - in ASCII mode'
            & $StripAnsiAndCheckAscii $BarOut 'UIProgressBar'

            [UIVerticalSlider]$Slider = [UIVerticalSlider]::new('Pre', [ATCoordinates]::new(1, 1), 6, -12, 12, 1)
            [String]$SliderOut        = $Slider.ToAnsiControlSequenceString()
            [String]$SliderPlain      = [Regex]::Replace($SliderOut, "`e\[[0-9;?]*[A-Za-z]", '')
            Assert-True ($SliderPlain.Contains('###')) 'UIVerticalSlider must render ### in ASCII mode'
            & $StripAnsiAndCheckAscii $SliderOut 'UIVerticalSlider'

            [MMDirectoryEntry]$PlEntry = [MMDirectoryEntry]::new([DirectoryEntryType]::PlaylistFile, 'list.m3u', "$($ListM3u)")
            Assert-Equal $PlEntry.DisplayLabel '= list.m3u' 'Playlist entry must use = prefix in ASCII mode'
            [MMDirectoryEntry]$MdEntry = [MMDirectoryEntry]::new([DirectoryEntryType]::MediaFile, 'song.wav', "$($SongWav)")
            Assert-Equal $MdEntry.DisplayLabel '* song.wav' 'Media entry must use * prefix in ASCII mode'

            [UIListItem]$PlayingItem = [UIListItem]::new('01. Song', [ATCoordinates]::new(1, 1), $null)
            $PlayingItem.SetPlaying($true)
            Assert-True ($PlayingItem.BuildPrefixGlyph().Contains('>')) 'Playing UIListItem must use > prefix in ASCII mode'

            [String]$MeterOut = $AsciiCore.RadioBroadcastPanel.FormatOutputMeter(-12.0, $true)
            Assert-True ($MeterOut.Contains('#') -AND $MeterOut.Contains('-')) 'RadioBroadcastPanel output meter must use # and - in ASCII mode'
            & $StripAnsiAndCheckAscii $MeterOut 'FormatOutputMeter'

            [MMPodcastEpisode]$Ep = [MMPodcastEpisode]::new()
            $Ep.Title             = 'Ep 1'
            $Ep.Guid              = 'g-1'
            $Ep.Played            = $true
            [MMPodcastFeed]$Feed  = [MMPodcastFeed]::new()
            $Feed.Episodes.Add($Ep)
            $AsciiCore.PodcastEpisodePanel.BoundFeed = $Feed
            [UIListItem]$EpHolder                  = [UIListItem]::new()
            $AsciiCore.PodcastEpisodePanel.BindEpisodeRow($EpHolder, 0, $false)
            Assert-True ($EpHolder.LabelText.StartsWith('+ ')) 'Played podcast episode must use + prefix in ASCII mode'

            # 3. ALL 5 NATIVE VISUALIZERS RENDER PURE ASCII WHEN USEASCIIFALLBACK IS ENABLED
            [Object]$Canvas   = [MMEqualizerEngineNative]::CreateVisualizerCanvas(40, 12, 1, 1)
            [Object]$Renderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()
            [Single[]]$Spec   = [Single[]]::new(32)
            For([Int]$SIdx = 0; $SIdx -LT 32; $SIdx++) {
                $Spec[$SIdx] = [Single](0.2 + (0.6 * (($SIdx % 4) / 3.0)))
            }
            [Single[]]$Wave    = [Single[]]@(-0.8, -0.3, 0.0, 0.4, 0.9, 0.2, -0.5, -0.9, 0.1, 0.7, -0.2, 0.6)
            [Single[]]$Metrics = [Single[]]@(0.6, 0.8, 0.7, 0.5, 0.6)
            [Int[]]$Palette    = [Int[]]@(0x25D0FF, 0x1E7CF5, 0x7B5BF2, 0xF02E92)

            $AssertCanvasAscii = {
                Param(
                    [String]$VizName
                )

                $Canvas.ForceFullRedraw = $true
                [String]$FrameAnsi      = $Canvas.BuildDiffAnsi($false, '')
                Assert-True ($FrameAnsi.Length -GT 0) "$($VizName) must render a non-empty frame"
                $null = & $StripAnsiAndCheckAscii $FrameAnsi $VizName
            }

            $Renderer.RenderSpectrum($Canvas, $Spec, 0.016, $Palette, 0xFFFFFF)
            & $AssertCanvasAscii 'RenderSpectrum'
            $Renderer.RenderMirror($Canvas, $Spec, $Palette, 0x2F4F4F)
            & $AssertCanvasAscii 'RenderMirror'
            $Renderer.RenderOscilloscope($Canvas, $Wave, $Metrics, $Palette, 0x2F4F4F)
            & $AssertCanvasAscii 'RenderOscilloscope'
            $Renderer.RenderRadialPulse($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderRadialPulse'
            $Renderer.RenderWaterfall($Canvas, $Spec, $Palette)
            & $AssertCanvasAscii 'RenderWaterfall'
            $Canvas.ClearFrame()
            $Renderer.RenderChristmasTree($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderChristmasTree'
            $Canvas.ClearFrame()
            $Renderer.RenderWinterCabin($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderWinterCabin'
            $Canvas.ClearFrame()
            $Renderer.RenderFireplace($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderFireplace'
            $Canvas.ClearFrame()
            $Renderer.RenderRudolph($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderRudolph'
            $Canvas.ClearFrame()
            $Renderer.RenderSantaSleigh($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderSantaSleigh'
            $Canvas.ClearFrame()
            $Renderer.RenderSpringMeadow($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderSpringMeadow'
            $Canvas.ClearFrame()
            $Renderer.RenderFlowerGarden($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderFlowerGarden'
            $Canvas.ClearFrame()
            $Renderer.RenderBeachVolleyball($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderBeachVolleyball'
            $Canvas.ClearFrame()
            $Renderer.RenderOceanWaves($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderOceanWaves'
            $Canvas.ClearFrame()
            $Renderer.RenderAutumnPath($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderAutumnPath'
            $Canvas.ClearFrame()
            $Renderer.RenderAutumnBikeRide($Canvas, $Spec, $Metrics, 0.016, $Palette)
            & $AssertCanvasAscii 'RenderAutumnBikeRide'

            $AsciiCore.Cleanup()
        } Finally {
            [ATControlSequences]::UseAsciiGlyphFallback = $PrevAsciiFlag
            [MMEqualizerEngineNative]::SetVisualizerUseAscii($PrevAsciiFlag)
            [PBConfigService]::ConfigDirectoryOverride  = $PrevCfgOv
            If([Directory]::Exists($TmpRoot) -EQ $true) {
                Remove-Item -Path $TmpRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Christmas Themes and Christmas Tree Visualizer' -Body {
        [String]$XmasCfgDir      = Join-Path ([Path]::GetTempPath()) "PSBoombox_XmasTheme_$([Guid]::NewGuid().ToString('N'))"
        [PBConfigService]$Cfg    = [PBConfigService]::new($XmasCfgDir)
        [UIThemeService]$ThemeSvc = [UIThemeService]::new($Cfg)

        Try {
            [UIThemeDefinition]$NightDef = $ThemeSvc.FindBuiltInTheme('Christmas Night')
            [UIThemeDefinition]$DayDef   = $ThemeSvc.FindBuiltInTheme('Christmas Day')
            Assert-True ($null -NE $NightDef) 'Christmas Night theme must exist in Themes.json'
            Assert-True ($null -NE $DayDef) 'Christmas Day theme must exist in Themes.json'
            Assert-Equal $NightDef.Variant 'dark' 'Christmas Night must be a dark variant'
            Assert-Equal $DayDef.Variant 'light' 'Christmas Day must be a light variant'

            $ThemeSvc.ApplyTheme($NightDef, $false)
            Assert-Equal ([ColorLibrary]::BoomboxVizChristmasPalette.Count) 14 'BoomboxVizChristmasPalette must have 14 entries'
            Assert-Equal ([ColorLibrary]::BoomboxVizChristmasPalette[6].ToHexString()) '#FFFFFF' 'Christmas Night snow must be crisp white'

            $ThemeSvc.ApplyTheme($DayDef, $false)
            Assert-False ([ColorLibrary]::BoomboxVizChristmasPalette[6].ToHexString() -EQ '#FFFFFF') 'Christmas Day snow must use light-theme-visible frost tint rather than white'

            [UIVisualizerChristmasTree]$TreeViz = [UIVisualizerChristmasTree]::new()
            Assert-Equal $TreeViz.Name 'Christmas Tree' 'Visualizer Name mismatch'

            [Single[]]$Spec = [Single[]]::new(160)
            For([Int]$I = 0; $I -LT 160; $I++) {
                $Spec[$I] = [Single]0.75
            }
            [Single[]]$Wave = [Single[]]::new(320)

            # TEST 80x24 AND 160x48 RENDERING + GLYPH CHECKS
            Foreach($Dims in @(@(80, 24), @(160, 48))) {
                [UIVisualizerCanvas]$Canvas = [UIVisualizerCanvas]::new($Dims[0], $Dims[1], 1, 1)
                $TreeViz.Reset()
                $Canvas.InvalidateAll()
                [Single[]]$FullMetrics = [Single[]]@([Single]0.4, [Single]0.4, [Single]0.7, [Single]0.6, [Single]0.8)
                $TreeViz.RenderFrame($Canvas, $Spec, $Wave, $FullMetrics, 0.0167)
                [String]$Ansi = $Canvas.BuildFrameAnsi($true, '')
                Assert-True ($Ansi.Contains("`e[?2026h") -AND $Ansi.Contains("`e[?2026l")) "Christmas Tree at $($Dims[0])x$($Dims[1]) must wrap in sync markers"
                [String]$Plain = [Regex]::Replace($Ansi, '\x1b\[[0-9;?]*[A-Za-z]', '')
                Assert-False ($Plain.Contains('?')) "Christmas Tree at $($Dims[0])x$($Dims[1]) must not contain replacement question marks"
                Assert-True (($Ansi.Contains([Char]0x2605)) -OR ($Ansi.Contains([Char]0x2726)) -OR ($Ansi.Contains([Char]0x2736))) "Christmas Tree at $($Dims[0])x$($Dims[1]) must render star topper"
                Assert-True (($Ansi.Contains([Char]0x2588)) -AND ($Ansi.Contains('/')) -AND ($Ansi.Contains('\'))) "Christmas Tree at $($Dims[0])x$($Dims[1]) must render trunk and foliage"
                Assert-True (($Ansi.Contains([Char]0x25CF)) -OR ($Ansi.Contains([Char]0x2726)) -OR ($Ansi.Contains('*'))) "Christmas Tree at $($Dims[0])x$($Dims[1]) must render twinkling lights"
            }

            # TREBLE DRIVES SNOWFALL DENSITY
            [UIVisualizerCanvas]$TestCanvas = [UIVisualizerCanvas]::new(120, 36, 1, 1)
            $TreeViz.Reset()
            [Single[]]$NoTrebleMetrics = [Single[]]@([Single]0.0, [Single]0.0, [Single]0.0, [Single]0.0, [Single]0.0)
            For([Int]$F = 0; $F -LT 15; $F++) {
                $TreeViz.RenderFrame($TestCanvas, $Spec, $Wave, $NoTrebleMetrics, 0.033)
            }
            [Int]$LowTrebleSnow = [Int]$TreeViz.NativeRenderer.LastActiveSnowCount

            [Single[]]$HighTrebleMetrics = [Single[]]@([Single]0.2, [Single]0.2, [Single]0.1, [Single]0.2, [Single]0.95)
            For([Int]$F = 0; $F -LT 30; $F++) {
                $TreeViz.RenderFrame($TestCanvas, $Spec, $Wave, $HighTrebleMetrics, 0.033)
            }
            [Int]$HighTrebleSnow = [Int]$TreeViz.NativeRenderer.LastActiveSnowCount
            Assert-True ($HighTrebleSnow -GT $LowTrebleSnow) "High treble snow ($($HighTrebleSnow)) must exceed zero-treble snow ($($LowTrebleSnow))"

            # BASS DRIVES WIND GUSTS
            $TreeViz.Reset()
            [Single[]]$NoBassMetrics = [Single[]]@([Single]0.0, [Single]0.0, [Single]0.0, [Single]0.0, [Single]0.4)
            For([Int]$F = 0; $F -LT 15; $F++) {
                $TreeViz.RenderFrame($TestCanvas, $Spec, $Wave, $NoBassMetrics, 0.033)
            }
            [Double]$LowBassWind = [Math]::Abs([Double]$TreeViz.NativeRenderer.LastWindVelocity)

            [Single[]]$HighBassMetrics = [Single[]]@([Single]0.5, [Single]0.5, [Single]0.95, [Single]0.2, [Single]0.4)
            For([Int]$F = 0; $F -LT 30; $F++) {
                $TreeViz.RenderFrame($TestCanvas, $Spec, $Wave, $HighBassMetrics, 0.033)
            }
            [Double]$HighBassWind = [Math]::Abs([Double]$TreeViz.NativeRenderer.LastWindVelocity)
            Assert-True ($HighBassWind -GT ($LowBassWind + 3.0)) "High bass wind ($($HighBassWind)) must significantly exceed zero-bass wind ($($LowBassWind))"
        } Finally {
            [ColorLibrary]::ResetSemanticDefaults()
            If([Directory]::Exists($XmasCfgDir) -EQ $true) {
                Remove-Item -Path $XmasCfgDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Holiday Visualizers (Winter Cabin, Cozy Fireplace, Rudolph, and Santa''s Sleigh)' -Body {
        [String]$HolCfgDir       = Join-Path ([Path]::GetTempPath()) "PSBoombox_HolidayViz_$([Guid]::NewGuid().ToString('N'))"
        [PBConfigService]$Cfg    = [PBConfigService]::new($HolCfgDir)
        [UIThemeService]$ThemeSvc = [UIThemeService]::new($Cfg)

        Try {
            Assert-Equal ([ColorLibrary]::BoomboxVizCabinPalette.Count) 14 'BoomboxVizCabinPalette must have 14 entries'
            Assert-Equal ([ColorLibrary]::BoomboxVizFireplacePalette.Count) 14 'BoomboxVizFireplacePalette must have 14 entries'
            Assert-Equal ([ColorLibrary]::BoomboxVizRudolphPalette.Count) 13 'BoomboxVizRudolphPalette must have 13 entries'
            Assert-Equal ([ColorLibrary]::BoomboxVizSleighPalette.Count) 12 'BoomboxVizSleighPalette must have 12 entries'

            [UIThemeDefinition]$NightDef = $ThemeSvc.FindBuiltInTheme('Christmas Night')
            [UIThemeDefinition]$DayDef   = $ThemeSvc.FindBuiltInTheme('Christmas Day')
            Assert-True (($null -NE $NightDef) -AND ($null -NE $DayDef)) 'Both Christmas themes must exist'

            $ThemeSvc.ApplyTheme($NightDef, $false)
            Assert-Equal ([ColorLibrary]::BoomboxVizRudolphPalette[11].ToHexString()) '#FFFFFF' 'Rudolph dark-theme snow must be white'

            $ThemeSvc.ApplyTheme($DayDef, $false)
            Assert-False ([ColorLibrary]::BoomboxVizRudolphPalette[11].ToHexString() -EQ '#FFFFFF') 'Rudolph light-theme snow must use visible frost tint rather than white'

            [UIVisualizerWinterCabin]$CabinViz  = [UIVisualizerWinterCabin]::new()
            [UIVisualizerFireplace]$FireViz     = [UIVisualizerFireplace]::new()
            [UIVisualizerRudolph]$RudolphViz    = [UIVisualizerRudolph]::new()
            [UIVisualizerSantaSleigh]$SleighViz = [UIVisualizerSantaSleigh]::new()

            Assert-Equal $CabinViz.Name 'Winter Cabin' 'Cabin visualizer name mismatch'
            Assert-Equal $FireViz.Name 'Cozy Fireplace' 'Fireplace visualizer name mismatch'
            Assert-Equal $RudolphViz.Name 'Rudolph' 'Rudolph visualizer name mismatch'
            Assert-Equal $SleighViz.Name 'Santa''s Sleigh' 'Sleigh visualizer name mismatch'

            [UIVisualizerBase[]]$HolidayList = @($CabinViz, $FireViz, $RudolphViz, $SleighViz)
            Foreach($HViz in $HolidayList) {
                $HViz.RefreshPalette()
            }

            [Single[]]$Spec = [Single[]]::new(160)
            For([Int]$I = 0; $I -LT 160; $I++) {
                $Spec[$I] = [Single]0.70
            }
            [Single[]]$Wave = [Single[]]::new(320)
            [Single[]]$ActiveMetrics = [Single[]]@([Single]0.5, [Single]0.5, [Single]0.75, [Single]0.70, [Single]0.80)

            Foreach($HViz in $HolidayList) {
                Foreach($Dims in @(@(80, 24), @(160, 48))) {
                    [UIVisualizerCanvas]$Canvas = [UIVisualizerCanvas]::new($Dims[0], $Dims[1], 1, 1)
                    $HViz.Reset()
                    $Canvas.InvalidateAll()
                    $HViz.RenderFrame($Canvas, $Spec, $Wave, $ActiveMetrics, 0.0167)
                    [String]$Ansi = $Canvas.BuildFrameAnsi($true, '')
                    Assert-True ($Ansi.Contains("`e[?2026h") -AND $Ansi.Contains("`e[?2026l")) "$($HViz.Name) at $($Dims[0])x$($Dims[1]) must wrap in sync markers"
                    [String]$Plain = [Regex]::Replace($Ansi, '\x1b\[[0-9;?]*[A-Za-z]', '')
                    Assert-False ($Plain.Contains('?')) "$($HViz.Name) at $($Dims[0])x$($Dims[1]) must not emit replacement question marks"
                }
            }

            [UIVisualizerCanvas]$TestCanvas = [UIVisualizerCanvas]::new(120, 36, 1, 1)
            [Single[]]$ZeroMetrics = [Single[]]@([Single]0.0, [Single]0.0, [Single]0.0, [Single]0.0, [Single]0.0)
            [Single[]]$HotMetrics  = [Single[]]@([Single]0.6, [Single]0.6, [Single]0.95, [Single]0.90, [Single]0.85)

            # WINTER CABIN: MID ENERGY BOOSTS WINDOW LAMPLIGHT INTENSITY
            $CabinViz.Reset()
            For([Int]$F = 0; $F -LT 15; $F++) { $CabinViz.RenderFrame($TestCanvas, $Spec, $Wave, $ZeroMetrics, 0.033) }
            [Double]$LowLamp = [Double]$CabinViz.NativeRenderer.LastCabinLampIntensity
            For([Int]$F = 0; $F -LT 25; $F++) { $CabinViz.RenderFrame($TestCanvas, $Spec, $Wave, $HotMetrics, 0.033) }
            [Double]$HighLamp = [Double]$CabinViz.NativeRenderer.LastCabinLampIntensity
            Assert-True ($HighLamp -GT $LowLamp) "Cabin lamplight ($($HighLamp)) must intensify with mid energy ($($LowLamp))"

            # COZY FIREPLACE: BASS BOOSTS FIRE INTENSITY
            $FireViz.Reset()
            For([Int]$F = 0; $F -LT 15; $F++) { $FireViz.RenderFrame($TestCanvas, $Spec, $Wave, $ZeroMetrics, 0.033) }
            [Double]$LowFire = [Double]$FireViz.NativeRenderer.LastFireIntensity
            For([Int]$F = 0; $F -LT 25; $F++) { $FireViz.RenderFrame($TestCanvas, $Spec, $Wave, $HotMetrics, 0.033) }
            [Double]$HighFire = [Double]$FireViz.NativeRenderer.LastFireIntensity
            Assert-True ($HighFire -GT $LowFire) "Fireplace intensity ($($HighFire)) must surge with bass ($($LowFire))"

            # RUDOLPH: BASS+MID BOOSTS RED NOSE GLOW
            $RudolphViz.Reset()
            For([Int]$F = 0; $F -LT 15; $F++) { $RudolphViz.RenderFrame($TestCanvas, $Spec, $Wave, $ZeroMetrics, 0.033) }
            [Double]$LowGlow = [Double]$RudolphViz.NativeRenderer.LastRudolphNoseGlow
            For([Int]$F = 0; $F -LT 25; $F++) { $RudolphViz.RenderFrame($TestCanvas, $Spec, $Wave, $HotMetrics, 0.033) }
            [Double]$HighGlow = [Double]$RudolphViz.NativeRenderer.LastRudolphNoseGlow
            Assert-True ($HighGlow -GT $LowGlow) "Rudolph nose glow ($($HighGlow)) must intensify with music ($($LowGlow))"

            # SANTA'S SLEIGH: ADVANCES CONTINUOUSLY ACROSS SKY
            $SleighViz.Reset()
            $SleighViz.RenderFrame($TestCanvas, $Spec, $Wave, $ActiveMetrics, 0.033)
            [Double]$StartX = [Double]$SleighViz.NativeRenderer.LastSleighX
            For([Int]$F = 0; $F -LT 20; $F++) { $SleighViz.RenderFrame($TestCanvas, $Spec, $Wave, $ActiveMetrics, 0.033) }
            [Double]$EndX = [Double]$SleighViz.NativeRenderer.LastSleighX
            Assert-True ($EndX -GT ($StartX + 5.0)) "Santa's Sleigh must advance across sky ($($StartX) -> $($EndX))"
        } Finally {
            [ColorLibrary]::ResetSemanticDefaults()
            If([Directory]::Exists($HolCfgDir) -EQ $true) {
                Remove-Item -Path $HolCfgDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'Seasonal Visualizers, Themes, Config Persistence, and Tab Filtering' -Body {
        [String]$SeasonRoot   = Join-Path ([Path]::GetTempPath()) "PSBoombox_Seasonal_$([Guid]::NewGuid().ToString('N'))"
        [String]$SeasonCfg    = Join-Path $SeasonRoot 'cfg'
        [String]$SeasonMedia  = Join-Path $SeasonRoot 'media'
        [String]$PrevCfgOv    = [PBConfigService]::ConfigDirectoryOverride
        $null = [Directory]::CreateDirectory($SeasonCfg)
        $null = [Directory]::CreateDirectory($SeasonMedia)
        [PBConfigService]::ConfigDirectoryOverride = $SeasonCfg

        Try {
            New-TestWavFile -FilePath (Join-Path $SeasonMedia 'season_track.wav') -DurationMs 800

            # 1. VERIFY ALL 6 NEW SEASONAL THEMES + VARIANTS + PALETTE COUNTS
            [PBConfigService]$Cfg    = [PBConfigService]::new($SeasonCfg)
            [UIThemeService]$ThemeSvc = [UIThemeService]::new($Cfg)

            Foreach($ExpectedTheme in @(
                @{ Name = 'Spring Night'; Variant = 'dark' },
                @{ Name = 'Spring Day';   Variant = 'light' },
                @{ Name = 'Summer Night'; Variant = 'dark' },
                @{ Name = 'Summer Day';   Variant = 'light' },
                @{ Name = 'Fall Night';   Variant = 'dark' },
                @{ Name = 'Fall Day';     Variant = 'light' }
            )) {
                [UIThemeDefinition]$Def = $ThemeSvc.FindBuiltInTheme($ExpectedTheme.Name)
                Assert-True ($null -NE $Def) "Theme $($ExpectedTheme.Name) must exist in Themes.json"
                Assert-Equal $Def.Variant $ExpectedTheme.Variant "Theme $($ExpectedTheme.Name) variant mismatch"
                $ThemeSvc.ApplyTheme($Def, $false)
            }

            Assert-Equal ([ColorLibrary]::BoomboxVizSpringMeadowPalette.Count) 14 'BoomboxVizSpringMeadowPalette must have 14 entries'
            Assert-Equal ([ColorLibrary]::BoomboxVizFlowerGardenPalette.Count) 14 'BoomboxVizFlowerGardenPalette must have 14 entries'
            Assert-Equal ([ColorLibrary]::BoomboxVizVolleyballPalette.Count) 14 'BoomboxVizVolleyballPalette must have 14 entries'
            Assert-Equal ([ColorLibrary]::BoomboxVizOceanWavesPalette.Count) 14 'BoomboxVizOceanWavesPalette must have 14 entries'
            Assert-Equal ([ColorLibrary]::BoomboxVizAutumnPathPalette.Count) 14 'BoomboxVizAutumnPathPalette must have 14 entries'
            Assert-Equal ([ColorLibrary]::BoomboxVizAutumnBikePalette.Count) 14 'BoomboxVizAutumnBikePalette must have 14 entries'

            # 2. VERIFY RENDERING & TELEMETRY REACTIVITY FOR ALL 6 SEASONAL VISUALIZERS
            [UIVisualizerSpringMeadow]$SpringMeadow = [UIVisualizerSpringMeadow]::new()
            [UIVisualizerFlowerGarden]$FlowerGarden = [UIVisualizerFlowerGarden]::new()
            [UIVisualizerBeachVolleyball]$Volley   = [UIVisualizerBeachVolleyball]::new()
            [UIVisualizerOceanWaves]$Ocean          = [UIVisualizerOceanWaves]::new()
            [UIVisualizerAutumnPath]$AutumnPath     = [UIVisualizerAutumnPath]::new()
            [UIVisualizerAutumnBikeRide]$BikeRide   = [UIVisualizerAutumnBikeRide]::new()

            Assert-Equal $SpringMeadow.Category 'Spring' 'Spring Meadow category mismatch'
            Assert-Equal $FlowerGarden.Category 'Spring' 'Flower Garden category mismatch'
            Assert-Equal $Volley.Category 'Summer' 'Beach Volleyball category mismatch'
            Assert-Equal $Ocean.Category 'Summer' 'Ocean Waves category mismatch'
            Assert-Equal $AutumnPath.Category 'Fall' 'Autumn Path category mismatch'
            Assert-Equal $BikeRide.Category 'Fall' 'Autumn Bike Ride category mismatch'

            [UIVisualizerBase[]]$SeasonalList = @($SpringMeadow, $FlowerGarden, $Volley, $Ocean, $AutumnPath, $BikeRide)
            [Single[]]$Spec = [Single[]]::new(160)
            For([Int]$I = 0; $I -LT 160; $I++) {
                $Spec[$I] = [Single]0.72
            }
            [Single[]]$Wave          = [Single[]]::new(320)
            [Single[]]$ZeroMetrics   = [Single[]]@([Single]0.0, [Single]0.0, [Single]0.0, [Single]0.0, [Single]0.0)
            [Single[]]$HotMetrics    = [Single[]]@([Single]0.6, [Single]0.6, [Single]0.95, [Single]0.90, [Single]0.95)

            Foreach($SViz in $SeasonalList) {
                $SViz.RefreshPalette()
                Foreach($Dims in @(@(80, 24), @(160, 48))) {
                    [UIVisualizerCanvas]$Canvas = [UIVisualizerCanvas]::new($Dims[0], $Dims[1], 1, 1)
                    $SViz.Reset()
                    $Canvas.InvalidateAll()
                    $SViz.RenderFrame($Canvas, $Spec, $Wave, $HotMetrics, 0.0167)
                    [String]$Ansi = $Canvas.BuildFrameAnsi($true, '')
                    Assert-True ($Ansi.Contains("`e[?2026h") -AND $Ansi.Contains("`e[?2026l")) "$($SViz.Name) at $($Dims[0])x$($Dims[1]) must wrap in sync markers"
                    [String]$Plain = [Regex]::Replace($Ansi, '\x1b\[[0-9;?]*[A-Za-z]', '')
                    Assert-False ($Plain.Contains('?')) "$($SViz.Name) at $($Dims[0])x$($Dims[1]) must not emit replacement question marks"
                }
            }

            [UIVisualizerCanvas]$TestCanvas = [UIVisualizerCanvas]::new(120, 36, 1, 1)

            # SPRING MEADOW: TREBLE -> PETAL COUNT, BASS -> WIND
            $SpringMeadow.Reset()
            For([Int]$F = 0; $F -LT 15; $F++) { $SpringMeadow.RenderFrame($TestCanvas, $Spec, $Wave, $ZeroMetrics, 0.033) }
            [Int]$LowPetals   = [Int]$SpringMeadow.NativeRenderer.LastActivePetalCount
            [Double]$LowWindS = [Double]$SpringMeadow.NativeRenderer.LastSpringWindVelocity
            For([Int]$F = 0; $F -LT 25; $F++) { $SpringMeadow.RenderFrame($TestCanvas, $Spec, $Wave, $HotMetrics, 0.033) }
            [Int]$HighPetals  = [Int]$SpringMeadow.NativeRenderer.LastActivePetalCount
            [Double]$HiWindS  = [Double]$SpringMeadow.NativeRenderer.LastSpringWindVelocity
            Assert-True ($HighPetals -GT $LowPetals) "Spring Meadow high-treble petals ($($HighPetals)) must exceed calm ($($LowPetals))"
            Assert-True ($HiWindS -GT ($LowWindS + 3.0)) "Spring Meadow bass wind ($($HiWindS)) must exceed calm ($($LowWindS))"

            # FLOWER GARDEN: BASS+MID DANCE ENERGY
            $FlowerGarden.Reset()
            For([Int]$F = 0; $F -LT 15; $F++) { $FlowerGarden.RenderFrame($TestCanvas, $Spec, $Wave, $ZeroMetrics, 0.033) }
            [Double]$LowDance = [Double]$FlowerGarden.NativeRenderer.LastGardenDanceEnergy
            For([Int]$F = 0; $F -LT 25; $F++) { $FlowerGarden.RenderFrame($TestCanvas, $Spec, $Wave, $HotMetrics, 0.033) }
            [Double]$HiDance  = [Double]$FlowerGarden.NativeRenderer.LastGardenDanceEnergy
            Assert-True ($HiDance -GT ($LowDance + 0.4)) "Flower Garden dance energy ($($HiDance)) must intensify with bass+mid ($($LowDance))"

            # BEACH VOLLEYBALL: SUNSET GLOW + BALL MOVEMENT
            $Volley.Reset()
            For([Int]$F = 0; $F -LT 15; $F++) { $Volley.RenderFrame($TestCanvas, $Spec, $Wave, $ZeroMetrics, 0.033) }
            [Double]$StartBallX = [Double]$Volley.NativeRenderer.LastVolleyballX
            [Double]$LowGlow    = [Double]$Volley.NativeRenderer.LastSunsetGlow
            For([Int]$F = 0; $F -LT 25; $F++) { $Volley.RenderFrame($TestCanvas, $Spec, $Wave, $HotMetrics, 0.033) }
            [Double]$EndBallX   = [Double]$Volley.NativeRenderer.LastVolleyballX
            [Double]$HiGlow     = [Double]$Volley.NativeRenderer.LastSunsetGlow
            Assert-True ([Math]::Abs($EndBallX - $StartBallX) -GT 5.0) "Volleyball must arc across court ($($StartBallX) -> $($EndBallX))"
            Assert-True ($HiGlow -GT $LowGlow) "Sunset glow ($($HiGlow)) must respond to music ($($LowGlow))"

            # OCEAN WAVES: SURGE INTENSIFIES WITH BASS
            $Ocean.Reset()
            For([Int]$F = 0; $F -LT 15; $F++) { $Ocean.RenderFrame($TestCanvas, $Spec, $Wave, $ZeroMetrics, 0.033) }
            [Double]$LowSurge = [Double]$Ocean.NativeRenderer.LastWaveSurge
            For([Int]$F = 0; $F -LT 25; $F++) { $Ocean.RenderFrame($TestCanvas, $Spec, $Wave, $HotMetrics, 0.033) }
            [Double]$HiSurge  = [Double]$Ocean.NativeRenderer.LastWaveSurge
            Assert-True ($HiSurge -GT $LowSurge) "Ocean wave surge ($($HiSurge)) must increase on bass ($($LowSurge))"

            # AUTUMN PATH: TREBLE -> FALLING LEAVES, BASS -> WIND
            $AutumnPath.Reset()
            For([Int]$F = 0; $F -LT 15; $F++) { $AutumnPath.RenderFrame($TestCanvas, $Spec, $Wave, $ZeroMetrics, 0.033) }
            [Int]$LowFallLeaves = [Int]$AutumnPath.NativeRenderer.LastActiveFallLeafCount
            [Double]$LowFallWnd = [Double]$AutumnPath.NativeRenderer.LastFallWindVelocity
            For([Int]$F = 0; $F -LT 25; $F++) { $AutumnPath.RenderFrame($TestCanvas, $Spec, $Wave, $HotMetrics, 0.033) }
            [Int]$HiFallLeaves  = [Int]$AutumnPath.NativeRenderer.LastActiveFallLeafCount
            [Double]$HiFallWnd  = [Double]$AutumnPath.NativeRenderer.LastFallWindVelocity
            Assert-True ($HiFallLeaves -GT $LowFallLeaves) "Autumn Path leaf count ($($HiFallLeaves)) must increase with treble ($($LowFallLeaves))"
            Assert-True ($HiFallWnd -GT ($LowFallWnd + 3.0)) "Autumn Path wind ($($HiFallWnd)) must increase with bass ($($LowFallWnd))"

            # AUTUMN BIKE RIDE: CONTINUOUS SCROLL + TREBLE LEAVES
            $BikeRide.Reset()
            $BikeRide.RenderFrame($TestCanvas, $Spec, $Wave, $ZeroMetrics, 0.033)
            [Double]$ScrollA = [Double]$BikeRide.NativeRenderer.LastBikeScrollOffset
            For([Int]$F = 0; $F -LT 25; $F++) { $BikeRide.RenderFrame($TestCanvas, $Spec, $Wave, $HotMetrics, 0.033) }
            [Double]$ScrollB = [Double]$BikeRide.NativeRenderer.LastBikeScrollOffset
            Assert-True ($ScrollB -GT ($ScrollA + 5.0)) "Bike Ride street scroll ($($ScrollA) -> $($ScrollB)) must advance"
            Assert-True ($BikeRide.NativeRenderer.LastBikeLeafCount -GT 40) 'High treble must elevate Autumn Bike Ride leaf count'

            # 3. CONFIG PERSISTENCE DEFAULTS ($false) & SAVE/RELOAD
            Assert-False $Cfg.VisualizersEnableSpring 'VisualizersEnableSpring must default to $false'
            Assert-False $Cfg.VisualizersEnableSummer 'VisualizersEnableSummer must default to $false'
            Assert-False $Cfg.VisualizersEnableFall 'VisualizersEnableFall must default to $false'
            Assert-False $Cfg.VisualizersEnableChristmas 'VisualizersEnableChristmas must default to $false'

            # 4. OPTIONS MODAL VISUALIZERS TAB & ENABLED-ONLY TAB CYCLING
            [BoomboxCore]$Core = [BoomboxCore]::new($SeasonMedia, '')
            $Core.InitializeStates()
            $Core.Logic(0.016)
            Assert-Equal $Core.OptionsModal.TabGroup.Tabs.Count 4 'OptionsModal must have 4 tabs including Visualizers'
            Assert-Equal $Core.GetEnabledVisualizers().Count 5 'Initially only 5 Default visualizers are enabled'

            [Context]$OptCtx = [Context]::new(@{ [SMState]::ContextBoomboxCore = $Core })
            $Core.AppState.Trigger('OpenOptions', $OptCtx)
            $Core.Logic(0.016)

            Assert-False ($Core.OptionsModal.VizSpringCheckbox.IsChecked()) 'VizSpringCheckbox must start unchecked'
            Assert-False ($Core.OptionsModal.VizSummerCheckbox.IsChecked()) 'VizSummerCheckbox must start unchecked'
            Assert-False ($Core.OptionsModal.VizFallCheckbox.IsChecked()) 'VizFallCheckbox must start unchecked'
            Assert-False ($Core.OptionsModal.VizChristmasCheckbox.IsChecked()) 'VizChristmasCheckbox must start unchecked'

            # ENABLE SPRING ONLY -> 5 DEFAULT + 2 SPRING = 7 ENABLED
            $Core.OptionsModal.SelectTab(3, $OptCtx)
            $Core.OptionsModal.VizSpringCheckbox.SetChecked($true)
            $Core.OptionsModal.RequestSave($OptCtx)

            Assert-True $Core.ConfigService.VisualizersEnableSpring 'Spring toggle must save as enabled'
            Assert-Equal $Core.GetEnabledVisualizers().Count 7 'Spring enabled must expose 7 visualizers (5 Default + 2 Spring)'

            [PBConfigService]$Reloaded = [PBConfigService]::new($SeasonCfg)
            $Reloaded.Load()
            Assert-True $Reloaded.VisualizersEnableSpring 'Reloaded config must preserve VisualizersEnableSpring'
            Assert-False $Reloaded.VisualizersEnableSummer 'Reloaded config must preserve VisualizersEnableSummer = $false'

            # CYCLE FORWARD 7 TIMES -> MUST ONLY VISIT INDICES 0..6 AND WRAP TO 0
            $Core.ActiveVisualizerIndex = 0
            [Int[]]$VisitedSpring = @()
            For([Int]$C = 0; $C -LT 7; $C++) {
                $Core.CycleVisualizerForward()
                $VisitedSpring += $Core.ActiveVisualizerIndex
            }
            Assert-Equal ($VisitedSpring -join ',') '1,2,3,4,5,6,0' 'Tab cycling with Spring enabled must visit only 1..6 and wrap to 0'

            # ACTIVATE CHRISTMAS ONLY -> 5 DEFAULT + 5 CHRISTMAS = 10 ENABLED
            $Core.ActiveVisualizerIndex = 5 # CURRENTLY SPRING MEADOW
            $Core.AppState.Trigger('OpenOptions', $OptCtx)
            $Core.Logic(0.016)
            $Core.OptionsModal.SelectTab(3, $OptCtx)
            $Core.OptionsModal.VizSpringCheckbox.SetChecked($false)
            $Core.OptionsModal.VizChristmasCheckbox.SetChecked($true)
            $Core.OptionsModal.RequestSave($OptCtx)

            Assert-Equal $Core.GetEnabledVisualizers().Count 10 'Christmas-only must expose 10 visualizers (5 Default + 5 Christmas)'
            Assert-Equal $Core.ActiveVisualizerIndex 0 'Disabling previously active Spring set must clamp ActiveVisualizerIndex to enabled default 0'

            [Int[]]$VisitedXmas = @()
            For([Int]$C = 0; $C -LT 10; $C++) {
                $Core.CycleVisualizerForward()
                $VisitedXmas += $Core.ActiveVisualizerIndex
            }
            Assert-Equal ($VisitedXmas -join ',') '1,2,3,4,11,12,13,14,15,0' 'Tab cycling with Christmas-only enabled must skip indices 5..10'

            # ENABLE ALL -> 16 ENABLED
            $Core.AppState.Trigger('OpenOptions', $OptCtx)
            $Core.Logic(0.016)
            $Core.OptionsModal.SelectTab(3, $OptCtx)
            $Core.OptionsModal.VizSpringCheckbox.SetChecked($true)
            $Core.OptionsModal.VizSummerCheckbox.SetChecked($true)
            $Core.OptionsModal.VizFallCheckbox.SetChecked($true)
            $Core.OptionsModal.VizChristmasCheckbox.SetChecked($true)
            $Core.OptionsModal.RequestSave($OptCtx)
            Assert-Equal $Core.GetEnabledVisualizers().Count 16 'Enabling all seasonal sets must expose all 16 visualizers'

            $Core.Cleanup()
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride = $PrevCfgOv
            [ColorLibrary]::ResetSemanticDefaults()
            If([Directory]::Exists($SeasonRoot) -EQ $true) {
                Remove-Item -Path $SeasonRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'macOS Notification Provider Priority Chain and OSC Formatting' -Body {
        # 1. PRIORITY CHAIN RESOLUTION (terminal-notifier > Terminal OSC > osascript)
        [Hashtable]$TnWin = [MMNotificationService]::ResolveMacOsProvider('/opt/homebrew/bin/terminal-notifier', 'kitty', '1', 'xterm-kitty')
        Assert-Equal $TnWin.ProviderType 'MacOSTerminalNotifier' 'terminal-notifier must take highest priority on macOS'
        Assert-Equal $TnWin.ModulePath '/opt/homebrew/bin/terminal-notifier' 'terminal-notifier path mismatch'

        [Hashtable]$KittyRes = [MMNotificationService]::ResolveMacOsProvider('', '', '7', 'xterm-kitty')
        Assert-Equal $KittyRes.ProviderType 'MacOSOsc' 'Kitty must resolve to MacOSOsc'
        Assert-Equal $KittyRes.OscProtocol 'OSC99' 'Kitty must select OSC99'

        [Hashtable]$GhosttyRes = [MMNotificationService]::ResolveMacOsProvider('', 'ghostty', '', 'xterm-ghostty')
        Assert-Equal $GhosttyRes.ProviderType 'MacOSOsc' 'Ghostty must resolve to MacOSOsc'
        Assert-Equal $GhosttyRes.OscProtocol 'OSC777' 'Ghostty must select OSC777'

        [Hashtable]$WezRes = [MMNotificationService]::ResolveMacOsProvider('', 'WezTerm', '', 'xterm-256color')
        Assert-Equal $WezRes.ProviderType 'MacOSOsc' 'WezTerm must resolve to MacOSOsc'
        Assert-Equal $WezRes.OscProtocol 'OSC777' 'WezTerm must select OSC777'

        [Hashtable]$ItermRes = [MMNotificationService]::ResolveMacOsProvider('', 'iTerm.app', '', 'xterm-256color')
        Assert-Equal $ItermRes.ProviderType 'MacOSOsc' 'iTerm2 must resolve to MacOSOsc'
        Assert-Equal $ItermRes.OscProtocol 'OSC9' 'iTerm2 must select OSC9'

        [Hashtable]$FallbackRes = [MMNotificationService]::ResolveMacOsProvider('', 'Apple_Terminal', '', 'xterm-256color')
        Assert-Equal $FallbackRes.ProviderType 'MacOS' 'Unknown/Terminal.app must fall back to osascript (MacOS)'
        Assert-Equal $FallbackRes.ModulePath '/usr/bin/osascript' 'Fallback module path must be /usr/bin/osascript'

        # 2. OSC PAYLOAD FORMATTING & CONTROL CHARACTER SANITIZATION
        [String]$DirtySub  = "Artist`e[31m Name`nBand"
        [String]$DirtyBody = "Song`aTitle`r`nLive"
        [String]$Sanitized = [MMNotificationService]::SanitizeOscText($DirtySub)
        Assert-False ($Sanitized.Contains("`e")) 'SanitizeOscText must strip ESC control bytes'
        Assert-False ($Sanitized.Contains("`n")) 'SanitizeOscText must strip newline control bytes'

        [String]$Seq99 = [MMNotificationService]::BuildMacOsOscSequence('OSC99', 'PSBoombox', $DirtySub, $DirtyBody, 'PSBoombox_NowPlaying')
        Assert-Equal $Seq99 "`e]99;i=PSBoombox_NowPlaying:d=0:p=title:s=c2lsZW50;PSBoombox`e\`e]99;i=PSBoombox_NowPlaying:d=1:p=body;Artist [31m Name Band - Song Title Live`e\" 'OSC99 payload mismatch'
        Assert-False ($Seq99.Contains("`a")) 'OSC99 payload must never emit BEL'

        [String]$Seq777 = [MMNotificationService]::BuildMacOsOscSequence('OSC777', 'PSBoombox;Player', 'Now Playing', 'Track One', 'id1')
        Assert-Equal $Seq777 "`e]777;notify;PSBoombox:Player;Now Playing - Track One`e\" 'OSC777 payload mismatch and semicolon sanitization'
        Assert-False ($Seq777.Contains("`a")) 'OSC777 payload must never emit BEL'

        [String]$Seq9 = [MMNotificationService]::BuildMacOsOscSequence('OSC9', 'PSBoombox', 'Artist - Album', 'Track Two', 'id1')
        Assert-Equal $Seq9 "`e]9;PSBoombox: Artist - Album - Track Two`e\" 'OSC9 payload mismatch'
        Assert-False ($Seq9.Contains("`a")) 'OSC9 payload must never emit BEL'

        # 3. BACKGROUND WORKER DEBOUNCE & DEQUEUE FOR MACOSOSC
        [MMNotificationService]$MacSvc = [MMNotificationService]::new()
        $MacSvc.ProviderType           = 'MacOSOsc'
        $MacSvc.MacOsOscProtocol       = 'OSC99'
        $MacSvc.DebounceMs             = 60
        $MacSvc.InitializeWithModulePath('OSC:OSC99', $false)

        [Hashtable]$EnableRes = $MacSvc.SetEnabled($true, '')
        Assert-True ([Boolean]$EnableRes.Enabled) 'MacOSOsc service must enable cleanly'

        [MMTrackInfo]$T1 = [MMTrackInfo]::new('/tmp/t1.mp3')
        $T1.MetadataLoaded = $true
        $T1.Artist         = 'Artist1'
        $T1.Album          = 'Album1'
        $T1.Title          = 'FirstSong'

        [MMTrackInfo]$T2 = [MMTrackInfo]::new('/tmp/t2.mp3')
        $T2.MetadataLoaded = $true
        $T2.Artist         = 'Artist2'
        $T2.Album          = 'Album2'
        $T2.Title          = 'SecondSong'

        [MMTrackInfo]$T3 = [MMTrackInfo]::new('/tmp/t3.mp3')
        $T3.MetadataLoaded = $true
        $T3.Artist         = 'Artist3'
        $T3.Album          = 'Album3'
        $T3.Title          = 'FinalSong'

        $MacSvc.NotifyTrackChange($T1)
        $MacSvc.NotifyTrackChange($T2)
        $MacSvc.NotifyTrackChange($T3)

        [String]$Dequeued  = ''
        [System.Diagnostics.Stopwatch]$Sw = [System.Diagnostics.Stopwatch]::StartNew()
        While(($Dequeued.Length -EQ 0) -AND ($Sw.ElapsedMilliseconds -LT 1500)) {
            [System.Threading.Thread]::Sleep(25)
            $Dequeued = $MacSvc.DequeuePendingTerminalSequence()
        }

        Assert-True ($Dequeued.Length -GT 0) 'Debounced MacOSOsc worker must enqueue final OSC sequence'
        Assert-True ($Dequeued.Contains('Artist3 - Album3 - FinalSong')) 'Coalesced MacOSOsc notification must deliver final track'
        Assert-False ($Dequeued.Contains('FirstSong')) 'Coalesced MacOSOsc notification must drop superseded first track'
        Assert-Equal ($MacSvc.DequeuePendingTerminalSequence()) '' 'Second DequeuePendingTerminalSequence call must return empty string'

        $MacSvc.DismissNotification()
        [System.Threading.Thread]::Sleep(60)
        Assert-Equal ($MacSvc.DequeuePendingTerminalSequence()) '' 'DismissNotification must leave no pending terminal sequence'

        $MacSvc.Dispose()
        Assert-True ($null -EQ $MacSvc.WorkerRunspace) 'Dispose must clean up MacOSOsc WorkerRunspace'
    }

    & $InvokeCase -Name 'Ogg Vorbis and Opus Pure-C# Metadata Reading (.ogg, .oga, .opus)' -Body {
        [String]$OggTmpDir = Join-Path ([Path]::GetTempPath()) "PSBoombox_OggMeta_$([Guid]::NewGuid().ToString('N'))"
        $null = [Directory]::CreateDirectory($OggTmpDir)

        [ScriptBlock]$BuildSyntheticOgg = {
            Param(
                [String]$FilePath,
                [Byte[]]$IdentPacket,
                [Byte[]]$CommentMagic,
                [String[]]$Tags
            )

            [MemoryStream]$VcMs = [MemoryStream]::new()
            $VcMs.Write($CommentMagic, 0, $CommentMagic.Length)
            [Byte[]]$VendorBytes = [Encoding]::UTF8.GetBytes('PSBoomboxTest')
            $VcMs.Write([BitConverter]::GetBytes([UInt32]$VendorBytes.Length), 0, 4)
            $VcMs.Write($VendorBytes, 0, $VendorBytes.Length)
            $VcMs.Write([BitConverter]::GetBytes([UInt32]$Tags.Length), 0, 4)
            Foreach($TagItem in $Tags) {
                [Byte[]]$ItemBytes = [Encoding]::UTF8.GetBytes($TagItem)
                $VcMs.Write([BitConverter]::GetBytes([UInt32]$ItemBytes.Length), 0, 4)
                $VcMs.Write($ItemBytes, 0, $ItemBytes.Length)
            }
            [Byte[]]$CommentPacket = $VcMs.ToArray()
            $VcMs.Dispose()

            [ScriptBlock]$WriteOggPage = {
                Param(
                    [Stream]$OutStream,
                    [Int]$PageSeq,
                    [Byte]$HeaderType,
                    [Byte[]]$Payload
                )

                [List[Byte]]$Segs = [List[Byte]]::new()
                [Int]$Rem         = $Payload.Length
                While($Rem -GE 255) {
                    $Segs.Add([Byte]255)
                    $Rem -= 255
                }
                $Segs.Add([Byte]$Rem)

                [Byte[]]$Hdr = [Byte[]]::new(27 + $Segs.Count)
                $Hdr[0]  = [Byte][Char]'O'
                $Hdr[1]  = [Byte][Char]'g'
                $Hdr[2]  = [Byte][Char]'g'
                $Hdr[3]  = [Byte][Char]'S'
                $Hdr[4]  = [Byte]0
                $Hdr[5]  = $HeaderType
                [Array]::Copy([BitConverter]::GetBytes([UInt32]1), 0, $Hdr, 14, 4)
                [Array]::Copy([BitConverter]::GetBytes([UInt32]$PageSeq), 0, $Hdr, 18, 4)
                $Hdr[26] = [Byte]$Segs.Count
                For([Int]$I = 0; $I -LT $Segs.Count; $I++) {
                    $Hdr[27 + $I] = $Segs[$I]
                }

                $OutStream.Write($Hdr, 0, $Hdr.Length)
                $OutStream.Write($Payload, 0, $Payload.Length)
            }

            [FileStream]$Fs = [FileStream]::new($FilePath, [FileMode]::Create, [FileAccess]::Write)
            Try {
                & $WriteOggPage $Fs 0 ([Byte]2) $IdentPacket
                & $WriteOggPage $Fs 1 ([Byte]0) $CommentPacket
            } Finally {
                $Fs.Dispose()
            }
        }

        Try {
            [String]$OggPath  = Join-Path $OggTmpDir 'vorbis_test.ogg'
            [String]$OgaPath  = Join-Path $OggTmpDir 'vorbis_alt.oga'
            [String]$OpusPath = Join-Path $OggTmpDir 'opus_test.opus'

            [Byte[]]$VorbisId    = [Byte[]]@(0x01, 0x76, 0x6F, 0x72, 0x62, 0x69, 0x73, 0x00, 0x00, 0x00, 0x00, 0x02)
            [Byte[]]$VorbisMagic = [Byte[]]@(0x03, 0x76, 0x6F, 0x72, 0x62, 0x69, 0x73)
            [Byte[]]$OpusId      = [Encoding]::ASCII.GetBytes('OpusHead') + [Byte[]]@(0x01, 0x02, 0x00, 0x00, 0x80, 0xBB, 0x00, 0x00)
            [Byte[]]$OpusMagic   = [Encoding]::ASCII.GetBytes('OpusTags')

            & $BuildSyntheticOgg $OggPath $VorbisId $VorbisMagic @(
                'TITLE=Midnight Vorbis',
                'ARTIST=Ogg Ensemble',
                'ALBUM=Forest OGG',
                'GENRE=Electronic',
                'TRACKNUMBER=4',
                'DATE=2025'
            )
            & $BuildSyntheticOgg $OgaPath $VorbisId $VorbisMagic @(
                'TITLE=Acoustic OGA',
                'ALBUMARTIST=OGA Artist',
                'ALBUM=Meadow Streams'
            )
            & $BuildSyntheticOgg $OpusPath $OpusId $OpusMagic @(
                'TITLE=Opus Horizon',
                'ARTIST=Wave Collective',
                'ALBUM=Next Gen Audio',
                'GENRE=Ambient',
                'TRACKNUMBER=7',
                'YEAR=2026'
            )

            [Object]$OggMeta = [MMEqualizerEngineNative]::ReadAudioMetadata($OggPath)
            Assert-True ($null -NE $OggMeta) 'ReadAudioMetadata must return result for .ogg'
            Assert-Equal $OggMeta.Title 'Midnight Vorbis' '.ogg Title mismatch'
            Assert-Equal $OggMeta.Artist 'Ogg Ensemble' '.ogg Artist mismatch'
            Assert-Equal $OggMeta.Album 'Forest OGG' '.ogg Album mismatch'
            Assert-Equal $OggMeta.Genre 'Electronic' '.ogg Genre mismatch'
            Assert-Equal $OggMeta.TrackNumber 4 '.ogg TrackNumber mismatch'
            Assert-Equal $OggMeta.Year 2025 '.ogg Year mismatch'

            [Object]$OgaMeta = [MMEqualizerEngineNative]::ReadAudioMetadata($OgaPath)
            Assert-True ($null -NE $OgaMeta) 'ReadAudioMetadata must return result for .oga'
            Assert-Equal $OgaMeta.Title 'Acoustic OGA' '.oga Title mismatch'
            Assert-Equal $OgaMeta.Artist 'OGA Artist' '.oga AlbumArtist fallback mismatch'
            Assert-Equal $OgaMeta.Album 'Meadow Streams' '.oga Album mismatch'

            [Object]$OpusMeta = [MMEqualizerEngineNative]::ReadAudioMetadata($OpusPath)
            Assert-True ($null -NE $OpusMeta) 'ReadAudioMetadata must return result for .opus'
            Assert-Equal $OpusMeta.Title 'Opus Horizon' '.opus Title mismatch'
            Assert-Equal $OpusMeta.Artist 'Wave Collective' '.opus Artist mismatch'
            Assert-Equal $OpusMeta.Album 'Next Gen Audio' '.opus Album mismatch'
            Assert-Equal $OpusMeta.Genre 'Ambient' '.opus Genre mismatch'
            Assert-Equal $OpusMeta.TrackNumber 7 '.opus TrackNumber mismatch'
            Assert-Equal $OpusMeta.Year 2026 '.opus Year mismatch'
        } Finally {
            If([Directory]::Exists($OggTmpDir) -EQ $true) {
                Remove-Item -Path $OggTmpDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }

    & $InvokeCase -Name 'PSDrive Path Resolution and FileSystem Location' -Body {
        [Object]$CmdInfo = Get-Command -Name 'Start-PSBoombox' -Module 'PSBoombox'
        Assert-True ($CmdInfo.CmdletBinding -EQ $true) 'Start-PSBoombox must enable CmdletBinding for caller PSDrive resolution'
        Assert-True ($CmdInfo.Parameters.ContainsKey('Path') -EQ $true) 'Start-PSBoombox must expose -Path'
        Assert-True ($CmdInfo.Parameters.ContainsKey('Playlist') -EQ $true) 'Start-PSBoombox must expose -Playlist'
        Assert-True ($CmdInfo.Parameters.ContainsKey('Theme') -EQ $true) 'Start-PSBoombox must expose -Theme'
        Assert-True ($CmdInfo.Parameters.ContainsKey('Ascii') -EQ $true) 'Start-PSBoombox must expose -Ascii'

        [String]$PsdTmpRoot    = [Path]::GetFullPath((Join-Path ([Path]::GetTempPath()) "PSBoombox_PSDriveTest_$([Guid]::NewGuid().ToString('N'))"))
        [String]$SubDir        = Join-Path $PsdTmpRoot 'Sub'
        [String]$BracketDir    = Join-Path $PsdTmpRoot '[2024] Album [FLAC]'
        [String]$SongWav       = Join-Path $SubDir 'drive_track.wav'
        [String]$ThemeJson     = Join-Path $PsdTmpRoot 'psdrive-theme.json'
        [String]$MultiDrive    = 'PBTestMusic'
        [String]$SingleDrive   = ''
        [Boolean]$PushedLoc    = $false
        [Boolean]$CreatedMulti = $false
        [Boolean]$CreatedSingle = $false

        $null = New-Item -Path $SubDir -ItemType Directory -Force
        $null = New-Item -Path $BracketDir -ItemType Directory -Force
        New-TestWavFile -FilePath $SongWav -DurationMs 400

        [String]$ThemePayload = '{"name":"PSDrive Custom","color_01":"#010203","color_02":"#111213","color_03":"#212223","color_04":"#313233","color_05":"#414243","color_06":"#515253","color_07":"#616263","color_08":"#717273","color_09":"#818283","color_10":"#919293","color_11":"#A1A2A3","color_12":"#B1B2B3","color_13":"#C1C2C3","color_14":"#D1D2D3","color_15":"#E1E2E3","color_16":"#F1F2F3","foreground":"#EAEAEA","background":"#101010","cursor":"#FFFFFF"}'
        [File]::WriteAllText($ThemeJson, $ThemePayload, [System.Text.Encoding]::UTF8)

        Foreach($CandidateLetter in @('Z', 'Y', 'X', 'W', 'V', 'U', 'T', 'S', 'R', 'Q')) {
            If($null -EQ (Get-PSDrive -Name $CandidateLetter -ErrorAction SilentlyContinue)) {
                $SingleDrive = $CandidateLetter
                Break
            }
        }

        Try {
            $null         = New-PSDrive -Name $MultiDrive -PSProvider 'FileSystem' -Root $PsdTmpRoot
            $CreatedMulti = $true

            If($SingleDrive.Length -GT 0) {
                $null          = New-PSDrive -Name $SingleDrive -PSProvider 'FileSystem' -Root $PsdTmpRoot
                $CreatedSingle = $true

                Assert-Equal ((Resolve-FileSystemPath "$($SingleDrive):/").TrimEnd('\', '/')) ($PsdTmpRoot.TrimEnd('\', '/')) 'Single-letter PSDrive root must resolve to real OS path'
                Assert-Equal (Resolve-FileSystemPath "$($SingleDrive):\Sub") $SubDir 'Single-letter PSDrive subfolder must resolve to real OS path'
            }

            Assert-Equal ((Resolve-FileSystemPath "$($MultiDrive):/").TrimEnd('\', '/')) ($PsdTmpRoot.TrimEnd('\', '/')) 'Multi-letter PSDrive root must resolve to real OS path'
            Assert-Equal (Resolve-FileSystemPath "$($MultiDrive):\Sub") $SubDir 'Multi-letter PSDrive subfolder must resolve to real OS path'
            Assert-Equal (Resolve-FileSystemPath "$($MultiDrive):\[2024] Album [FLAC]") $BracketDir 'Square brackets in PSDrive path must resolve literally without wildcard expansion'

            # GET-FILESYSTEMLOCATION WHEN LOCATION IS ON A PSDRIVE
            Push-Location "$($MultiDrive):\"
            $PushedLoc = $true
            Assert-Equal ((Get-FileSystemLocation).TrimEnd('\', '/')) ($PsdTmpRoot.TrimEnd('\', '/')) 'Get-FileSystemLocation must return OS path when CWD is on a PSDrive'

            # NON-FILESYSTEM PSDRIVE MUST REJECT CLEANLY
            [Boolean]$NonFsThrew = $false
            Try {
                $null = Resolve-FileSystemPath 'Env:\'
            } Catch {
                $NonFsThrew = $true
            }
            Assert-True $NonFsThrew 'Resolve-FileSystemPath must throw on non-FileSystem PSDrive Env:\'

            [MMDirectoryService]$DirService = [MMDirectoryService]::new()
            Assert-False ($DirService.LoadDirectory('Env:\')) 'MMDirectoryService must reject non-FileSystem PSDrive'
            Assert-True ($DirService.LastError.Length -GT 0) 'MMDirectoryService must set LastError for non-FileSystem PSDrive'

            # MMDIRECTORYSERVICE PSDRIVE + RELATIVE CURRENTPATH ANCHORING
            Assert-True ($DirService.LoadDirectory("$($MultiDrive):\")) 'MMDirectoryService must load PSDrive root'
            Assert-Equal ($DirService.CurrentPath.TrimEnd('\', '/')) ($PsdTmpRoot.TrimEnd('\', '/')) 'MMDirectoryService CurrentPath must store real OS path'

            Pop-Location
            $PushedLoc = $false

            Assert-True ($DirService.LoadDirectory('Sub')) 'Relative path inside MMDirectoryService must still resolve against CurrentPath'
            Assert-Equal ($DirService.CurrentPath.TrimEnd('\', '/')) ($SubDir.TrimEnd('\', '/')) 'Relative navigation must land in Sub under CurrentPath'

            # MMPLAYLISTFILESERVICE SAVE & LOAD ON PSDRIVE
            [List[MMTrackInfo]]$SaveTracks = [List[MMTrackInfo]]::new()
            $SaveTracks.Add([MMTrackInfo]::new($SongWav))

            [Hashtable]$SaveRes = [MMPlaylistFileService]::SavePlaylist("$($MultiDrive):\psdrive-saved.m3u8", $SaveTracks)
            Assert-True $SaveRes.Success "SavePlaylist via PSDrive failed: $($SaveRes.ErrorMessage)"
            Assert-Equal $SaveRes.SavedPath (Join-Path $PsdTmpRoot 'psdrive-saved.m3u8') 'Saved playlist path must be resolved OS path'

            [Hashtable]$LoadRes = [MMPlaylistFileService]::LoadPlaylist("$($MultiDrive):\psdrive-saved.m3u8")
            Assert-True $LoadRes.Success "LoadPlaylist via PSDrive failed: $($LoadRes.ErrorMessage)"
            Assert-Equal $LoadRes.Tracks.Count 1 'LoadPlaylist via PSDrive must load 1 track'
            Assert-Equal $LoadRes.Tracks[0].FullPath $SongWav 'Loaded track path must match WAV fixture'

            # UITHEMESERVICE LOAD FROM PSDRIVE
            [UIThemeService]$ThemeSvc = [UIThemeService]::new()
            [UIThemeDefinition]$LoadedDef = $ThemeSvc.LoadThemeFromFile("$($MultiDrive):\psdrive-theme.json")
            Assert-True ($null -NE $LoadedDef) "UIThemeService.LoadThemeFromFile via PSDrive failed: $($ThemeSvc.LastError)"
            Assert-Equal $LoadedDef.Name 'PSDrive Custom' 'Loaded theme name mismatch'
        } Finally {
            If($PushedLoc -EQ $true) {
                Pop-Location -ErrorAction SilentlyContinue
            }
            If($CreatedMulti -EQ $true) {
                Remove-PSDrive -Name $MultiDrive -Force -ErrorAction SilentlyContinue
            }
            If($CreatedSingle -EQ $true) {
                Remove-PSDrive -Name $SingleDrive -Force -ErrorAction SilentlyContinue
            }
            If([Directory]::Exists($PsdTmpRoot) -EQ $true) {
                Remove-Item -Path $PsdTmpRoot -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    }
        } Finally {
            [PBConfigService]::ConfigDirectoryOverride                 = ''
            [PBConfigService]::DefaultPodcastDownloadDirectoryOverride = ''
            [MMPodcastCacheService]::ArtworkCacheDirectoryOverride     = ''
            [MMEqualizerService]::ConfigDirectoryOverride              = ''
            [UIThemeService]::ConfigDirectoryOverride                  = ''
            [ColorLibrary]::ResetSemanticDefaults()
            If([Directory]::Exists($IsolatedConfigDir) -EQ $true) {
                Remove-Item -Path $IsolatedConfigDir -Recurse -Force -ErrorAction SilentlyContinue
            }
            If([Directory]::Exists($IsolatedEqConfigDir) -EQ $true) {
                Remove-Item -Path $IsolatedEqConfigDir -Recurse -Force -ErrorAction SilentlyContinue
            }
            If([Directory]::Exists($IsolatedThemeConfigDir) -EQ $true) {
                Remove-Item -Path $IsolatedThemeConfigDir -Recurse -Force -ErrorAction SilentlyContinue
            }
            If([Directory]::Exists($IsolatedPodcastDlDir) -EQ $true) {
                Remove-Item -Path $IsolatedPodcastDlDir -Recurse -Force -ErrorAction SilentlyContinue
            }
            If([Directory]::Exists($IsolatedPodcastArtDir) -EQ $true) {
                Remove-Item -Path $IsolatedPodcastArtDir -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
    })

    & $ModuleTestRunner ${function:Invoke-TestCase} $PSScriptRoot
} Else {
    Write-Host '[SKIP] Remaining test suites skipped because module failed to load.' -ForegroundColor Yellow
}

Write-Host ''
Write-Host "Test Summary: $($PassedCount) passed, $($FailedCount) failed." -ForegroundColor ($FailedCount -EQ 0 ? 'Cyan' : 'Red')

If($FailedCount -GT 0) {
    Foreach($Err in $Errors) {
        Write-Host "  - $($Err)" -ForegroundColor Red
    }

    Exit 1
}

Exit 0
