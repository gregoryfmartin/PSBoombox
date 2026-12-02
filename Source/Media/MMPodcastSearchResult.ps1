using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# MM PODCAST SEARCH RESULT
#
# REPRESENTS A PODCAST DIRECTORY ENTRY RETURNED BY AN ITUNES SEARCH QUERY.
#
###############################################################################

Class MMPodcastSearchResult {
    [String]$Title
    [String]$Author
    [String]$FeedUrl
    [String]$ArtworkUrl
    [Int]$EpisodeCount
    [String]$PrimaryGenre

    MMPodcastSearchResult() {
        $this.Title        = ''
        $this.Author       = ''
        $this.FeedUrl      = ''
        $this.ArtworkUrl   = ''
        $this.EpisodeCount = 0
        $this.PrimaryGenre = ''
    }
}
