using namespace System
using namespace System.Collections.Generic
using namespace System.IO

Set-StrictMode -Version Latest





###############################################################################
#
# MM METADATA SERVICE
#
# LAZILY EXTRACTS AND CACHES AUDIO TRACK METADATA TAGS (TITLE, ARTIST, ALBUM,
# GENRE, TRACK NUMBER, AND YEAR) ACROSS ALL SUPPORTED AUDIO CONTAINERS.
#
###############################################################################

Class MMMetadataService {
    Static [Dictionary[String, Object]]$Cache = [Dictionary[String, Object]]::new($IsLinux ? [StringComparer]::Ordinal : [StringComparer]::OrdinalIgnoreCase)

    Static [Void]ClearCache() {
        [MMMetadataService]::Cache.Clear()
    }

    Static [Void]PopulateTrackMetadata(
        [MMTrackInfo]$Track
    ) {
        If($null -EQ $Track) {
            Return
        }

        If(($Track.MetadataLoaded -EQ $true) -OR ($Track.IsPodcastTrack -EQ $true)) {
            Return
        }

        [String]$PathText = ($null -EQ $Track.FullPath) ? '' : $Track.FullPath.Trim()

        If($PathText.Length -EQ 0) {
            $Track.MetadataLoaded = $true

            Return
        }

        If(($PathText.StartsWith('http://', [StringComparison]::OrdinalIgnoreCase) -EQ $true) -OR ($PathText.StartsWith('https://', [StringComparison]::OrdinalIgnoreCase) -EQ $true)) {
            $Track.MetadataLoaded = $true

            Return
        }

        If($Track.Extension -IN [MMDirectoryService]::MidiAudioExtensions) {
            $Track.MetadataLoaded = $true

            Return
        }

        If([File]::Exists($PathText) -EQ $false) {
            Return
        }

        [Object]$MetaResult = $null

        Try {
            [FileInfo]$Info     = [FileInfo]::new($PathText)
            [String]$CacheKey   = "$($Info.FullName)|$($Info.LastWriteTimeUtc.Ticks)"

            If([MMMetadataService]::Cache.ContainsKey($CacheKey) -EQ $true) {
                $MetaResult = [MMMetadataService]::Cache[$CacheKey]
            } Else {
                $MetaResult = [MMEqualizerEngineNative]::ReadAudioMetadata($Info.FullName)

                If($null -NE $MetaResult) {
                    [MMMetadataService]::Cache[$CacheKey] = $MetaResult
                }
            }
        } Catch {
            $MetaResult = $null
        }

        If($null -NE $MetaResult) {
            $Track.Title       = ($null -NE $MetaResult.Title) ? [String]$MetaResult.Title : ''
            $Track.Artist      = ($null -NE $MetaResult.Artist) ? [String]$MetaResult.Artist : ''
            $Track.Album       = ($null -NE $MetaResult.Album) ? [String]$MetaResult.Album : ''
            $Track.Genre       = ($null -NE $MetaResult.Genre) ? [String]$MetaResult.Genre : ''
            $Track.TrackNumber = [Int]$MetaResult.TrackNumber
            $Track.Year        = [Int]$MetaResult.Year
        }

        $Track.MetadataLoaded = $true

        If($Track.HasArtistAndTitle() -EQ $true) {
            $Track.DisplayName = $Track.GetFormattedTrackName()
        } Elseif($Track.DisplayName.Trim().Length -EQ 0) {
            $Track.DisplayName = $Track.FileName
        }
    }
}