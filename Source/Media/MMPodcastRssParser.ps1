using namespace System
using namespace System.Collections.Generic
using namespace System.Globalization
using namespace System.IO
using namespace System.Net
using namespace System.Security.Cryptography
using namespace System.Text
using namespace System.Text.RegularExpressions
using namespace System.Xml.Linq

Set-StrictMode -Version Latest





###############################################################################
#
# MM PODCAST RSS PARSER
#
# PURE .NET RSS 2.0 AND ITUNES/PODCASTING 2.0 PARSER WITH ENCLOSURE MEDIA
# CLASSIFICATION (SUPPORTED AUDIO VS. VIDEO VS. UNSUPPORTED AUDIO FORMATS).
#
###############################################################################

Class MMPodcastRssParser {
    Static [String]$NsItunes  = 'http://www.itunes.com/dtds/podcast-1.0.dtd'
    Static [String]$NsContent = 'http://purl.org/rss/1.0/modules/content/'
    Static [String]$NsPodcast = 'https://podcastindex.org/namespace/1.0'
    Static [String]$NsMedia   = 'http://search.yahoo.com/mrss/'
    Static [String]$NsAtom    = 'http://www.w3.org/2005/Atom'
    Static [String]$NsDc      = 'http://purl.org/dc/elements/1.1/'
    Static [String]$NsDcTerms = 'http://purl.org/dc/terms/'

    Static [Hashtable]$Rfc2822TimeZoneOffsets = @{
        UT   = '+00:00'
        UTC  = '+00:00'
        GMT  = '+00:00'
        Z    = '+00:00'
        EST  = '-05:00'
        EDT  = '-04:00'
        CST  = '-06:00'
        CDT  = '-05:00'
        MST  = '-07:00'
        MDT  = '-06:00'
        PST  = '-08:00'
        PDT  = '-07:00'
        AKST = '-09:00'
        AKDT = '-08:00'
        HST  = '-10:00'
        AST  = '-04:00'
        ADT  = '-03:00'
        NST  = '-03:30'
        NDT  = '-02:30'
        WET  = '+00:00'
        WEST = '+01:00'
        BST  = '+01:00'
        CET  = '+01:00'
        CEST = '+02:00'
        EET  = '+02:00'
        EEST = '+03:00'
        AEST = '+10:00'
        AEDT = '+11:00'
        ACST = '+09:30'
        ACDT = '+10:30'
        AWST = '+08:00'
        NZST = '+12:00'
        NZDT = '+13:00'
        JST  = '+09:00'
        IST  = '+05:30'
    }

    Static [String[]]$Rfc2822Formats = @(
        'd MMM yyyy HH:mm:ss zzz',
        'd MMM yyyy HH:mm zzz',
        'd MMM yyyy HH:mm:ss',
        'd MMM yyyy HH:mm',
        'd MMM yy HH:mm:ss zzz',
        'd MMM yy HH:mm zzz',
        'd MMMM yyyy HH:mm:ss zzz',
        'd MMMM yyyy HH:mm zzz',
        'yyyy-MM-ddTHH:mm:sszzz',
        'yyyy-MM-dd HH:mm:ss zzz',
        'yyyy-MM-dd HH:mm:ss',
        'yyyy-MM-dd'
    )

    Static [String[]]$SupportedAudioMimeTypes = @(
        'audio/mpeg',
        'audio/mp3',
        'audio/mpeg3',
        'audio/x-mpeg-3',
        'audio/mp4',
        'audio/x-m4a',
        'audio/m4a',
        'audio/aac',
        'audio/aacp',
        'audio/x-aac',
        'audio/wav',
        'audio/x-wav',
        'audio/wave',
        'audio/flac',
        'audio/x-flac',
        'audio/x-ms-wma',
        'audio/webm',
        'audio/x-matroska'
    )

    Static [String[]]$UnsupportedAudioMimeTypes = @(
        'audio/ogg',
        'application/ogg',
        'audio/vorbis',
        'audio/opus',
        'audio/x-opus',
        'audio/speex',
        'audio/aiff',
        'audio/x-aiff',
        'audio/amr',
        'audio/3gpp',
        'audio/basic'
    )

    Static [String[]]$SupportedAudioExtensions = @(
        '.mp3',
        '.m4a',
        '.aac',
        '.wav',
        '.flac',
        '.wma',
        '.mka',
        '.weba'
    )

    Static [String[]]$VideoExtensions = @(
        '.mp4',
        '.m4v',
        '.mov',
        '.mkv',
        '.avi',
        '.wmv',
        '.webm',
        '.m3u8'
    )

    Static [String[]]$UnsupportedAudioExtensions = @(
        '.ogg',
        '.oga',
        '.opus',
        '.spx',
        '.aif',
        '.aiff',
        '.amr',
        '.ra',
        '.ram'
    )

    Static [String]ComputeFeedId(
        [String]$FeedUrl
    ) {
        [String]$Normalized = ($null -NE $FeedUrl) ? $FeedUrl.Trim().ToLowerInvariant() : ''
        [Byte[]]$HashBytes  = [SHA256]::HashData([Encoding]::UTF8.GetBytes($Normalized))
        [String]$Hex        = [Convert]::ToHexString($HashBytes).ToLowerInvariant()

        Return $Hex.Substring(0, 16)
    }

    Static [String]SanitizeHtml(
        [String]$RawText
    ) {
        If([String]::IsNullOrWhiteSpace($RawText) -EQ $true) {
            Return ''
        }

        [String]$Text = [Regex]::Replace($RawText, '<(script|style)[^>]*>[\s\S]*?</\1>', '', [RegexOptions]::IgnoreCase)
        $Text         = [Regex]::Replace($Text, '<br\s*/?>', "`n", [RegexOptions]::IgnoreCase)
        $Text         = [Regex]::Replace($Text, '</(p|div|li|tr|h[1-6])>', "`n", [RegexOptions]::IgnoreCase)
        $Text         = [Regex]::Replace($Text, '<[^>]+>', '')
        $Text         = [WebUtility]::HtmlDecode($Text)
        $Text         = $Text.Replace("`r`n", "`n").Replace("`r", "`n")
        $Text         = [Regex]::Replace($Text, "[ \t]+\n", "`n")
        $Text         = [Regex]::Replace($Text, "\n{3,}", "`n`n")

        Return $Text.Trim()
    }

    Static [Int]ParseDurationMs(
        [String]$RawDuration
    ) {
        If([String]::IsNullOrWhiteSpace($RawDuration) -EQ $true) {
            Return 0
        }

        [String]$Trimmed = $RawDuration.Trim()
        [Int]$Seconds    = 0

        If([Int]::TryParse($Trimmed, [NumberStyles]::Integer, [CultureInfo]::InvariantCulture, [Ref]$Seconds) -EQ $true) {
            Return [Math]::Max(0, $Seconds) * 1000
        }

        [String[]]$Parts = $Trimmed.Split(':')

        If($Parts.Length -EQ 2) {
            [Int]$Mins = 0
            [Int]$Secs = 0

            If(([Int]::TryParse($Parts[0], [Ref]$Mins) -EQ $true) -AND ([Int]::TryParse($Parts[1], [Ref]$Secs) -EQ $true)) {
                Return [Math]::Max(0, (($Mins * 60) + $Secs)) * 1000
            }
        } Elseif($Parts.Length -EQ 3) {
            [Int]$Hours = 0
            [Int]$Mins  = 0
            [Int]$Secs  = 0

            If(([Int]::TryParse($Parts[0], [Ref]$Hours) -EQ $true) -AND ([Int]::TryParse($Parts[1], [Ref]$Mins) -EQ $true) -AND ([Int]::TryParse($Parts[2], [Ref]$Secs) -EQ $true)) {
                Return [Math]::Max(0, (($Hours * 3600) + ($Mins * 60) + $Secs)) * 1000
            }
        }

        Return 0
    }

    Static [String]NormalizePublishedUtc(
        [String]$RawDate
    ) {
        If([String]::IsNullOrWhiteSpace($RawDate) -EQ $true) {
            Return ''
        }

        [String]$Clean = [Regex]::Replace($RawDate.Trim(), '\s+', ' ')
        $Clean         = [Regex]::Replace($Clean, '\s*\([^)]*\)\s*$', '').Trim()
        $Clean         = [Regex]::Replace($Clean, '(?i)\bSept\b', 'Sep')
        $Clean         = [Regex]::Replace($Clean, '(?i)\bThurs\b', 'Thu')
        $Clean         = [Regex]::Replace($Clean, '(?i)\bTues\b', 'Tue')
        $Clean         = [Regex]::Replace($Clean, '(?i)\bWeds\b', 'Wed')
        $Clean         = [Regex]::Replace($Clean, '(?i)\b(?:GMT|UTC)\s*([+-]\d{2}:?\d{2})$', '$1')

        [Match]$TzMatch = [Regex]::Match($Clean, '(?i)^(.*)\s+([A-Za-z]{1,5})$')

        If($TzMatch.Success -EQ $true) {
            [String]$TzKey = $TzMatch.Groups[2].Value.ToUpperInvariant()

            If([MMPodcastRssParser]::Rfc2822TimeZoneOffsets.ContainsKey($TzKey) -EQ $true) {
                [String]$OffsetVal = [String][MMPodcastRssParser]::Rfc2822TimeZoneOffsets[$TzKey]
                $Clean             = "$($TzMatch.Groups[1].Value.Trim()) $($OffsetVal)"
            }
        }

        $Clean = [Regex]::Replace($Clean, '([+-]\d{2})(\d{2})$', '$1:$2')

        [DateTimeOffset]$Parsed = [DateTimeOffset]::MinValue
        [DateTimeStyles]$Styles = [DateTimeStyles]::AllowWhiteSpaces -BOR [DateTimeStyles]::AssumeUniversal

        If([DateTimeOffset]::TryParse($Clean, [CultureInfo]::InvariantCulture, $Styles, [Ref]$Parsed) -EQ $true) {
            Return $Parsed.ToUniversalTime().ToString('o')
        }

        [String]$NoWeekday = [Regex]::Replace($Clean, '^[A-Za-z]+,?\s+', '').Trim()

        If([DateTimeOffset]::TryParse($NoWeekday, [CultureInfo]::InvariantCulture, $Styles, [Ref]$Parsed) -EQ $true) {
            Return $Parsed.ToUniversalTime().ToString('o')
        }

        If([DateTimeOffset]::TryParseExact($NoWeekday, [MMPodcastRssParser]::Rfc2822Formats, [CultureInfo]::InvariantCulture, $Styles, [Ref]$Parsed) -EQ $true) {
            Return $Parsed.ToUniversalTime().ToString('o')
        }

        Return ''
    }

    Static [String]GetElementValueIgnoreCase(
        [XElement]$Parent,
        [String]$LocalName,
        [String]$NamespaceUri
    ) {
        If(($null -EQ $Parent) -OR ([String]::IsNullOrWhiteSpace($LocalName) -EQ $true)) {
            Return ''
        }

        [String]$TargetNs = ($null -NE $NamespaceUri) ? $NamespaceUri : ''

        Foreach($Child in $Parent.Elements()) {
            If(([String]::Equals($Child.Name.LocalName, $LocalName, [StringComparison]::OrdinalIgnoreCase) -EQ $true) -AND ([String]::Equals($Child.Name.NamespaceName, $TargetNs, [StringComparison]::OrdinalIgnoreCase) -EQ $true)) {
                Return ($null -NE $Child.Value) ? $Child.Value.Trim() : ''
            }
        }

        Return ''
    }

    Static [String]ExtractPublishedUtc(
        [XElement]$ItemEl
    ) {
        If($null -EQ $ItemEl) {
            Return ''
        }

        [String]$Raw = [MMPodcastRssParser]::GetElementValue($ItemEl, [XName]::Get('pubDate'))

        If($Raw.Length -EQ 0) {
            $Raw = [MMPodcastRssParser]::GetElementValueIgnoreCase($ItemEl, 'pubDate', '')
        }

        If($Raw.Length -GT 0) {
            [String]$Norm = [MMPodcastRssParser]::NormalizePublishedUtc($Raw)

            If($Norm.Length -GT 0) {
                Return $Norm
            }
        }

        [String[]]$FallbackLocals = @('date', 'published', 'issued', 'created', 'updated', 'published', 'updated', 'date')
        [String[]]$FallbackNs     = @(
            [MMPodcastRssParser]::NsDc,
            [MMPodcastRssParser]::NsAtom,
            [MMPodcastRssParser]::NsDcTerms,
            [MMPodcastRssParser]::NsDcTerms,
            [MMPodcastRssParser]::NsAtom,
            '',
            '',
            ''
        )

        For([Int]$Idx = 0; $Idx -LT $FallbackLocals.Length; $Idx++) {
            [String]$Candidate = [MMPodcastRssParser]::GetElementValueIgnoreCase($ItemEl, $FallbackLocals[$Idx], $FallbackNs[$Idx])

            If($Candidate.Length -GT 0) {
                [String]$NormFallback = [MMPodcastRssParser]::NormalizePublishedUtc($Candidate)

                If($NormFallback.Length -GT 0) {
                    Return $NormFallback
                }
            }
        }

        Return ''
    }

    Static [String]GetElementValue(
        [XElement]$Parent,
        [XName]$Name
    ) {
        If(($null -EQ $Parent) -OR ($null -EQ $Name)) {
            Return ''
        }

        [XElement]$Child = $Parent.Element($Name)

        If($null -EQ $Child) {
            Return ''
        }

        Return ($null -NE $Child.Value) ? $Child.Value.Trim() : ''
    }

    Static [String]GetFormatDisplayLabel(
        [String]$Mime,
        [String]$Ext
    ) {
        If(($Mime -LIKE '*ogg*') -OR ($Mime -LIKE '*vorbis*') -OR ($Ext -EQ '.ogg') -OR ($Ext -EQ '.oga')) {
            Return 'Ogg Vorbis'
        }

        If(($Mime -LIKE '*opus*') -OR ($Ext -EQ '.opus')) {
            Return 'Opus'
        }

        If(($Mime -LIKE '*speex*') -OR ($Ext -EQ '.spx')) {
            Return 'Speex'
        }

        If(($Mime -LIKE '*aiff*') -OR ($Ext -EQ '.aif') -OR ($Ext -EQ '.aiff')) {
            Return 'AIFF'
        }

        If($Mime.Length -GT 0) {
            Return $Mime
        }

        If($Ext.Length -GT 0) {
            Return $Ext.TrimStart('.').ToUpperInvariant()
        }

        Return 'Unknown'
    }

    Static [Hashtable]ClassifyEnclosure(
        [String]$Url,
        [String]$MimeType,
        [String]$MediaMedium
    ) {
        [String]$CleanUrl  = ($null -NE $Url) ? $Url.Trim() : ''
        [String]$CleanMime = ($null -NE $MimeType) ? $MimeType.Trim().ToLowerInvariant() : ''
        [Int]$SemiIdx      = $CleanMime.IndexOf(';')

        If($SemiIdx -GE 0) {
            $CleanMime = $CleanMime.Substring(0, $SemiIdx).Trim()
        }

        [String]$CleanMedium = ($null -NE $MediaMedium) ? $MediaMedium.Trim().ToLowerInvariant() : ''
        [String]$Ext         = ''

        Try {
            [Uri]$ParsedUri = $null

            If([Uri]::TryCreate($CleanUrl, [UriKind]::Absolute, [Ref]$ParsedUri) -EQ $true) {
                $Ext = [Path]::GetExtension($ParsedUri.AbsolutePath).ToLowerInvariant()
            }
        } Catch {
            $Ext = ''
        }

        If($CleanMedium -EQ 'video') {
            Return @{
                Category    = 'Video'
                FormatLabel = 'Video'
            }
        }

        # CHECK EXPLICIT MIME TYPE BEFORE URL EXTENSION SO AUDIO/MP4 ON .MP4 LINKS IS ACCEPTED
        If(($CleanMime.Length -GT 0) -AND ($CleanMime -NE 'application/octet-stream') -AND ($CleanMime -NE 'binary/octet-stream')) {
            If(($CleanMime.StartsWith('video/') -EQ $true) -OR ($CleanMime -EQ 'application/x-mpegurl') -OR ($CleanMime -EQ 'application/vnd.apple.mpegurl')) {
                Return @{
                    Category    = 'Video'
                    FormatLabel = $CleanMime
                }
            }

            If($CleanMime -IN [MMPodcastRssParser]::SupportedAudioMimeTypes) {
                Return @{
                    Category    = 'SupportedAudio'
                    FormatLabel = $CleanMime
                }
            }

            If(($CleanMime -IN [MMPodcastRssParser]::UnsupportedAudioMimeTypes) -OR ($CleanMime.StartsWith('audio/') -EQ $true)) {
                Return @{
                    Category    = 'UnsupportedAudio'
                    FormatLabel = [MMPodcastRssParser]::GetFormatDisplayLabel($CleanMime, $Ext)
                }
            }
        }

        If($Ext -IN [MMPodcastRssParser]::SupportedAudioExtensions) {
            Return @{
                Category    = 'SupportedAudio'
                FormatLabel = $Ext
            }
        }

        If($Ext -IN [MMPodcastRssParser]::VideoExtensions) {
            Return @{
                Category    = 'Video'
                FormatLabel = $Ext
            }
        }

        If($Ext -IN [MMPodcastRssParser]::UnsupportedAudioExtensions) {
            Return @{
                Category    = 'UnsupportedAudio'
                FormatLabel = [MMPodcastRssParser]::GetFormatDisplayLabel($CleanMime, $Ext)
            }
        }

        Return @{
            Category    = 'UnsupportedAudio'
            FormatLabel = [MMPodcastRssParser]::GetFormatDisplayLabel($CleanMime, $Ext)
        }
    }

    Static [Hashtable]ParseFeedXml(
        [String]$XmlText,
        [String]$FeedUrl
    ) {
        [Hashtable]$Result = @{
            Success                    = $false
            Feed                       = $null
            ErrorMessage               = ''
            IsVideoFeed                = $false
            IsUnsupportedAudioFeed     = $false
            SkippedVideoCount          = 0
            SkippedUnsupportedAudioCount = 0
            UnsupportedFormats         = [List[String]]::new()
        }

        If([String]::IsNullOrWhiteSpace($XmlText) -EQ $true) {
            $Result.ErrorMessage = 'Empty RSS XML response.'

            Return $Result
        }

        Try {
            [XDocument]$Doc  = [XDocument]::Parse($XmlText.TrimStart([Char]0xFEFF))
            [XElement]$Root  = $Doc.Root

            If($null -EQ $Root) {
                $Result.ErrorMessage = 'Invalid RSS document (missing root element).'

                Return $Result
            }

            [XElement]$Channel = $Root.Element([XName]::Get('channel'))

            If($null -EQ $Channel) {
                $Result.ErrorMessage = 'Unsupported feed format (expected RSS 2.0 <channel>).'

                Return $Result
            }

            # CHECK CHANNEL-LEVEL PODCAST:MEDIUM FOR VIDEO/FILM FEEDS
            [String]$ChannelMedium = [MMPodcastRssParser]::GetElementValue($Channel, [XName]::Get('medium', [MMPodcastRssParser]::NsPodcast)).ToLowerInvariant()

            If(($ChannelMedium -EQ 'video') -OR ($ChannelMedium -EQ 'film')) {
                $Result.IsVideoFeed  = $true
                $Result.ErrorMessage = 'Video podcast feeds are not supported (audio-only player).'

                Return $Result
            }

            [MMPodcastFeed]$Feed = [MMPodcastFeed]::new()
            $Feed.FeedUrl        = ($null -NE $FeedUrl) ? $FeedUrl.Trim() : ''
            $Feed.Id             = [MMPodcastRssParser]::ComputeFeedId($Feed.FeedUrl)
            $Feed.Title          = [WebUtility]::HtmlDecode([MMPodcastRssParser]::GetElementValue($Channel, [XName]::Get('title')))

            If($Feed.Title.Length -EQ 0) {
                $Feed.Title = $Feed.FeedUrl
            }

            $Feed.Author = [WebUtility]::HtmlDecode([MMPodcastRssParser]::GetElementValue($Channel, [XName]::Get('author', [MMPodcastRssParser]::NsItunes)))

            If($Feed.Author.Length -EQ 0) {
                $Feed.Author = [WebUtility]::HtmlDecode([MMPodcastRssParser]::GetElementValue($Channel, [XName]::Get('managingEditor')))
            }

            $Feed.Description = [MMPodcastRssParser]::SanitizeHtml([MMPodcastRssParser]::GetElementValue($Channel, [XName]::Get('description')))

            [XElement]$ItunesImg = $Channel.Element([XName]::Get('image', [MMPodcastRssParser]::NsItunes))

            If($null -NE $ItunesImg) {
                [XAttribute]$HrefAttr = $ItunesImg.Attribute([XName]::Get('href'))

                If(($null -NE $HrefAttr) -AND ($null -NE $HrefAttr.Value)) {
                    $Feed.ArtworkUrl = $HrefAttr.Value.Trim()
                }
            }

            If($Feed.ArtworkUrl.Length -EQ 0) {
                [XElement]$RssImg = $Channel.Element([XName]::Get('image'))

                If($null -NE $RssImg) {
                    $Feed.ArtworkUrl = [MMPodcastRssParser]::GetElementValue($RssImg, [XName]::Get('url'))
                }
            }

            [HashSet[String]]$SeenFormats = [HashSet[String]]::new([StringComparer]::OrdinalIgnoreCase)

            Foreach($ItemEl in $Channel.Elements([XName]::Get('item'))) {
                [XElement]$EncEl      = $ItemEl.Element([XName]::Get('enclosure'))
                [String]$EncUrl       = ''
                [String]$EncType      = ''
                [String]$MediaMedium  = ''

                If($null -NE $EncEl) {
                    [XAttribute]$UrlAttr  = $EncEl.Attribute([XName]::Get('url'))
                    [XAttribute]$TypeAttr = $EncEl.Attribute([XName]::Get('type'))
                    $EncUrl               = ($null -NE $UrlAttr) ? $UrlAttr.Value.Trim() : ''
                    $EncType              = ($null -NE $TypeAttr) ? $TypeAttr.Value.Trim() : ''
                } Else {
                    [XElement]$MediaEl = $ItemEl.Element([XName]::Get('content', [MMPodcastRssParser]::NsMedia))

                    If($null -NE $MediaEl) {
                        [XAttribute]$MUrlAttr  = $MediaEl.Attribute([XName]::Get('url'))
                        [XAttribute]$MTypeAttr = $MediaEl.Attribute([XName]::Get('type'))
                        [XAttribute]$MMedAttr  = $MediaEl.Attribute([XName]::Get('medium'))
                        $EncUrl                = ($null -NE $MUrlAttr) ? $MUrlAttr.Value.Trim() : ''
                        $EncType               = ($null -NE $MTypeAttr) ? $MTypeAttr.Value.Trim() : ''
                        $MediaMedium           = ($null -NE $MMedAttr) ? $MMedAttr.Value.Trim() : ''
                    }
                }

                If($EncUrl.Length -EQ 0) {
                    Continue
                }

                [Hashtable]$Classif = [MMPodcastRssParser]::ClassifyEnclosure($EncUrl, $EncType, $MediaMedium)

                If($Classif.Category -EQ 'Video') {
                    $Result.SkippedVideoCount++

                    Continue
                }

                If($Classif.Category -EQ 'UnsupportedAudio') {
                    $Result.SkippedUnsupportedAudioCount++

                    If($SeenFormats.Add([String]$Classif.FormatLabel) -EQ $true) {
                        $Result.UnsupportedFormats.Add([String]$Classif.FormatLabel)
                    }

                    Continue
                }

                [MMPodcastEpisode]$Ep = [MMPodcastEpisode]::new()
                $Ep.FeedId            = $Feed.Id
                $Ep.ShowTitle         = $Feed.Title
                $Ep.AudioUrl          = $EncUrl
                $Ep.MimeType          = $EncType
                $Ep.Title             = [WebUtility]::HtmlDecode([MMPodcastRssParser]::GetElementValue($ItemEl, [XName]::Get('title')))

                If($Ep.Title.Length -EQ 0) {
                    $Ep.Title = 'Untitled Episode'
                }

                [String]$RawGuid = [MMPodcastRssParser]::GetElementValue($ItemEl, [XName]::Get('guid'))
                $Ep.Guid         = ($RawGuid.Length -GT 0) ? $RawGuid : $EncUrl

                [String]$ContentEncoded = [MMPodcastRssParser]::GetElementValue($ItemEl, [XName]::Get('encoded', [MMPodcastRssParser]::NsContent))
                [String]$ItemDesc       = [MMPodcastRssParser]::GetElementValue($ItemEl, [XName]::Get('description'))
                [String]$ItunesSummary  = [MMPodcastRssParser]::GetElementValue($ItemEl, [XName]::Get('summary', [MMPodcastRssParser]::NsItunes))

                If($ContentEncoded.Length -GT 0) {
                    $Ep.Description = [MMPodcastRssParser]::SanitizeHtml($ContentEncoded)
                } Elseif($ItemDesc.Length -GT 0) {
                    $Ep.Description = [MMPodcastRssParser]::SanitizeHtml($ItemDesc)
                } Else {
                    $Ep.Description = [MMPodcastRssParser]::SanitizeHtml($ItunesSummary)
                }

                $Ep.PublishedUtc = [MMPodcastRssParser]::ExtractPublishedUtc($ItemEl)
                $Ep.DurationMs   = [MMPodcastRssParser]::ParseDurationMs([MMPodcastRssParser]::GetElementValue($ItemEl, [XName]::Get('duration', [MMPodcastRssParser]::NsItunes)))

                [XElement]$EpImg = $ItemEl.Element([XName]::Get('image', [MMPodcastRssParser]::NsItunes))

                If($null -NE $EpImg) {
                    [XAttribute]$EpHref = $EpImg.Attribute([XName]::Get('href'))

                    If(($null -NE $EpHref) -AND ($null -NE $EpHref.Value)) {
                        $Ep.ArtworkUrl = $EpHref.Value.Trim()
                    }
                }

                If($Ep.ArtworkUrl.Length -EQ 0) {
                    $Ep.ArtworkUrl = $Feed.ArtworkUrl
                }

                $Feed.Episodes.Add($Ep)
            }

            If($Feed.Episodes.Count -EQ 0) {
                If(($Result.SkippedVideoCount -GT 0) -AND ($Result.SkippedUnsupportedAudioCount -EQ 0)) {
                    $Result.IsVideoFeed  = $true
                    $Result.ErrorMessage = 'Video podcast feeds are not supported (audio-only player).'
                } Elseif($Result.SkippedUnsupportedAudioCount -GT 0) {
                    $Result.IsUnsupportedAudioFeed = $true
                    [String]$FmtList               = $Result.UnsupportedFormats -join ', '
                    $Result.ErrorMessage           = "Unsupported podcast audio format ($($FmtList)). Supported: MP3, M4A/AAC, FLAC, WAV, WMA."
                } Else {
                    $Result.ErrorMessage = 'Feed contains no playable audio episodes.'
                }

                Return $Result
            }

            $Feed.LastRefreshedUtc = [DateTimeOffset]::UtcNow.ToString('o')
            $Result.Success        = $true
            $Result.Feed           = $Feed

            Return $Result
        } Catch {
            $Result.ErrorMessage = "Failed to parse RSS feed: $($_.Exception.Message)"

            Return $Result
        }
    }
}
