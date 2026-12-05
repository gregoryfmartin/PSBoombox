using namespace System
using namespace System.Collections
using namespace System.Collections.Generic
using namespace System.Collections.Specialized
using namespace System.IO
using namespace System.Net.Http
using namespace System.Net.Http.Headers
using namespace System.Text
using namespace System.Threading
using namespace System.Threading.Tasks

Set-StrictMode -Version Latest





###############################################################################
#
# MM PODCAST SERVICE
#
# MANAGES PODCAST SUBSCRIPTIONS, %APPDATA%\PSBOOMBOX\PODCASTS.JSON PERSISTENCE,
# RESUME/PLAYED METADATA, ASYNC RSS/SEARCH/ARTWORK FETCHING, AND STREAMING OR
# FULL DOWNLOAD PLAYBACK LIFECYCLE.
#
###############################################################################

Class MMPodcastService {
    Static [Int]$SchemaVersion           = 1
    Static [String]$PodcastsFileName     = 'podcasts.json'
    Static [String]$UserAgentString      = 'PSBoombox/1.7 (Windows PowerShell)'
    Static [Double]$ProgressSaveInterval = 5.0

    [PBConfigService]$ConfigService
    [MMPodcastCacheService]$CacheService
    [String]$PodcastsFilePath
    [List[MMPodcastFeed]]$Subscriptions
    [Dictionary[String, Hashtable]]$PlaybackProgress
    [HttpClient]$HttpClient
    [String]$LastError

    [Hashtable]$PendingFeedTask
    [Hashtable]$PendingSearchTask
    [List[Hashtable]]$PendingArtworkTasks
    [Hashtable]$PendingStreamTask
    [Object]$ActiveDownloadJob
    [MMPodcastEpisode]$ActiveDownloadEpisode
    [Int]$LastReportedDownloadPct

    [ScriptBlock]$OnSubscriptionUpdated
    [ScriptBlock]$OnSearchCompleted
    [ScriptBlock]$OnSearchFailed
    [ScriptBlock]$OnSubscribeFailed
    [ScriptBlock]$OnArtworkCached
    [ScriptBlock]$OnStreamResolved
    [ScriptBlock]$OnStreamResolveFailed
    [ScriptBlock]$OnDownloadProgress
    [ScriptBlock]$OnDownloadCompleted
    [ScriptBlock]$OnDownloadFailed
    [ScriptBlock]$OnRefreshProgress

    MMPodcastService(
        [PBConfigService]$ConfigService
    ) {
        $this.ConfigService    = $ConfigService
        $this.CacheService     = [MMPodcastCacheService]::new($ConfigService)
        [String]$CfgDir        = ($null -NE $ConfigService) ? $ConfigService.ConfigDirectory : [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
        $this.PodcastsFilePath = [Path]::Combine($CfgDir, [MMPodcastService]::PodcastsFileName)
        $this.Subscriptions    = [List[MMPodcastFeed]]::new()
        $this.PlaybackProgress = [Dictionary[String, Hashtable]]::new([StringComparer]::OrdinalIgnoreCase)
        $this.LastError        = ''

        [HttpClientHandler]$Handler    = [HttpClientHandler]::new()
        $Handler.AllowAutoRedirect     = $true
        $Handler.MaxAutomaticRedirections = 10
        $this.HttpClient               = [HttpClient]::new($Handler)
        $this.HttpClient.Timeout       = [TimeSpan]::FromSeconds(180)
        $null = $this.HttpClient.DefaultRequestHeaders.UserAgent.TryParseAdd([MMPodcastService]::UserAgentString)

        $this.PendingFeedTask         = $null
        $this.PendingSearchTask       = $null
        $this.PendingArtworkTasks     = [List[Hashtable]]::new()
        $this.PendingStreamTask       = $null
        $this.ActiveDownloadJob       = $null
        $this.ActiveDownloadEpisode   = $null
        $this.LastReportedDownloadPct = -1

        $this.OnSubscriptionUpdated = $null
        $this.OnSearchCompleted     = $null
        $this.OnSearchFailed        = $null
        $this.OnSubscribeFailed     = $null
        $this.OnArtworkCached       = $null
        $this.OnStreamResolved      = $null
        $this.OnStreamResolveFailed = $null
        $this.OnDownloadProgress    = $null
        $this.OnDownloadCompleted   = $null
        $this.OnDownloadFailed      = $null
        $this.OnRefreshProgress     = $null
    }

    [MMPodcastFeed]FindFeedById(
        [String]$FeedId
    ) {
        If([String]::IsNullOrWhiteSpace($FeedId) -EQ $true) {
            Return $null
        }

        Foreach($Feed in $this.Subscriptions) {
            If(($null -NE $Feed) -AND ([String]::Equals($Feed.Id, $FeedId, [StringComparison]::OrdinalIgnoreCase) -EQ $true)) {
                Return $Feed
            }
        }

        Return $null
    }

    [MMPodcastFeed]FindFeedByUrl(
        [String]$FeedUrl
    ) {
        If([String]::IsNullOrWhiteSpace($FeedUrl) -EQ $true) {
            Return $null
        }

        [String]$TargetId = [MMPodcastRssParser]::ComputeFeedId($FeedUrl)

        Return $this.FindFeedById($TargetId)
    }

    [MMPodcastEpisode]FindEpisodeByGuid(
        [String]$Guid
    ) {
        If([String]::IsNullOrWhiteSpace($Guid) -EQ $true) {
            Return $null
        }

        Foreach($Feed in $this.Subscriptions) {
            Foreach($Ep in $Feed.Episodes) {
                If([String]::Equals($Ep.Guid, $Guid, [StringComparison]::Ordinal) -EQ $true) {
                    Return $Ep
                }
            }
        }

        Return $null
    }

    [Void]HydrateEpisodeRuntimeFields(
        [MMPodcastEpisode]$Episode
    ) {
        If($null -EQ $Episode) {
            Return
        }

        If($this.PlaybackProgress.ContainsKey($Episode.Guid) -EQ $true) {
            [Hashtable]$Prog      = $this.PlaybackProgress[$Episode.Guid]
            $Episode.PositionMs   = [Math]::Max(0, [Int]$Prog.PositionMs)
            $Episode.Played       = [Boolean]$Prog.Played
            $Episode.CompletedUtc = ($Prog.ContainsKey('CompletedUtc') -EQ $true) ? [String]$Prog.CompletedUtc : ''

            If(($Episode.DurationMs -LE 0) -AND ([Int]$Prog.DurationMs -GT 0)) {
                $Episode.DurationMs = [Int]$Prog.DurationMs
            }
        }

        [String]$ResolvedLocal = $this.CacheService.ResolveLocalDownloadPath($Episode)
        $Episode.LocalFilePath = $ResolvedLocal
    }

    [Void]Load() {
        $this.LastError = ''
        $this.Subscriptions.Clear()
        $this.PlaybackProgress.Clear()

        If([File]::Exists($this.PodcastsFilePath) -EQ $false) {
            Return
        }

        Try {
            [String]$RawJson = [File]::ReadAllText($this.PodcastsFilePath, [Encoding]::UTF8)

            If([String]::IsNullOrWhiteSpace($RawJson) -EQ $true) {
                Return
            }

            [Object]$Parsed = $RawJson | ConvertFrom-Json -ErrorAction Stop

            If($null -EQ $Parsed) {
                Return
            }

            If(($null -NE $Parsed.PSObject.Properties['PlaybackProgress']) -AND ($null -NE $Parsed.PlaybackProgress)) {
                Foreach($Prop in $Parsed.PlaybackProgress.PSObject.Properties) {
                    [String]$Key   = $Prop.Name
                    [Object]$Entry = $Prop.Value

                    If(($null -EQ $Key) -OR ($Key.Length -EQ 0) -OR ($null -EQ $Entry)) {
                        Continue
                    }

                    [Int]$PosMs       = ($null -NE $Entry.PSObject.Properties['PositionMs']) ? [Math]::Max(0, [Int]$Entry.PositionMs) : 0
                    [Int]$DurMs       = ($null -NE $Entry.PSObject.Properties['DurationMs']) ? [Math]::Max(0, [Int]$Entry.DurationMs) : 0
                    [Boolean]$Played  = ($null -NE $Entry.PSObject.Properties['Played']) ? [Boolean]$Entry.Played : $false
                    [String]$FId      = ($null -NE $Entry.PSObject.Properties['FeedId']) ? [String]$Entry.FeedId : ''
                    [String]$UpdUtc   = ($null -NE $Entry.PSObject.Properties['UpdatedUtc']) ? [String]$Entry.UpdatedUtc : ''
                    [String]$CompUtc  = ($null -NE $Entry.PSObject.Properties['CompletedUtc']) ? [String]$Entry.CompletedUtc : ''

                    $this.PlaybackProgress[$Key] = @{
                        FeedId       = $FId
                        PositionMs   = $PosMs
                        DurationMs   = $DurMs
                        Played       = $Played
                        UpdatedUtc   = $UpdUtc
                        CompletedUtc = $CompUtc
                    }
                }
            }

            If(($null -NE $Parsed.PSObject.Properties['Subscriptions']) -AND ($null -NE $Parsed.Subscriptions)) {
                Foreach($RawFeed in $Parsed.Subscriptions) {
                    If(($null -EQ $RawFeed) -OR ($null -EQ $RawFeed.PSObject.Properties['FeedUrl'])) {
                        Continue
                    }

                    [MMPodcastFeed]$Feed   = [MMPodcastFeed]::new()
                    $Feed.FeedUrl          = [String]$RawFeed.FeedUrl
                    $Feed.Id               = ($null -NE $RawFeed.PSObject.Properties['Id'] -AND ([String]$RawFeed.Id).Length -GT 0) ? [String]$RawFeed.Id : [MMPodcastRssParser]::ComputeFeedId($Feed.FeedUrl)
                    $Feed.Title            = ($null -NE $RawFeed.PSObject.Properties['Title']) ? [String]$RawFeed.Title : $Feed.FeedUrl
                    $Feed.Author           = ($null -NE $RawFeed.PSObject.Properties['Author']) ? [String]$RawFeed.Author : ''
                    $Feed.Description      = ($null -NE $RawFeed.PSObject.Properties['Description']) ? [String]$RawFeed.Description : ''
                    $Feed.ArtworkUrl       = ($null -NE $RawFeed.PSObject.Properties['ArtworkUrl']) ? [String]$RawFeed.ArtworkUrl : ''
                    $Feed.ArtworkCacheFile = ($null -NE $RawFeed.PSObject.Properties['ArtworkCacheFile']) ? [String]$RawFeed.ArtworkCacheFile : ''
                    $Feed.ArtworkCachedUtc = ($null -NE $RawFeed.PSObject.Properties['ArtworkCachedUtc']) ? [String]$RawFeed.ArtworkCachedUtc : ''
                    $Feed.LastRefreshedUtc = ($null -NE $RawFeed.PSObject.Properties['LastRefreshedUtc']) ? [String]$RawFeed.LastRefreshedUtc : ''

                    If(($null -NE $RawFeed.PSObject.Properties['Episodes']) -AND ($null -NE $RawFeed.Episodes)) {
                        Foreach($RawEp in $RawFeed.Episodes) {
                            If(($null -EQ $RawEp) -OR ($null -EQ $RawEp.PSObject.Properties['AudioUrl'])) {
                                Continue
                            }

                            [MMPodcastEpisode]$Ep = [MMPodcastEpisode]::new()
                            $Ep.Guid              = ($null -NE $RawEp.PSObject.Properties['Guid']) ? [String]$RawEp.Guid : [String]$RawEp.AudioUrl
                            $Ep.FeedId            = $Feed.Id
                            $Ep.ShowTitle         = $Feed.Title
                            $Ep.Title             = ($null -NE $RawEp.PSObject.Properties['Title']) ? [String]$RawEp.Title : 'Untitled Episode'
                            $Ep.Description       = ($null -NE $RawEp.PSObject.Properties['Description']) ? [String]$RawEp.Description : ''
                            $Ep.AudioUrl          = [String]$RawEp.AudioUrl
                            $Ep.MimeType          = ($null -NE $RawEp.PSObject.Properties['MimeType']) ? [String]$RawEp.MimeType : ''
                            $Ep.ArtworkUrl        = ($null -NE $RawEp.PSObject.Properties['ArtworkUrl']) ? [String]$RawEp.ArtworkUrl : $Feed.ArtworkUrl
                            $Ep.PublishedUtc      = ($null -NE $RawEp.PSObject.Properties['PublishedUtc']) ? [String]$RawEp.PublishedUtc : ''
                            $Ep.DurationMs        = ($null -NE $RawEp.PSObject.Properties['DurationMs']) ? [Math]::Max(0, [Int]$RawEp.DurationMs) : 0
                            $Ep.LocalFilePath     = ($null -NE $RawEp.PSObject.Properties['LocalFilePath']) ? [String]$RawEp.LocalFilePath : ''

                            $this.HydrateEpisodeRuntimeFields($Ep)
                            $Feed.Episodes.Add($Ep)
                        }
                    }

                    $this.Subscriptions.Add($Feed)
                }
            }
        } Catch {
            $this.LastError = "Failed to parse podcasts.json: $($_.Exception.Message)"
            $this.Subscriptions.Clear()
            $this.PlaybackProgress.Clear()
        }
    }

    [Boolean]Save() {
        Try {
            [String]$ParentDir = [Path]::GetDirectoryName($this.PodcastsFilePath)

            If(([String]::IsNullOrWhiteSpace($ParentDir) -EQ $false) -AND ([Directory]::Exists($ParentDir) -EQ $false)) {
                $null = [Directory]::CreateDirectory($ParentDir)
            }

            [List[OrderedDictionary]]$SerializedFeeds = [List[OrderedDictionary]]::new()

            Foreach($Feed in $this.Subscriptions) {
                [List[OrderedDictionary]]$SerializedEps = [List[OrderedDictionary]]::new()

                Foreach($Ep in $Feed.Episodes) {
                    $SerializedEps.Add([Ordered]@{
                        Guid          = $Ep.Guid
                        Title         = $Ep.Title
                        Description   = $Ep.Description
                        AudioUrl      = $Ep.AudioUrl
                        MimeType      = $Ep.MimeType
                        ArtworkUrl    = $Ep.ArtworkUrl
                        PublishedUtc  = $Ep.PublishedUtc
                        DurationMs    = $Ep.DurationMs
                        LocalFilePath = $Ep.LocalFilePath
                    })
                }

                $SerializedFeeds.Add([Ordered]@{
                    Id               = $Feed.Id
                    FeedUrl          = $Feed.FeedUrl
                    Title            = $Feed.Title
                    Author           = $Feed.Author
                    Description      = $Feed.Description
                    ArtworkUrl       = $Feed.ArtworkUrl
                    ArtworkCacheFile = $Feed.ArtworkCacheFile
                    ArtworkCachedUtc = $Feed.ArtworkCachedUtc
                    LastRefreshedUtc = $Feed.LastRefreshedUtc
                    Episodes         = @($SerializedEps)
                })
            }

            [OrderedDictionary]$ProgressMap = [Ordered]@{}

            Foreach($Kv in $this.PlaybackProgress.GetEnumerator()) {
                $ProgressMap[$Kv.Key] = [Ordered]@{
                    FeedId       = $Kv.Value.FeedId
                    PositionMs   = $Kv.Value.PositionMs
                    DurationMs   = $Kv.Value.DurationMs
                    Played       = $Kv.Value.Played
                    UpdatedUtc   = $Kv.Value.UpdatedUtc
                    CompletedUtc = ($Kv.Value.ContainsKey('CompletedUtc') -EQ $true) ? [String]$Kv.Value.CompletedUtc : ''
                }
            }

            [OrderedDictionary]$Payload = [Ordered]@{
                SchemaVersion    = [MMPodcastService]::SchemaVersion
                Subscriptions    = @($SerializedFeeds)
                PlaybackProgress = $ProgressMap
            }

            [String]$JsonText        = $Payload | ConvertTo-Json -Depth 7 -WarningAction SilentlyContinue
            [UTF8Encoding]$Utf8NoBom = [UTF8Encoding]::new($false)
            [String]$TempPath        = "$($this.PodcastsFilePath).tmp"

            [File]::WriteAllText($TempPath, $JsonText, $Utf8NoBom)

            If([File]::Exists($this.PodcastsFilePath) -EQ $true) {
                [File]::Delete($this.PodcastsFilePath)
            }

            [File]::Move($TempPath, $this.PodcastsFilePath)

            Return $true
        } Catch {
            $this.LastError = "Failed to save podcasts.json: $($_.Exception.Message)"

            Return $false
        }
    }

    [Void]UpsertFeed(
        [MMPodcastFeed]$ParsedFeed
    ) {
        If($null -EQ $ParsedFeed) {
            Return
        }

        [MMPodcastFeed]$Existing = $this.FindFeedById($ParsedFeed.Id)

        If($null -NE $Existing) {
            # PRESERVE PREVIOUSLY CACHED ARTWORK FILE IF ARTWORK URL DID NOT CHANGE
            If(([String]::Equals($Existing.ArtworkUrl, $ParsedFeed.ArtworkUrl, [StringComparison]::Ordinal) -EQ $true) -AND ($Existing.ArtworkCacheFile.Length -GT 0)) {
                $ParsedFeed.ArtworkCacheFile = $Existing.ArtworkCacheFile
                $ParsedFeed.ArtworkCachedUtc = $Existing.ArtworkCachedUtc
            }

            # PRESERVE LOCAL DOWNLOAD FILE PATHS BY EPISODE GUID
            [Dictionary[String, String]]$LocalMap = [Dictionary[String, String]]::new([StringComparer]::Ordinal)

            Foreach($OldEp in $Existing.Episodes) {
                If($OldEp.LocalFilePath.Length -GT 0) {
                    $LocalMap[$OldEp.Guid] = $OldEp.LocalFilePath
                }
            }

            Foreach($NewEp in $ParsedFeed.Episodes) {
                If($LocalMap.ContainsKey($NewEp.Guid) -EQ $true) {
                    $NewEp.LocalFilePath = $LocalMap[$NewEp.Guid]
                }

                $this.HydrateEpisodeRuntimeFields($NewEp)
            }

            [Int]$Idx = $this.Subscriptions.IndexOf($Existing)

            If($Idx -GE 0) {
                $this.Subscriptions[$Idx] = $ParsedFeed
            }
        } Else {
            Foreach($NewEp in $ParsedFeed.Episodes) {
                $this.HydrateEpisodeRuntimeFields($NewEp)
            }

            $this.Subscriptions.Add($ParsedFeed)
        }

        $this.PruneUnusedArtwork()
        $null = $this.Save()
    }

    [Void]PruneUnusedArtwork() {
        [HashSet[String]]$Used = [HashSet[String]]::new([StringComparer]::OrdinalIgnoreCase)

        Foreach($Feed in $this.Subscriptions) {
            If($Feed.ArtworkCacheFile.Length -GT 0) {
                $null = $Used.Add($Feed.ArtworkCacheFile)
            }
        }

        $null = $this.CacheService.PruneOrphanedArtwork($Used)
    }

    [Boolean]UnsubscribeFeed(
        [String]$FeedId
    ) {
        [MMPodcastFeed]$Feed = $this.FindFeedById($FeedId)

        If($null -EQ $Feed) {
            Return $false
        }

        $null = $this.Subscriptions.Remove($Feed)
        $this.PruneUnusedArtwork()
        $null = $this.Save()

        Return $true
    }

    [Void]UpdatePlaybackProgress(
        [MMPodcastEpisode]$Episode,
        [Int]$PositionMs,
        [Int]$DurationMs
    ) {
        If(($null -EQ $Episode) -OR ([String]::IsNullOrWhiteSpace($Episode.Guid) -EQ $true)) {
            Return
        }

        [Int]$SafePos        = [Math]::Max(0, $PositionMs)
        [Int]$SafeDur        = ($DurationMs -GT 0) ? $DurationMs : $Episode.DurationMs
        [Boolean]$IsFinished = $Episode.Played

        If($SafeDur -GT 0) {
            If(($SafePos -GE [Int]($SafeDur * 0.95)) -OR (($SafeDur - $SafePos) -LE 15000)) {
                $IsFinished = $true
            }
        }

        [String]$NowUtc = [DateTimeOffset]::UtcNow.ToString('o')

        If($IsFinished -EQ $true) {
            If([String]::IsNullOrWhiteSpace($Episode.CompletedUtc) -EQ $true) {
                $Episode.CompletedUtc = $NowUtc
            }
        } Else {
            $Episode.CompletedUtc = ''
        }

        $Episode.PositionMs = $SafePos
        $Episode.DurationMs = $SafeDur
        $Episode.Played     = $IsFinished

        $this.PlaybackProgress[$Episode.Guid] = @{
            FeedId       = $Episode.FeedId
            PositionMs   = $SafePos
            DurationMs   = $SafeDur
            Played       = $IsFinished
            UpdatedUtc   = $NowUtc
            CompletedUtc = $Episode.CompletedUtc
        }
    }

    [Void]MarkEpisodeCompleted(
        [MMPodcastEpisode]$Episode
    ) {
        If(($null -EQ $Episode) -OR ([String]::IsNullOrWhiteSpace($Episode.Guid) -EQ $true)) {
            Return
        }

        [String]$NowUtc = [DateTimeOffset]::UtcNow.ToString('o')

        If([String]::IsNullOrWhiteSpace($Episode.CompletedUtc) -EQ $true) {
            $Episode.CompletedUtc = $NowUtc
        }

        $Episode.Played = $true

        $this.PlaybackProgress[$Episode.Guid] = @{
            FeedId       = $Episode.FeedId
            PositionMs   = $Episode.PositionMs
            DurationMs   = $Episode.DurationMs
            Played       = $true
            UpdatedUtc   = $NowUtc
            CompletedUtc = $Episode.CompletedUtc
        }

        $null = $this.Save()
    }

    [Boolean]ToggleEpisodePlayed(
        [MMPodcastEpisode]$Episode
    ) {
        If($null -EQ $Episode) {
            Return $false
        }

        [String]$NowUtc = [DateTimeOffset]::UtcNow.ToString('o')
        $Episode.Played = ($Episode.Played -EQ $false)

        If($Episode.Played -EQ $false) {
            $Episode.PositionMs   = 0
            $Episode.CompletedUtc = ''
        } Else {
            $Episode.CompletedUtc = $NowUtc
        }

        $this.PlaybackProgress[$Episode.Guid] = @{
            FeedId       = $Episode.FeedId
            PositionMs   = $Episode.PositionMs
            DurationMs   = $Episode.DurationMs
            Played       = $Episode.Played
            UpdatedUtc   = $NowUtc
            CompletedUtc = $Episode.CompletedUtc
        }

        $null = $this.Save()

        Return $Episode.Played
    }

    [Int]CleanupExpiredCompletedDownloads(
        [String]$ActivePlayingGuid
    ) {
        [Int]$RetentionDays = ($null -NE $this.ConfigService) ? $this.ConfigService.PodcastCompletedRetentionDays : [PBConfigService]::DefaultPodcastRetentionDays

        If($RetentionDays -LE 0) {
            Return 0
        }

        [DateTimeOffset]$CutoffUtc = [DateTimeOffset]::UtcNow.AddDays(-$RetentionDays)
        [String]$DownloadRoot      = $this.CacheService.GetDownloadRoot()
        [Int]$DeletedCount         = 0

        Foreach($Feed in $this.Subscriptions) {
            If($null -EQ $Feed) {
                Continue
            }

            Foreach($Ep in $Feed.Episodes) {
                If(($null -EQ $Ep) -OR ($Ep.Played -EQ $false)) {
                    Continue
                }

                If(([String]::IsNullOrWhiteSpace($ActivePlayingGuid) -EQ $false) -AND ([String]::Equals($Ep.Guid, $ActivePlayingGuid, [StringComparison]::Ordinal) -EQ $true)) {
                    Continue
                }

                [String]$LocalPath = $this.CacheService.ResolveLocalDownloadPath($Ep)

                If($LocalPath.Length -EQ 0) {
                    Continue
                }

                [DateTimeOffset]$CompletedAt = [DateTimeOffset]::MinValue
                [Boolean]$HasCompletedAt     = $false

                If(([String]::IsNullOrWhiteSpace($Ep.CompletedUtc) -EQ $false) -AND ([DateTimeOffset]::TryParse($Ep.CompletedUtc, [Ref]$CompletedAt) -EQ $true)) {
                    $HasCompletedAt = $true
                } Elseif($this.PlaybackProgress.ContainsKey($Ep.Guid) -EQ $true) {
                    [Hashtable]$Prog = $this.PlaybackProgress[$Ep.Guid]

                    If(($Prog.ContainsKey('UpdatedUtc') -EQ $true) -AND ([String]::IsNullOrWhiteSpace([String]$Prog['UpdatedUtc']) -EQ $false)) {
                        If([DateTimeOffset]::TryParse([String]$Prog['UpdatedUtc'], [Ref]$CompletedAt) -EQ $true) {
                            $HasCompletedAt = $true
                        }
                    }
                }

                If($HasCompletedAt -EQ $false) {
                    Try {
                        [DateTime]$WriteUtc = [File]::GetLastWriteTimeUtc($LocalPath)
                        $CompletedAt        = [DateTimeOffset]::new($WriteUtc, [TimeSpan]::Zero)
                        $HasCompletedAt     = $true
                    } Catch {
                        $HasCompletedAt = $false
                    }
                }

                If(($HasCompletedAt -EQ $true) -AND ($CompletedAt -LE $CutoffUtc)) {
                    If($this.CacheService.DeleteDownloadedEpisode($LocalPath) -EQ $true) {
                        $this.CacheService.TryPruneEmptyParentDirectory($LocalPath, $DownloadRoot)
                        $Ep.LocalFilePath = ''
                        $DeletedCount++
                    }
                }
            }
        }

        If($DeletedCount -GT 0) {
            $null = $this.Save()
        }

        Return $DeletedCount
    }

    [List[Hashtable]]GetManagedDownloadsInDirectory(
        [String]$DirectoryPath
    ) {
        [List[Hashtable]]$Matches    = [List[Hashtable]]::new()
        [HashSet[String]]$SeenPaths  = [HashSet[String]]::new([StringComparer]::OrdinalIgnoreCase)

        If([String]::IsNullOrWhiteSpace($DirectoryPath) -EQ $true) {
            Return $Matches
        }

        Foreach($Feed in $this.Subscriptions) {
            If($null -EQ $Feed) {
                Continue
            }

            Foreach($Ep in $Feed.Episodes) {
                If($null -EQ $Ep) {
                    Continue
                }

                [String]$FoundPath = ''

                If(($Ep.LocalFilePath.Length -GT 0) -AND ([MMPodcastCacheService]::IsPathInsideDirectory($Ep.LocalFilePath, $DirectoryPath) -EQ $true) -AND ([File]::Exists($Ep.LocalFilePath) -EQ $true)) {
                    $FoundPath = [Path]::GetFullPath($Ep.LocalFilePath)
                } Else {
                    [String]$Candidate = $this.CacheService.BuildEpisodeDownloadPathUnderRoot($Ep, $DirectoryPath)

                    If([File]::Exists($Candidate) -EQ $true) {
                        $FoundPath = [Path]::GetFullPath($Candidate)
                    }
                }

                If(($FoundPath.Length -GT 0) -AND ($SeenPaths.Add($FoundPath) -EQ $true)) {
                    $Matches.Add(@{
                        Episode    = $Ep
                        SourcePath = $FoundPath
                    })
                }
            }
        }

        Return $Matches
    }

    [Hashtable]RelocateManagedDownloads(
        [String]$OldDirectory,
        [String]$NewDirectory
    ) {
        [List[Hashtable]]$Targets = $this.GetManagedDownloadsInDirectory($OldDirectory)
        [Int]$MovedCount          = 0
        [Int]$FailedCount         = 0

        Foreach($Entry in $Targets) {
            [MMPodcastEpisode]$Ep = $Entry.Episode
            [String]$SrcPath      = [String]$Entry.SourcePath
            [String]$DestPath     = $this.CacheService.BuildEpisodeDownloadPathUnderRoot($Ep, $NewDirectory)

            If($this.CacheService.MoveManagedEpisodeFile($SrcPath, $DestPath, $OldDirectory) -EQ $true) {
                $Ep.LocalFilePath = $DestPath
                $MovedCount++
            } Else {
                $FailedCount++
            }
        }

        $null = $this.Save()

        Return @{
            MovedCount  = $MovedCount
            FailedCount = $FailedCount
        }
    }

    [Boolean]SortSubscriptionsAscending() {
        If($this.Subscriptions.Count -EQ 0) {
            Return $false
        }

        [Comparison[MMPodcastFeed]]$Comparator = {
            Param(
                [MMPodcastFeed]$LeftFeed,
                [MMPodcastFeed]$RightFeed
            )

            [String]$LeftTitle  = (($null -NE $LeftFeed) -AND ($null -NE $LeftFeed.Title)) ? $LeftFeed.Title : ''
            [String]$RightTitle = (($null -NE $RightFeed) -AND ($null -NE $RightFeed.Title)) ? $RightFeed.Title : ''
            [Int]$TitleCmp      = [String]::Compare($LeftTitle, $RightTitle, [StringComparison]::OrdinalIgnoreCase)

            If($TitleCmp -NE 0) {
                Return $TitleCmp
            }

            [String]$LeftId  = (($null -NE $LeftFeed) -AND ($null -NE $LeftFeed.Id)) ? $LeftFeed.Id : ''
            [String]$RightId = (($null -NE $RightFeed) -AND ($null -NE $RightFeed.Id)) ? $RightFeed.Id : ''

            Return [String]::Compare($LeftId, $RightId, [StringComparison]::OrdinalIgnoreCase)
        }

        $this.Subscriptions.Sort($Comparator)

        $null = $this.Save()

        Return $true
    }

    [Int]DetachManagedDownloadsInDirectory(
        [String]$OldDirectory
    ) {
        [Int]$DetachedCount = 0

        Foreach($Feed in $this.Subscriptions) {
            If($null -EQ $Feed) {
                Continue
            }

            Foreach($Ep in $Feed.Episodes) {
                If($null -EQ $Ep) {
                    Continue
                }

                [Boolean]$WasManagedInOld = $false

                If(($Ep.LocalFilePath.Length -GT 0) -AND ([MMPodcastCacheService]::IsPathInsideDirectory($Ep.LocalFilePath, $OldDirectory) -EQ $true)) {
                    $WasManagedInOld = $true
                } Elseif($Ep.LocalFilePath.Length -EQ 0) {
                    [String]$OldConventional = $this.CacheService.BuildEpisodeDownloadPathUnderRoot($Ep, $OldDirectory)

                    If([File]::Exists($OldConventional) -EQ $true) {
                        $WasManagedInOld = $true
                    }
                }

                If($WasManagedInOld -EQ $true) {
                    $Ep.LocalFilePath = ''
                    $DetachedCount++
                }

                $this.HydrateEpisodeRuntimeFields($Ep)
            }
        }

        $null = $this.Save()

        Return $DetachedCount
    }

    [String]GetCachedArtworkPathForEpisode(
        [MMPodcastEpisode]$Episode
    ) {
        If($null -EQ $Episode) {
            Return ''
        }

        [MMPodcastFeed]$Feed = $this.FindFeedById($Episode.FeedId)

        If($null -EQ $Feed) {
            Return ''
        }

        Return $this.CacheService.GetValidCachedArtworkPath(
            $Feed.ArtworkUrl,
            $Feed.ArtworkCacheFile,
            $Feed.ArtworkCachedUtc,
            [MMPodcastCacheService]::ArtworkMaxAgeDays
        )
    }

    [Void]StartSubscribeOrRefreshFeedAsync(
        [String]$FeedUrl,
        [Boolean]$IsRefresh
    ) {
        If([String]::IsNullOrWhiteSpace($FeedUrl) -EQ $true) {
            Return
        }

        [String]$CleanUrl = $FeedUrl.Trim()

        If($null -NE $this.PendingFeedTask) {
            Try {
                $this.PendingFeedTask.Cts.Cancel()
            } Catch {
                # IGNORE CANCEL RACE
            }
        }

        [CancellationTokenSource]$Cts = [CancellationTokenSource]::new()
        $Cts.CancelAfter([TimeSpan]::FromSeconds(25))

        [Task[String]]$Task = $this.HttpClient.GetStringAsync($CleanUrl, $Cts.Token)

        $this.PendingFeedTask = @{
            Url       = $CleanUrl
            IsRefresh = $IsRefresh
            Cts       = $Cts
            Task      = $Task
            QueueUrls = $null
            QueueIdx  = 0
            SuccessCount = 0
            FailCount = 0
        }
    }

    [Void]StartRefreshAllAsync() {
        If($this.Subscriptions.Count -EQ 0) {
            Return
        }

        [List[String]]$Urls = [List[String]]::new()

        Foreach($Feed in $this.Subscriptions) {
            If($Feed.FeedUrl.Length -GT 0) {
                $Urls.Add($Feed.FeedUrl)
            }
        }

        If($Urls.Count -EQ 0) {
            Return
        }

        $this.StartSubscribeOrRefreshFeedAsync($Urls[0], $true)

        If($Urls.Count -GT 1) {
            $this.PendingFeedTask.QueueUrls = $Urls
            $this.PendingFeedTask.QueueIdx  = 0
        }
    }

    [Void]StartSearchAsync(
        [String]$Query
    ) {
        If([String]::IsNullOrWhiteSpace($Query) -EQ $true) {
            Return
        }

        If($null -NE $this.PendingSearchTask) {
            Try {
                $this.PendingSearchTask.Cts.Cancel()
            } Catch {
                # IGNORE CANCEL RACE
            }
        }

        [String]$Encoded              = [Uri]::EscapeDataString($Query.Trim())
        [String]$SearchUrl            = "https://itunes.apple.com/search?media=podcast&limit=20&term=$($Encoded)"
        [CancellationTokenSource]$Cts = [CancellationTokenSource]::new()
        $Cts.CancelAfter([TimeSpan]::FromSeconds(15))
        [Task[String]]$Task = $this.HttpClient.GetStringAsync($SearchUrl, $Cts.Token)

        $this.PendingSearchTask = @{
            Query = $Query.Trim()
            Cts   = $Cts
            Task  = $Task
        }
    }

    [Void]StartFetchArtworkAsync(
        [String]$FeedId,
        [String]$ArtworkUrl,
        [Boolean]$ForceRefresh
    ) {
        If(([String]::IsNullOrWhiteSpace($FeedId) -EQ $true) -OR ([String]::IsNullOrWhiteSpace($ArtworkUrl) -EQ $true)) {
            Return
        }

        [MMPodcastFeed]$Feed = $this.FindFeedById($FeedId)

        If(($null -NE $Feed) -AND ($ForceRefresh -EQ $false)) {
            [String]$HitPath = $this.CacheService.GetValidCachedArtworkPath(
                $ArtworkUrl,
                $Feed.ArtworkCacheFile,
                $Feed.ArtworkCachedUtc,
                [MMPodcastCacheService]::ArtworkMaxAgeDays
            )

            If($HitPath.Length -GT 0) {
                If($null -NE $this.OnArtworkCached) {
                    $this.OnArtworkCached.Invoke($Feed, $HitPath)
                }

                Return
            }
        }

        Foreach($ExistingTask in $this.PendingArtworkTasks) {
            If($ExistingTask.FeedId -EQ $FeedId) {
                Return
            }
        }

        [CancellationTokenSource]$Cts = [CancellationTokenSource]::new()
        $Cts.CancelAfter([TimeSpan]::FromSeconds(20))
        [Task[HttpResponseMessage]]$Task = $this.HttpClient.GetAsync($ArtworkUrl.Trim(), $Cts.Token)

        $this.PendingArtworkTasks.Add(@{
            FeedId     = $FeedId
            ArtworkUrl = $ArtworkUrl.Trim()
            Cts        = $Cts
            Task       = $Task
        })
    }

    [Void]StartResolveStreamAsync(
        [MMPodcastEpisode]$Episode
    ) {
        If(($null -EQ $Episode) -OR ([String]::IsNullOrWhiteSpace($Episode.AudioUrl) -EQ $true)) {
            Return
        }

        If($null -NE $this.PendingStreamTask) {
            Try {
                $this.PendingStreamTask.Cts.Cancel()
            } Catch {
                # IGNORE CANCEL RACE
            }
        }

        [CancellationTokenSource]$Cts  = [CancellationTokenSource]::new()
        $Cts.CancelAfter([TimeSpan]::FromSeconds(15))
        [HttpRequestMessage]$Req      = [HttpRequestMessage]::new([HttpMethod]::Get, $Episode.AudioUrl)
        $Req.Headers.Range            = [RangeHeaderValue]::new(0, 0)
        [Task[HttpResponseMessage]]$Task = $this.HttpClient.SendAsync($Req, [HttpCompletionOption]::ResponseHeadersRead, $Cts.Token)

        $this.PendingStreamTask = @{
            Episode = $Episode
            Cts     = $Cts
            Task    = $Task
        }
    }

    [Boolean]HasActiveDownload() {
        Return (($null -NE $this.ActiveDownloadJob) -AND ($this.ActiveDownloadJob.IsCompleted -EQ $false))
    }

    [Void]CancelActiveDownload() {
        If($null -NE $this.ActiveDownloadJob) {
            Try {
                $this.ActiveDownloadJob.Cancel()
            } Catch {
                # IGNORE CANCEL ERRORS
            }
        }
    }

    [Void]StartDownloadEpisodeAsync(
        [MMPodcastEpisode]$Episode
    ) {
        If(($null -EQ $Episode) -OR ([String]::IsNullOrWhiteSpace($Episode.AudioUrl) -EQ $true)) {
            Return
        }

        If($this.HasActiveDownload() -EQ $true) {
            $this.CancelActiveDownload()
        }

        [String]$DestPath             = $this.CacheService.BuildEpisodeDownloadPath($Episode)
        [CancellationTokenSource]$Cts = [CancellationTokenSource]::new()
        $this.ActiveDownloadEpisode   = $Episode
        $this.LastReportedDownloadPct = -1
        $this.ActiveDownloadJob       = [MMEqualizerEngineNative]::StartHttpDownload($this.HttpClient, $Episode.AudioUrl, $DestPath, $Cts)
    }

    [Void]PollAsyncOperations() {
        # 1. POLL FEED SUBSCRIBE / REFRESH
        If($null -NE $this.PendingFeedTask) {
            [Hashtable]$FeedOp = $this.PendingFeedTask
            [Task[String]]$T   = $FeedOp.Task

            If($T.IsCompleted -EQ $true) {
                $this.PendingFeedTask = $null
                [Boolean]$WasRefresh  = [Boolean]$FeedOp.IsRefresh
                [List[String]]$Queue  = $FeedOp.QueueUrls
                [Int]$QIdx            = [Int]$FeedOp.QueueIdx
                [Int]$OkCount         = [Int]$FeedOp.SuccessCount
                [Int]$ErrCount        = [Int]$FeedOp.FailCount

                Try {
                    If($T.IsFaulted -EQ $true) {
                        [String]$ErrMsg = $T.Exception.GetBaseException().Message
                        $this.LastError = "Failed to fetch feed: $($ErrMsg)"
                        $ErrCount++

                        If(($null -EQ $Queue) -AND ($null -NE $this.OnSubscribeFailed)) {
                            $this.OnSubscribeFailed.Invoke($this.LastError, $WasRefresh)
                        }
                    } Elseif($T.IsCanceled -EQ $false) {
                        [String]$XmlStr      = $T.GetAwaiter().GetResult()
                        [Hashtable]$Parsed   = [MMPodcastRssParser]::ParseFeedXml($XmlStr, [String]$FeedOp.Url)

                        If($Parsed.Success -EQ $true) {
                            $this.UpsertFeed($Parsed.Feed)
                            $OkCount++

                            If($Parsed.Feed.ArtworkUrl.Length -GT 0) {
                                $this.StartFetchArtworkAsync($Parsed.Feed.Id, $Parsed.Feed.ArtworkUrl, $false)
                            }

                            If($null -NE $this.OnSubscriptionUpdated) {
                                $this.OnSubscriptionUpdated.Invoke($Parsed, $WasRefresh)
                            }
                        } Else {
                            $this.LastError = [String]$Parsed.ErrorMessage
                            $ErrCount++

                            If(($null -EQ $Queue) -AND ($null -NE $this.OnSubscribeFailed)) {
                                $this.OnSubscribeFailed.Invoke($this.LastError, $WasRefresh)
                            }
                        }
                    }
                } Finally {
                    If($null -NE $FeedOp.Cts) {
                        $FeedOp.Cts.Dispose()
                    }
                }

                If(($null -NE $Queue) -AND (($QIdx + 1) -LT $Queue.Count)) {
                    [Int]$NextIdx = $QIdx + 1
                    $this.StartSubscribeOrRefreshFeedAsync($Queue[$NextIdx], $true)
                    $this.PendingFeedTask.QueueUrls    = $Queue
                    $this.PendingFeedTask.QueueIdx     = $NextIdx
                    $this.PendingFeedTask.SuccessCount = $OkCount
                    $this.PendingFeedTask.FailCount    = $ErrCount
                } Elseif(($null -NE $Queue) -AND ($null -NE $this.OnRefreshProgress)) {
                    $this.OnRefreshProgress.Invoke($OkCount, $ErrCount)
                }
            }
        }

        # 2. POLL ITUNES SEARCH
        If($null -NE $this.PendingSearchTask) {
            [Hashtable]$SearchOp = $this.PendingSearchTask
            [Task[String]]$T     = $SearchOp.Task

            If($T.IsCompleted -EQ $true) {
                $this.PendingSearchTask = $null

                Try {
                    If($T.IsFaulted -EQ $true) {
                        [String]$ErrMsg = $T.Exception.GetBaseException().Message
                        $this.LastError = "Search failed: $($ErrMsg)"

                        If($null -NE $this.OnSearchFailed) {
                            $this.OnSearchFailed.Invoke($this.LastError)
                        }
                    } Elseif($T.IsCanceled -EQ $false) {
                        [String]$JsonRaw                       = $T.GetAwaiter().GetResult()
                        [Object]$JsonObj                       = $JsonRaw | ConvertFrom-Json -ErrorAction Stop
                        [List[MMPodcastSearchResult]]$OutItems = [List[MMPodcastSearchResult]]::new()

                        If(($null -NE $JsonObj) -AND ($null -NE $JsonObj.PSObject.Properties['results']) -AND ($null -NE $JsonObj.results)) {
                            Foreach($Row in $JsonObj.results) {
                                If(($null -EQ $Row) -OR ($null -EQ $Row.PSObject.Properties['feedUrl'])) {
                                    Continue
                                }

                                [String]$FeedUrlVal = [String]$Row.feedUrl

                                If([String]::IsNullOrWhiteSpace($FeedUrlVal) -EQ $true) {
                                    Continue
                                }

                                [MMPodcastSearchResult]$Res = [MMPodcastSearchResult]::new()
                                $Res.FeedUrl               = $FeedUrlVal.Trim()
                                $Res.Title                 = ($null -NE $Row.PSObject.Properties['collectionName']) ? [String]$Row.collectionName : $Res.FeedUrl
                                $Res.Author                = ($null -NE $Row.PSObject.Properties['artistName']) ? [String]$Row.artistName : ''
                                $Res.ArtworkUrl            = ($null -NE $Row.PSObject.Properties['artworkUrl600']) ? [String]$Row.artworkUrl600 : (($null -NE $Row.PSObject.Properties['artworkUrl100']) ? [String]$Row.artworkUrl100 : '')
                                $Res.EpisodeCount          = ($null -NE $Row.PSObject.Properties['trackCount']) ? [Int]$Row.trackCount : 0
                                $Res.PrimaryGenre          = ($null -NE $Row.PSObject.Properties['primaryGenreName']) ? [String]$Row.primaryGenreName : ''

                                $OutItems.Add($Res)
                            }
                        }

                        If($null -NE $this.OnSearchCompleted) {
                            $this.OnSearchCompleted.Invoke($OutItems, [String]$SearchOp.Query)
                        }
                    }
                } Catch {
                    $this.LastError = "Failed to parse search response: $($_.Exception.Message)"

                    If($null -NE $this.OnSearchFailed) {
                        $this.OnSearchFailed.Invoke($this.LastError)
                    }
                } Finally {
                    If($null -NE $SearchOp.Cts) {
                        $SearchOp.Cts.Dispose()
                    }
                }
            }
        }

        # 3. POLL ARTWORK CACHE DOWNLOADS
        If($this.PendingArtworkTasks.Count -GT 0) {
            For([Int]$Idx = ($this.PendingArtworkTasks.Count - 1); $Idx -GE 0; $Idx--) {
                [Hashtable]$ArtOp             = $this.PendingArtworkTasks[$Idx]
                [Task[HttpResponseMessage]]$T = $ArtOp.Task

                If($T.IsCompleted -EQ $false) {
                    Continue
                }

                $this.PendingArtworkTasks.RemoveAt($Idx)

                Try {
                    If(($T.IsFaulted -EQ $false) -AND ($T.IsCanceled -EQ $false)) {
                        [HttpResponseMessage]$Resp = $T.GetAwaiter().GetResult()

                        Try {
                            If($Resp.IsSuccessStatusCode -EQ $true) {
                                [String]$ContentType = ($null -NE $Resp.Content.Headers.ContentType) ? $Resp.Content.Headers.ContentType.MediaType : ''
                                [Byte[]]$Bytes       = $Resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
                                [Hashtable]$Saved    = $this.CacheService.SaveArtworkBytes([String]$ArtOp.ArtworkUrl, $Bytes, $ContentType)

                                If($Saved.Success -EQ $true) {
                                    [MMPodcastFeed]$TargetFeed = $this.FindFeedById([String]$ArtOp.FeedId)

                                    If($null -NE $TargetFeed) {
                                        $TargetFeed.ArtworkCacheFile = [String]$Saved.FileName
                                        $TargetFeed.ArtworkCachedUtc = [String]$Saved.CachedUtc
                                        $null = $this.Save()

                                        If($null -NE $this.OnArtworkCached) {
                                            $this.OnArtworkCached.Invoke($TargetFeed, [String]$Saved.FullPath)
                                        }
                                    }
                                }
                            }
                        } Finally {
                            $Resp.Dispose()
                        }
                    }
                } Catch {
                    # ARTWORK DOWNLOAD FAILURE IS NON-FATAL
                } Finally {
                    If($null -NE $ArtOp.Cts) {
                        $ArtOp.Cts.Dispose()
                    }
                }
            }
        }

        # 4. POLL STREAM REDIRECT RESOLUTION
        If($null -NE $this.PendingStreamTask) {
            [Hashtable]$StreamOp          = $this.PendingStreamTask
            [Task[HttpResponseMessage]]$T = $StreamOp.Task

            If($T.IsCompleted -EQ $true) {
                $this.PendingStreamTask  = $null
                [MMPodcastEpisode]$Ep    = $StreamOp.Episode

                Try {
                    If($T.IsFaulted -EQ $true) {
                        If($null -NE $this.OnStreamResolveFailed) {
                            $this.OnStreamResolveFailed.Invoke($Ep, $T.Exception.GetBaseException().Message)
                        }
                    } Elseif($T.IsCanceled -EQ $false) {
                        [HttpResponseMessage]$Resp = $T.GetAwaiter().GetResult()

                        Try {
                            [String]$FinalUrl = (($null -NE $Resp.RequestMessage) -AND ($null -NE $Resp.RequestMessage.RequestUri)) ? $Resp.RequestMessage.RequestUri.AbsoluteUri : $Ep.AudioUrl

                            If($null -NE $this.OnStreamResolved) {
                                $this.OnStreamResolved.Invoke($Ep, $FinalUrl)
                            }
                        } Finally {
                            $Resp.Dispose()
                        }
                    }
                } Finally {
                    If($null -NE $StreamOp.Cts) {
                        $StreamOp.Cts.Dispose()
                    }
                }
            }
        }

        # 5. POLL FULL EPISODE DOWNLOAD JOB
        If($null -NE $this.ActiveDownloadJob) {
            If($this.ActiveDownloadJob.IsCompleted -EQ $true) {
                [Object]$FinishedJob        = $this.ActiveDownloadJob
                [MMPodcastEpisode]$DoneEp   = $this.ActiveDownloadEpisode
                $this.ActiveDownloadJob     = $null
                $this.ActiveDownloadEpisode = $null
                $this.LastReportedDownloadPct = -1

                If(($FinishedJob.IsSucceeded -EQ $true) -AND ($null -NE $DoneEp)) {
                    $DoneEp.LocalFilePath = [String]$FinishedJob.DestinationPath
                    $null = $this.Save()

                    If($null -NE $this.OnDownloadCompleted) {
                        $this.OnDownloadCompleted.Invoke($DoneEp)
                    }
                } Elseif($FinishedJob.IsCanceled -EQ $false) {
                    $this.LastError = [String]$FinishedJob.ErrorMessage

                    If($null -NE $this.OnDownloadFailed) {
                        $this.OnDownloadFailed.Invoke($DoneEp, $this.LastError)
                    }
                }
            } Else {
                [Int]$Pct = [Int]$this.ActiveDownloadJob.PercentComplete

                If($Pct -NE $this.LastReportedDownloadPct) {
                    $this.LastReportedDownloadPct = $Pct

                    If($null -NE $this.OnDownloadProgress) {
                        $this.OnDownloadProgress.Invoke($this.ActiveDownloadEpisode, $Pct, [Int64]$this.ActiveDownloadJob.BytesReceived, [Int64]$this.ActiveDownloadJob.TotalBytes)
                    }
                }
            }
        }
    }

    [Void]Cleanup() {
        $this.CancelActiveDownload()

        If($null -NE $this.PendingFeedTask) {
            Try { $this.PendingFeedTask.Cts.Cancel() } Catch {}
        }

        If($null -NE $this.PendingSearchTask) {
            Try { $this.PendingSearchTask.Cts.Cancel() } Catch {}
        }

        If($null -NE $this.PendingStreamTask) {
            Try { $this.PendingStreamTask.Cts.Cancel() } Catch {}
        }

        Foreach($ArtOp in $this.PendingArtworkTasks) {
            Try { $ArtOp.Cts.Cancel() } Catch {}
        }

        $null = $this.Save()

        If($null -NE $this.HttpClient) {
            $this.HttpClient.Dispose()
            $this.HttpClient = $null
        }
    }
}
