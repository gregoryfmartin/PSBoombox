using namespace System
using namespace System.IO

Set-StrictMode -Version Latest





###############################################################################
#
# MM PODCAST EPISODE
#
# REPRESENTS A SINGLE AUDIO PODCAST EPISODE FROM AN RSS 2.0 FEED WITH STREAM
# URL, OPTIONAL LOCAL DOWNLOAD PATH, DURATION, AND RESUME/PLAYED METADATA.
#
###############################################################################

Class MMPodcastEpisode {
    [String]$Guid
    [String]$FeedId
    [String]$ShowTitle
    [String]$Title
    [String]$Description
    [String]$AudioUrl
    [String]$MimeType
    [String]$ArtworkUrl
    [String]$PublishedUtc
    [Int]$DurationMs
    [String]$LocalFilePath
    [Int]$PositionMs
    [Boolean]$Played
    [String]$CompletedUtc

    MMPodcastEpisode() {
        $this.Guid          = ''
        $this.FeedId        = ''
        $this.ShowTitle     = ''
        $this.Title         = ''
        $this.Description   = ''
        $this.AudioUrl      = ''
        $this.MimeType      = ''
        $this.ArtworkUrl    = ''
        $this.PublishedUtc  = ''
        $this.DurationMs    = 0
        $this.LocalFilePath = ''
        $this.PositionMs    = 0
        $this.Played        = $false
        $this.CompletedUtc  = ''
    }

    [Boolean]IsDownloaded() {
        If(($null -EQ $this.LocalFilePath) -OR ($this.LocalFilePath.Trim().Length -EQ 0)) {
            Return $false
        }

        Return [File]::Exists($this.LocalFilePath)
    }

    [String]InferExtension() {
        [String]$Mime = ($null -NE $this.MimeType) ? $this.MimeType.Trim().ToLowerInvariant() : ''

        Switch -Wildcard ($Mime) {
            'audio/mpeg*'      { Return '.mp3' }
            'audio/mp3*'       { Return '.mp3' }
            'audio/x-mpeg*'    { Return '.mp3' }
            'audio/mp4*'       { Return '.m4a' }
            'audio/x-m4a*'     { Return '.m4a' }
            'audio/m4a*'       { Return '.m4a' }
            'audio/aac*'       { Return '.aac' }
            'audio/x-aac*'     { Return '.aac' }
            'audio/wav*'       { Return '.wav' }
            'audio/x-wav*'     { Return '.wav' }
            'audio/wave*'      { Return '.wav' }
            'audio/flac*'      { Return '.flac' }
            'audio/x-flac*'    { Return '.flac' }
            'audio/x-ms-wma*'  { Return '.wma' }
            'audio/webm*'      { Return '.weba' }
            'audio/x-matroska*' { Return '.mka' }
            'audio/ogg*'       { Return '.ogg' }
            'application/ogg*' { Return '.ogg' }
            'audio/vorbis*'    { Return '.ogg' }
            'audio/opus*'      { Return '.opus' }
            'audio/x-opus*'    { Return '.opus' }
        }

        Try {
            [Uri]$ParsedUri  = $null

            If([Uri]::TryCreate($this.AudioUrl, [UriKind]::Absolute, [Ref]$ParsedUri) -EQ $true) {
                [String]$Ext = [Path]::GetExtension($ParsedUri.AbsolutePath).ToLowerInvariant()

                If($Ext.Length -GT 0) {
                    Return $Ext
                }
            }
        } Catch {
            # FALL BACK TO .MP3 EXTENSION
        }

        Return '.mp3'
    }

    [String]GetPublishedDisplayDate() {
        [DateTimeOffset]$Dto = [DateTimeOffset]::MinValue

        If(([String]::IsNullOrWhiteSpace($this.PublishedUtc) -EQ $false) -AND ([DateTimeOffset]::TryParse($this.PublishedUtc, [Ref]$Dto) -EQ $true)) {
            Return $Dto.ToLocalTime().ToString('yyyy-MM-dd')
        }

        Return ''
    }

    [MMTrackInfo]ToTrackInfo(
        [String]$TargetSource
    ) {
        [String]$ResolvedSource = (($null -NE $TargetSource) -AND ($TargetSource.Trim().Length -GT 0)) ? $TargetSource.Trim() : $this.AudioUrl
        [String]$DisplayTitle   = ($this.ShowTitle.Trim().Length -GT 0) ? "$($this.ShowTitle) - $($this.Title)" : $this.Title
        [MMTrackInfo]$Track     = [MMTrackInfo]::new()
        [String]$Ext            = $this.InferExtension()

        $Track.FullPath       = $ResolvedSource
        $Track.FileName       = "$($DisplayTitle)$($Ext)"
        $Track.DisplayName    = $DisplayTitle
        $Track.Extension      = $Ext
        $Track.DurationMs     = $this.DurationMs
        $Track.IsPodcastTrack = $true
        $Track.MetadataLoaded = $true

        Return $Track
    }
}
