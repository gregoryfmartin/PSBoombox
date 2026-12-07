using namespace System
using namespace System.Collections.Generic
using namespace System.IO
using namespace System.Security.Cryptography
using namespace System.Text
using namespace System.Text.RegularExpressions

Set-StrictMode -Version Latest





###############################################################################
#
# MM PODCAST CACHE SERVICE
#
# MANAGES PERSISTENT ALBUM ARTWORK CACHING UNDER
# %APPDATA%\PSBOOMBOX\PODCASTS\ALBUMARTWORKCACHE AND USER-CONFIGURED EPISODE
# DOWNLOAD FILE PATHS UNDER THE GLOBAL PODCAST DOWNLOAD DIRECTORY.
#
###############################################################################

Class MMPodcastCacheService {
    Static [String]$ArtworkCacheDirectoryOverride = ''
    Static [Int]$ArtworkMaxAgeDays                = 7

    [PBConfigService]$ConfigService
    [String]$ArtworkCacheDirectory

    MMPodcastCacheService(
        [PBConfigService]$ConfigService
    ) {
        $this.ConfigService = $ConfigService

        [String]$Override = [MMPodcastCacheService]::ArtworkCacheDirectoryOverride

        If(($null -NE $Override) -AND ($Override.Trim().Length -GT 0)) {
            $this.ArtworkCacheDirectory = [Path]::GetFullPath($Override.Trim())
        } Else {
            [String]$BaseDir            = ($null -NE $ConfigService) ? $ConfigService.ConfigDirectory : [Environment]::GetFolderPath([Environment+SpecialFolder]::ApplicationData)
            $this.ArtworkCacheDirectory = [Path]::GetFullPath([Path]::Combine($BaseDir, 'Podcasts', 'AlbumArtworkCache'))
        }
    }

    Static [String]ComputeUrlHash(
        [String]$Url
    ) {
        [String]$Clean     = ($null -NE $Url) ? $Url.Trim() : ''
        [Byte[]]$HashBytes = [SHA256]::HashData([Encoding]::UTF8.GetBytes($Clean))

        Return [Convert]::ToHexString($HashBytes).ToLowerInvariant().Substring(0, 16)
    }

    Static [String]SanitizePathSegment(
        [String]$RawName,
        [String]$FallbackName
    ) {
        [String]$Candidate = ($null -NE $RawName) ? $RawName.Trim() : ''

        If($Candidate.Length -GT 0) {
            [Char[]]$InvalidChars  = [Path]::GetInvalidFileNameChars()
            [Char[]]$PortableChars = [Char[]]@('\', '/', ':', '*', '?', '"', '<', '>', '|')

            Foreach($BadChar in $InvalidChars) {
                $Candidate = $Candidate.Replace($BadChar, '_')
            }

            Foreach($PortableBadChar in $PortableChars) {
                $Candidate = $Candidate.Replace($PortableBadChar, '_')
            }

            $Candidate = [Regex]::Replace($Candidate, '\s+', ' ').Trim().Trim('.')
        }

        If($Candidate.Length -EQ 0) {
            $Candidate = $FallbackName
        }

        If($Candidate.Length -GT 80) {
            $Candidate = $Candidate.Substring(0, 80).Trim().Trim('.')
        }

        Return $Candidate
    }

    [Void]EnsureArtworkDirectory() {
        If([Directory]::Exists($this.ArtworkCacheDirectory) -EQ $false) {
            $null = [Directory]::CreateDirectory($this.ArtworkCacheDirectory)
        }
    }

    [String]InferArtworkExtension(
        [String]$ArtworkUrl,
        [String]$ContentType
    ) {
        [String]$Mime = ($null -NE $ContentType) ? $ContentType.Trim().ToLowerInvariant() : ''

        If($Mime.Contains('png') -EQ $true) {
            Return '.png'
        }

        If(($Mime.Contains('jpeg') -EQ $true) -OR ($Mime.Contains('jpg') -EQ $true)) {
            Return '.jpg'
        }

        If($Mime.Contains('webp') -EQ $true) {
            Return '.webp'
        }

        If($Mime.Contains('gif') -EQ $true) {
            Return '.gif'
        }

        Try {
            [Uri]$Parsed = $null

            If([Uri]::TryCreate($ArtworkUrl, [UriKind]::Absolute, [Ref]$Parsed) -EQ $true) {
                [String]$Ext = [Path]::GetExtension($Parsed.AbsolutePath).ToLowerInvariant()

                If($Ext -IN @('.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp')) {
                    Return ($Ext -EQ '.jpeg') ? '.jpg' : $Ext
                }
            }
        } Catch {
            # FALL BACK TO .IMG
        }

        Return '.img'
    }

    [String]GetValidCachedArtworkPath(
        [String]$ArtworkUrl,
        [String]$StoredFileName,
        [String]$CachedUtc,
        [Int]$MaxAgeDays
    ) {
        If(([String]::IsNullOrWhiteSpace($StoredFileName) -EQ $true) -OR ([String]::IsNullOrWhiteSpace($ArtworkUrl) -EQ $true)) {
            Return ''
        }

        [String]$CandidatePath = [Path]::Combine($this.ArtworkCacheDirectory, $StoredFileName)

        If([File]::Exists($CandidatePath) -EQ $false) {
            Return ''
        }

        Try {
            [FileInfo]$Info = [FileInfo]::new($CandidatePath)

            If($Info.Length -LE 0) {
                Return ''
            }
        } Catch {
            Return ''
        }

        If($MaxAgeDays -GT 0) {
            [DateTimeOffset]$ParsedCached = [DateTimeOffset]::MinValue

            If(([String]::IsNullOrWhiteSpace($CachedUtc) -EQ $true) -OR ([DateTimeOffset]::TryParse($CachedUtc, [Ref]$ParsedCached) -EQ $false)) {
                Return ''
            }

            If(([DateTimeOffset]::UtcNow - $ParsedCached).TotalDays -GT $MaxAgeDays) {
                Return ''
            }
        }

        Return $CandidatePath
    }

    [Hashtable]SaveArtworkBytes(
        [String]$ArtworkUrl,
        [Byte[]]$Bytes,
        [String]$ContentType
    ) {
        If(($null -EQ $Bytes) -OR ($Bytes.Length -EQ 0)) {
            Return @{
                Success  = $false
                FileName = ''
                FullPath = ''
                CachedUtc = ''
            }
        }

        $this.EnsureArtworkDirectory()

        [String]$Hash     = [MMPodcastCacheService]::ComputeUrlHash($ArtworkUrl)
        [String]$Ext      = $this.InferArtworkExtension($ArtworkUrl, $ContentType)
        [String]$FileName = "$($Hash)$($Ext)"
        [String]$FullPath = [Path]::Combine($this.ArtworkCacheDirectory, $FileName)
        [String]$TempPath = "$($FullPath).tmp"

        [File]::WriteAllBytes($TempPath, $Bytes)

        If([File]::Exists($FullPath) -EQ $true) {
            [File]::Delete($FullPath)
        }

        [File]::Move($TempPath, $FullPath)

        Return @{
            Success   = $true
            FileName  = $FileName
            FullPath  = $FullPath
            CachedUtc = [DateTimeOffset]::UtcNow.ToString('o')
        }
    }

    [String]GetArtworkSidecarPath(
        [String]$RawArtworkPath,
        [String]$Protocol,
        [Int]$CellCols,
        [Int]$CellRows
    ) {
        If(([String]::IsNullOrWhiteSpace($RawArtworkPath) -EQ $true) -OR ([String]::IsNullOrWhiteSpace($Protocol) -EQ $true) -OR ($CellCols -LE 0) -OR ($CellRows -LE 0)) {
            Return ''
        }

        [String]$CacheDir = [Path]::GetDirectoryName($RawArtworkPath)
        [String]$Leaf     = [Path]::GetFileName($RawArtworkPath)

        If(([String]::IsNullOrWhiteSpace($CacheDir) -EQ $true) -OR ([String]::IsNullOrWhiteSpace($Leaf) -EQ $true)) {
            Return ''
        }

        [Int]$DotIdx  = $Leaf.IndexOf('.')
        [String]$Stem = ($DotIdx -GT 0) ? $Leaf.Substring(0, $DotIdx) : $Leaf

        Return [Path]::Combine($CacheDir, "$($Stem).$($Protocol).$($CellCols)x$($CellRows).txt")
    }

    [String]ReadArtworkSidecar(
        [String]$RawArtworkPath,
        [String]$Protocol,
        [Int]$CellCols,
        [Int]$CellRows
    ) {
        [String]$SidecarPath = $this.GetArtworkSidecarPath($RawArtworkPath, $Protocol, $CellCols, $CellRows)

        If(($SidecarPath.Length -EQ 0) -OR ([File]::Exists($SidecarPath) -EQ $false)) {
            Return ''
        }

        Try {
            [String]$Content = [File]::ReadAllText($SidecarPath, [Encoding]::UTF8)

            If($null -EQ $Content) {
                Return ''
            }

            Return $Content
        } Catch {
            Return ''
        }
    }

    [Boolean]SaveArtworkSidecar(
        [String]$RawArtworkPath,
        [String]$Protocol,
        [Int]$CellCols,
        [Int]$CellRows,
        [String]$Sequence
    ) {
        If([String]::IsNullOrEmpty($Sequence) -EQ $true) {
            Return $false
        }

        [String]$SidecarPath = $this.GetArtworkSidecarPath($RawArtworkPath, $Protocol, $CellCols, $CellRows)

        If($SidecarPath.Length -EQ 0) {
            Return $false
        }

        Try {
            [String]$CacheDir = [Path]::GetDirectoryName($SidecarPath)

            If([Directory]::Exists($CacheDir) -EQ $false) {
                [Void][Directory]::CreateDirectory($CacheDir)
            }

            [String]$TempPath = "$($SidecarPath).tmp"
            [File]::WriteAllText($TempPath, $Sequence, [Encoding]::UTF8)

            If([File]::Exists($SidecarPath) -EQ $true) {
                [File]::Delete($SidecarPath)
            }

            [File]::Move($TempPath, $SidecarPath)

            Return $true
        } Catch {
            Return $false
        }
    }

    [Int]PruneOrphanedArtwork(
        [HashSet[String]]$ReferencedFileNames
    ) {
        If([Directory]::Exists($this.ArtworkCacheDirectory) -EQ $false) {
            Return 0
        }

        [HashSet[String]]$ReferencedStems = [HashSet[String]]::new([StringComparer]::OrdinalIgnoreCase)

        If($null -NE $ReferencedFileNames) {
            Foreach($RefName in $ReferencedFileNames) {
                If([String]::IsNullOrWhiteSpace($RefName) -EQ $false) {
                    [Int]$RefDot = $RefName.IndexOf('.')
                    [String]$RefStem = ($RefDot -GT 0) ? $RefName.Substring(0, $RefDot) : $RefName
                    [Void]$ReferencedStems.Add($RefStem)
                }
            }
        }

        [Int]$RemovedCount = 0

        Foreach($ExistingPath in [Directory]::GetFiles($this.ArtworkCacheDirectory)) {
            [String]$Leaf       = [Path]::GetFileName($ExistingPath)
            [Int]$LeafDot       = $Leaf.IndexOf('.')
            [String]$LeafStem   = ($LeafDot -GT 0) ? $Leaf.Substring(0, $LeafDot) : $Leaf
            [Boolean]$KeepRaw   = ($null -NE $ReferencedFileNames) -AND ($ReferencedFileNames.Contains($Leaf) -EQ $true)
            [Boolean]$KeepSide  = ($ReferencedStems.Contains($LeafStem) -EQ $true) -AND ($Leaf.EndsWith('.txt', [StringComparison]::OrdinalIgnoreCase) -EQ $true)

            If(($KeepRaw -EQ $false) -AND ($KeepSide -EQ $false)) {
                Try {
                    [File]::Delete($ExistingPath)
                    $RemovedCount++
                } Catch {
                    # IGNORE IN-USE FILE ERRORS DURING PRUNE
                }
            }
        }

        Return $RemovedCount
    }

    [String]GetDownloadRoot() {
        If($null -NE $this.ConfigService) {
            Return $this.ConfigService.GetResolvedPodcastDownloadDirectory()
        }

        Return [Path]::Combine([Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile), 'Music', 'PSBoombox', 'Podcasts')
    }

    [String]BuildEpisodeDownloadPathUnderRoot(
        [MMPodcastEpisode]$Episode,
        [String]$RootDirectory
    ) {
        [String]$Root       = ([String]::IsNullOrWhiteSpace($RootDirectory) -EQ $false) ? $RootDirectory.Trim() : $this.GetDownloadRoot()
        [String]$ShowFolder = [MMPodcastCacheService]::SanitizePathSegment($Episode.ShowTitle, 'Podcast')
        [String]$DatePrefix = $Episode.GetPublishedDisplayDate()
        [String]$EpBase     = [MMPodcastCacheService]::SanitizePathSegment($Episode.Title, 'Episode')
        [String]$Ext        = $Episode.InferExtension()
        [String]$Stem       = ($DatePrefix.Length -GT 0) ? "$($DatePrefix) - $($EpBase)" : $EpBase

        If($Stem.Length -GT 100) {
            $Stem = $Stem.Substring(0, 100).Trim().Trim('.')
        }

        [String]$FileName = "$($Stem)$($Ext)"

        Return [Path]::GetFullPath([Path]::Combine($Root, $ShowFolder, $FileName))
    }

    [String]BuildEpisodeDownloadPath(
        [MMPodcastEpisode]$Episode
    ) {
        Return $this.BuildEpisodeDownloadPathUnderRoot($Episode, $this.GetDownloadRoot())
    }

    Static [Boolean]IsPathInsideDirectory(
        [String]$FilePath,
        [String]$DirectoryPath
    ) {
        If(([String]::IsNullOrWhiteSpace($FilePath) -EQ $true) -OR ([String]::IsNullOrWhiteSpace($DirectoryPath) -EQ $true)) {
            Return $false
        }

        Try {
            [String]$FullFile = [Path]::GetFullPath($FilePath.Trim())
            [String]$FullDir  = [Path]::GetFullPath($DirectoryPath.Trim()).TrimEnd('\', '/')

            If($FullDir.Length -EQ 0) {
                Return $false
            }

            [String]$DirPrefix = "$($FullDir)$([Path]::DirectorySeparatorChar)"

            Return $FullFile.StartsWith($DirPrefix, [StringComparison]::OrdinalIgnoreCase)
        } Catch {
            Return $false
        }
    }

    [Void]TryPruneEmptyParentDirectory(
        [String]$FilePath,
        [String]$StopAtRoot
    ) {
        If(([String]::IsNullOrWhiteSpace($FilePath) -EQ $true) -OR ([String]::IsNullOrWhiteSpace($StopAtRoot) -EQ $true)) {
            Return
        }

        Try {
            [String]$ParentDir = [Path]::GetDirectoryName([Path]::GetFullPath($FilePath.Trim()))
            [String]$RootNorm  = [Path]::GetFullPath($StopAtRoot.Trim()).TrimEnd('\', '/')

            If(([String]::IsNullOrWhiteSpace($ParentDir) -EQ $true) -OR ([Directory]::Exists($ParentDir) -EQ $false)) {
                Return
            }

            [String]$ParentNorm = $ParentDir.TrimEnd('\', '/')

            If([String]::Equals($ParentNorm, $RootNorm, [StringComparison]::OrdinalIgnoreCase) -EQ $true) {
                Return
            }

            If([MMPodcastCacheService]::IsPathInsideDirectory($ParentDir, $StopAtRoot) -EQ $false) {
                Return
            }

            If([Directory]::GetFileSystemEntries($ParentDir).Length -EQ 0) {
                [Directory]::Delete($ParentDir, $false)
            }
        } Catch {
            # IGNORE CLEANUP ERRORS FOR EMPTY SUBDIRECTORIES
        }
    }

    [Boolean]MoveManagedEpisodeFile(
        [String]$SourcePath,
        [String]$DestinationPath,
        [String]$OldRootDirectory
    ) {
        If(([String]::IsNullOrWhiteSpace($SourcePath) -EQ $true) -OR ([String]::IsNullOrWhiteSpace($DestinationPath) -EQ $true)) {
            Return $false
        }

        If([File]::Exists($SourcePath) -EQ $false) {
            Return $false
        }

        Try {
            [String]$FullSource = [Path]::GetFullPath($SourcePath.Trim())
            [String]$FullDest   = [Path]::GetFullPath($DestinationPath.Trim())

            If([String]::Equals($FullSource, $FullDest, [StringComparison]::OrdinalIgnoreCase) -EQ $true) {
                Return $true
            }

            [String]$DestDir = [Path]::GetDirectoryName($FullDest)

            If(([String]::IsNullOrWhiteSpace($DestDir) -EQ $false) -AND ([Directory]::Exists($DestDir) -EQ $false)) {
                $null = [Directory]::CreateDirectory($DestDir)
            }

            If([File]::Exists($FullDest) -EQ $true) {
                [File]::Delete($FullDest)
            }

            Try {
                [File]::Move($FullSource, $FullDest)
            } Catch [IOException] {
                [File]::Copy($FullSource, $FullDest, $true)
                [File]::Delete($FullSource)
            }

            $this.TryPruneEmptyParentDirectory($FullSource, $OldRootDirectory)

            Return $true
        } Catch {
            Return $false
        }
    }

    [String]ResolveLocalDownloadPath(
        [MMPodcastEpisode]$Episode
    ) {
        If($null -EQ $Episode) {
            Return ''
        }

        If(($Episode.LocalFilePath.Length -GT 0) -AND ([File]::Exists($Episode.LocalFilePath) -EQ $true)) {
            Return $Episode.LocalFilePath
        }

        [String]$ConventionalPath = $this.BuildEpisodeDownloadPath($Episode)

        If([File]::Exists($ConventionalPath) -EQ $true) {
            Return $ConventionalPath
        }

        Return ''
    }

    [Boolean]DeleteDownloadedEpisode(
        [String]$LocalPath
    ) {
        If(([String]::IsNullOrWhiteSpace($LocalPath) -EQ $true) -OR ([File]::Exists($LocalPath) -EQ $false)) {
            Return $false
        }

        Try {
            [File]::Delete($LocalPath)

            Return $true
        } Catch {
            Return $false
        }
    }
}
