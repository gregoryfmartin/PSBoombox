using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# UI PODCAST LIST PANEL
#
# BOTTOM-LEFT PANEL FOR PODCAST MODE DISPLAYING SUBSCRIBED FEEDS AND UNPLAYED
# EPISODE COUNTS.
#
###############################################################################

Class UIPodcastListPanel : UIPanel {
    [UIList]$PodcastList
    [Int]$ListDisplayWidth

    UIPodcastListPanel(
        [Int]$TopRow,
        [Int]$BottomRow,
        [Int]$LeftCol,
        [Int]$RightCol
    ) : base() {
        $this.LeftTop     = [ATCoordinates]::new($TopRow, $LeftCol)
        $this.RightBottom = [ATCoordinates]::new($BottomRow, $RightCol)

        $this.UpdateDimensions()
        $this.SetupTitle('Podcasts (0)', [ColorLibrary]::TextActiveColor)

        [Int]$VisibleRows      = [Math]::Max(3, ($this.Height - 1))
        $this.ListDisplayWidth = [Math]::Max(10, ($this.Width - 3))
        $this.PodcastList      = [UIList]::new(
            [ATCoordinates]::new(($TopRow + 1), ($LeftCol + 2)),
            $null,
            $VisibleRows
        )
        $this.PodcastList.SetMaxDisplayWidth($this.ListDisplayWidth)

        $this.UiElementListing[0] = $this.PodcastList
    }

    [Void]Resize(
        [Int]$TopRow,
        [Int]$BottomRow,
        [Int]$LeftCol,
        [Int]$RightCol
    ) {
        $this.SetBounds([ATCoordinates]::new($TopRow, $LeftCol), [ATCoordinates]::new($BottomRow, $RightCol))

        [Int]$VisibleRows      = [Math]::Max(3, ($this.Height - 1))
        $this.ListDisplayWidth = [Math]::Max(10, ($this.Width - 3))

        $this.PodcastList.SetLayout(
            [ATCoordinates]::new(($TopRow + 1), ($LeftCol + 2)),
            $VisibleRows,
            $this.ListDisplayWidth
        )
        $this.SetAllElementsDirty()
    }

    [MMPodcastFeed]GetSelectedFeed() {
        [UIListItem]$SelectedItem = $this.PodcastList.GetSelectedItem()

        If($null -NE $SelectedItem) {
            Return ($SelectedItem.Tag -AS [MMPodcastFeed])
        }

        Return $null
    }

    [Void]SyncFromService(
        [MMPodcastService]$PodcastService,
        [String]$SelectedFeedId,
        [String]$PlayingFeedId
    ) {
        If($null -EQ $PodcastService) {
            Return
        }

        [Int]$FeedCount  = $PodcastService.Subscriptions.Count
        [Int]$TargetIdx  = $this.PodcastList.SelectedIndex

        $this.SetupTitle("Podcasts ($($FeedCount))", [ColorLibrary]::TextActiveColor)
        $this.PodcastList.ClearItems()

        For([Int]$Idx = 0; $Idx -LT $FeedCount; $Idx++) {
            [MMPodcastFeed]$Feed = $PodcastService.Subscriptions[$Idx]
            [Int]$Unplayed       = $Feed.GetUnplayedCount()
            [String]$Suffix      = ($Unplayed -GT 0) ? " ($($Unplayed))" : ''
            [String]$Label       = "$($Feed.Title)$($Suffix)"
            [UIListItem]$Item    = [UIListItem]::new($Label, [ATCoordinates]::new(1, 1), $Feed)

            If(($PlayingFeedId.Length -GT 0) -AND ([String]::Equals($Feed.Id, $PlayingFeedId, [StringComparison]::OrdinalIgnoreCase) -EQ $true)) {
                $Item.SetPlaying($true)
            } Elseif($Unplayed -GT 0) {
                $Item.SetCustomActiveColor([ColorLibrary]::BoomboxPodcastUnplayed)
            } Else {
                $Item.SetCustomActiveColor([ColorLibrary]::BoomboxPodcastPlayed)
            }

            If(($SelectedFeedId.Length -GT 0) -AND ([String]::Equals($Feed.Id, $SelectedFeedId, [StringComparison]::OrdinalIgnoreCase) -EQ $true)) {
                $TargetIdx = $Idx
            }

            $this.PodcastList.AddItem($Item)
        }

        If($FeedCount -GT 0) {
            $this.PodcastList.SelectIndex([Math]::Clamp($TargetIdx, 0, ($FeedCount - 1)))
        }

        $this.SetAllElementsDirty()
    }

    [Void]UpdatePlayingMarker(
        [String]$PlayingFeedId
    ) {
        Foreach($Item in $this.PodcastList.Items) {
            [MMPodcastFeed]$Feed = $Item.Tag -AS [MMPodcastFeed]

            If($null -NE $Feed) {
                [Boolean]$IsNowPlaying = (($PlayingFeedId.Length -GT 0) -AND ([String]::Equals($Feed.Id, $PlayingFeedId, [StringComparison]::OrdinalIgnoreCase) -EQ $true))
                $Item.SetPlaying($IsNowPlaying)
            }
        }
    }
}
