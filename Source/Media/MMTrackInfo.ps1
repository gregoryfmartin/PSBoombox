using namespace System
using namespace System.IO

Set-StrictMode -Version Latest





###############################################################################
#
# MM TRACK INFO
#
# REPRESENTS A SINGLE AUDIO TRACK IN THE DIRECTORY BROWSER OR PLAYLIST WITH
# OPTIONAL EMBEDDED METADATA TAGS.
#
###############################################################################

Class MMTrackInfo {
    [String]$FullPath
    [String]$FileName
    [String]$DisplayName
    [String]$Extension
    [Int]$DurationMs
    [String]$Title
    [String]$Artist
    [String]$Album
    [String]$Genre
    [Int]$TrackNumber
    [Int]$Year
    [Boolean]$MetadataLoaded
    [Boolean]$IsPodcastTrack

    MMTrackInfo() {
        $this.FullPath       = ''
        $this.FileName       = ''
        $this.DisplayName    = ''
        $this.Extension      = ''
        $this.DurationMs     = 0
        $this.Title          = ''
        $this.Artist         = ''
        $this.Album          = ''
        $this.Genre          = ''
        $this.TrackNumber    = 0
        $this.Year           = 0
        $this.MetadataLoaded = $false
        $this.IsPodcastTrack = $false
    }

    MMTrackInfo(
        [String]$FullPath
    ) {
        $this.Initialize(
            $FullPath,
            '',
            0
        )
    }

    MMTrackInfo(
        [String]$FullPath,
        [String]$DisplayName,
        [Int]$DurationMs
    ) {
        $this.Initialize(
            $FullPath,
            $DisplayName,
            $DurationMs
        )
    }

    [Void]Initialize(
        [String]$FullPath,
        [String]$DisplayName,
        [Int]$DurationMs
    ) {
        [String]$SafePath  = ($null -EQ $FullPath) ? '' : $FullPath
        [String]$SafeName  = ($SafePath.Length -GT 0) ? [Path]::GetFileName($SafePath) : ''
        [String]$SafeExt   = ($SafePath.Length -GT 0) ? [Path]::GetExtension($SafePath).ToLowerInvariant() : ''
        [String]$SafeLabel = (($null -NE $DisplayName) -AND ($DisplayName.Trim().Length -GT 0)) ? $DisplayName.Trim() : $SafeName

        $this.FullPath       = $SafePath
        $this.FileName       = $SafeName
        $this.DisplayName    = $SafeLabel
        $this.Extension      = $SafeExt
        $this.DurationMs     = [Math]::Max(0, $DurationMs)
        $this.Title          = ''
        $this.Artist         = ''
        $this.Album          = ''
        $this.Genre          = ''
        $this.TrackNumber    = 0
        $this.Year           = 0
        $this.MetadataLoaded = $false
        $this.IsPodcastTrack = $false
    }

    [Boolean]HasArtistAndTitle() {
        [Boolean]$HasArtist = (($null -NE $this.Artist) -AND ($this.Artist.Trim().Length -GT 0))
        [Boolean]$HasTitle  = (($null -NE $this.Title) -AND ($this.Title.Trim().Length -GT 0))

        Return ($HasArtist -AND $HasTitle)
    }

    [Boolean]HasFullNotificationMetadata() {
        [Boolean]$HasArtist = (($null -NE $this.Artist) -AND ($this.Artist.Trim().Length -GT 0))
        [Boolean]$HasAlbum  = (($null -NE $this.Album) -AND ($this.Album.Trim().Length -GT 0))
        [Boolean]$HasTitle  = (($null -NE $this.Title) -AND ($this.Title.Trim().Length -GT 0))

        Return ($HasArtist -AND $HasAlbum -AND $HasTitle)
    }

    [String]GetFormattedTrackName() {
        If($this.HasArtistAndTitle() -EQ $true) {
            Return "$($this.Artist.Trim()) - $($this.Title.Trim())"
        }

        If(($null -NE $this.FileName) -AND ($this.FileName.Trim().Length -GT 0)) {
            Return $this.FileName
        }

        Return ($null -EQ $this.DisplayName) ? '' : $this.DisplayName
    }
}