using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# MM PODCAST FEED
#
# REPRESENTS A SUBSCRIBED PODCAST RSS FEED WITH METADATA, ARTWORK CACHE LINK,
# AND ORDERED LIST OF PLAYABLE EPISODES.
#
###############################################################################

Class MMPodcastFeed {
    [String]$Id
    [String]$FeedUrl
    [String]$Title
    [String]$Author
    [String]$Description
    [String]$ArtworkUrl
    [String]$ArtworkCacheFile
    [String]$ArtworkCachedUtc
    [String]$LastRefreshedUtc
    [List[MMPodcastEpisode]]$Episodes

    MMPodcastFeed() {
        $this.Id               = ''
        $this.FeedUrl          = ''
        $this.Title            = ''
        $this.Author           = ''
        $this.Description      = ''
        $this.ArtworkUrl       = ''
        $this.ArtworkCacheFile = ''
        $this.ArtworkCachedUtc = ''
        $this.LastRefreshedUtc = ''
        $this.Episodes         = [List[MMPodcastEpisode]]::new()
    }

    [Int]GetUnplayedCount() {
        [Int]$Count = 0

        Foreach($Ep in $this.Episodes) {
            If(($null -NE $Ep) -AND ($Ep.Played -EQ $false)) {
                $Count++
            }
        }

        Return $Count
    }
}
