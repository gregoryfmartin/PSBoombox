using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# UI PODCAST EPISODE PANEL
#
# BOTTOM-RIGHT PANEL FOR PODCAST MODE DISPLAYING EPISODES OF THE SELECTED SHOW
# WITH PLAYED/IN-PROGRESS/DOWNLOAD BADGES AND NOW-PLAYING MARKER.
#
###############################################################################

Class UIPodcastEpisodePanel : UIPanel {
    Static [String]$GlyphUnplayed        = "`u{25CF}"
    Static [String]$GlyphInProgress      = "`u{25D0}"
    Static [String]$GlyphPlayed          = "`u{2713}"
    Static [String]$GlyphDownloaded      = "`u{2193}"
    Static [String]$AsciiGlyphUnplayed   = '*'
    Static [String]$AsciiGlyphInProgress = '~'
    Static [String]$AsciiGlyphPlayed     = '+'
    Static [String]$AsciiGlyphDownloaded = 'v'

    [UIList]$EpisodeList
    [Int]$ListDisplayWidth
    [MMPodcastFeed]$BoundFeed
    [String]$PlayingEpisodeGuid
    [ScriptBlock]$RowBinder

    UIPodcastEpisodePanel(
        [Int]$TopRow,
        [Int]$BottomRow,
        [Int]$LeftCol,
        [Int]$RightCol
    ) : base() {
        $this.LeftTop            = [ATCoordinates]::new($TopRow, $LeftCol)
        $this.RightBottom        = [ATCoordinates]::new($BottomRow, $RightCol)
        $this.BoundFeed          = $null
        $this.PlayingEpisodeGuid = ''

        $this.UpdateDimensions()
        $this.SetupTitle('Episodes (0)', [ColorLibrary]::TextActiveColor)

        [Int]$VisibleRows      = [Math]::Max(3, ($this.Height - 1))
        $this.ListDisplayWidth = [Math]::Max(10, ($this.Width - 3))
        $this.EpisodeList      = [UIList]::new(
            [ATCoordinates]::new(($TopRow + 1), ($LeftCol + 2)),
            $null,
            $VisibleRows
        )
        $this.EpisodeList.SetMaxDisplayWidth($this.ListDisplayWidth)

        [UIPodcastEpisodePanel]$SelfPanel = $this
        $this.RowBinder                   = {
            Param(
                [UIListItem]$RowHolder,
                [Int]$DataIndex,
                [Boolean]$IsSelected
            )

            $SelfPanel.BindEpisodeRow($RowHolder, $DataIndex, $IsSelected)
        }.GetNewClosure()

        $this.EpisodeList.SetVirtualDataSource(0, $this.RowBinder, -1)

        $this.UiElementListing[0] = $this.EpisodeList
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

        $this.EpisodeList.SetLayout(
            [ATCoordinates]::new(($TopRow + 1), ($LeftCol + 2)),
            $VisibleRows,
            $this.ListDisplayWidth
        )
        $this.SetAllElementsDirty()
    }

    [MMPodcastEpisode]GetSelectedEpisode() {
        [Int]$Idx = $this.EpisodeList.SelectedIndex

        If(($null -NE $this.BoundFeed) -AND ($Idx -GE 0) -AND ($Idx -LT $this.BoundFeed.Episodes.Count)) {
            Return $this.BoundFeed.Episodes[$Idx]
        }

        Return $null
    }

    [Void]BindEpisodeRow(
        [UIListItem]$Holder,
        [Int]$EpisodeIndex,
        [Boolean]$IsSelected
    ) {
        If(($null -EQ $Holder) -OR ($null -EQ $this.BoundFeed) -OR ($EpisodeIndex -LT 0) -OR ($EpisodeIndex -GE $this.BoundFeed.Episodes.Count)) {
            Return
        }

        [MMPodcastEpisode]$Ep    = $this.BoundFeed.Episodes[$EpisodeIndex]
        [Boolean]$IsDownloaded   = $Ep.IsDownloaded()
        [Boolean]$UseAscii       = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true)
        [String]$StatusGlyph     = ($UseAscii -EQ $true) ? [UIPodcastEpisodePanel]::AsciiGlyphUnplayed : [UIPodcastEpisodePanel]::GlyphUnplayed

        If($Ep.Played -EQ $true) {
            $StatusGlyph = ($UseAscii -EQ $true) ? [UIPodcastEpisodePanel]::AsciiGlyphPlayed : [UIPodcastEpisodePanel]::GlyphPlayed
        } Elseif($Ep.PositionMs -GT 0) {
            $StatusGlyph = ($UseAscii -EQ $true) ? [UIPodcastEpisodePanel]::AsciiGlyphInProgress : [UIPodcastEpisodePanel]::GlyphInProgress
        }

        [String]$DlChar      = ($UseAscii -EQ $true) ? [UIPodcastEpisodePanel]::AsciiGlyphDownloaded : [UIPodcastEpisodePanel]::GlyphDownloaded
        [String]$DlBadge     = ($IsDownloaded -EQ $true) ? "$($DlChar) " : ''
        [String]$DateText    = ''
        [DateTimeOffset]$Dto = [DateTimeOffset]::MinValue

        If(([String]::IsNullOrWhiteSpace($Ep.PublishedUtc) -EQ $false) -AND ([DateTimeOffset]::TryParse($Ep.PublishedUtc, [Ref]$Dto) -EQ $true)) {
            $DateText = "$($Dto.ToLocalTime().ToString('MM/dd')) "
        }

        [String]$DurText       = ($Ep.DurationMs -GT 0) ? " [$($this.FormatShortDuration($Ep.DurationMs))]" : ''
        [String]$Label         = "$($StatusGlyph) $($DlBadge)$($DateText)$($Ep.Title)$($DurText)"
        [Boolean]$IsNowPlaying = (($this.PlayingEpisodeGuid.Length -GT 0) -AND ([String]::Equals($Ep.Guid, $this.PlayingEpisodeGuid, [StringComparison]::Ordinal) -EQ $true))
        [TrueColor]$RowColor   = $null

        If($IsNowPlaying -EQ $false) {
            If($Ep.Played -EQ $true) {
                $RowColor = [ColorLibrary]::BoomboxPodcastPlayed
            } Elseif($IsDownloaded -EQ $true) {
                $RowColor = [ColorLibrary]::BoomboxPodcastDownloaded
            } Elseif($Ep.PositionMs -GT 0) {
                $RowColor = [ColorLibrary]::BoomboxPodcastInProgress
            } Else {
                $RowColor = [ColorLibrary]::BoomboxPodcastUnplayed
            }
        }

        $Holder.BindData($Label, $Ep, $IsSelected, $IsNowPlaying, $RowColor)
    }

    [String]FormatShortDuration(
        [Int]$Milliseconds
    ) {
        If($Milliseconds -LE 0) {
            Return ''
        }

        [TimeSpan]$Ts = [TimeSpan]::FromMilliseconds($Milliseconds)

        If($Ts.TotalHours -GE 1.0) {
            Return ("{0}:{1:D2}:{2:D2}" -f [Int][Math]::Floor($Ts.TotalHours), $Ts.Minutes, $Ts.Seconds)
        }

        Return ("{0:D2}:{1:D2}" -f $Ts.Minutes, $Ts.Seconds)
    }

    [Void]SyncFromFeed(
        [MMPodcastFeed]$Feed,
        [String]$PlayingEpisodeGuid,
        [Int]$DesiredIndex
    ) {
        $this.BoundFeed          = $Feed
        $this.PlayingEpisodeGuid = ($null -NE $PlayingEpisodeGuid) ? $PlayingEpisodeGuid : ''

        If($null -EQ $Feed) {
            $this.SetupTitle('Episodes (0) [Press A to subscribe]', [ColorLibrary]::TextActiveColor)
            $this.EpisodeList.SetVirtualDataSource(0, $this.RowBinder, -1)
            $this.Dirty = $true

            Return
        }

        [Int]$EpCount      = $Feed.Episodes.Count
        [Int]$TitleBudget  = [Math]::Max(10, ($this.Width - 18))
        [String]$ShortShow = Format-TruncatedText $Feed.Title $TitleBudget
        [Int]$TargetIdx    = ($DesiredIndex -GE 0) ? $DesiredIndex : $this.EpisodeList.SelectedIndex

        $this.SetupTitle("$($ShortShow) ($($EpCount))", [ColorLibrary]::TextActiveColor)
        $this.EpisodeList.SetVirtualDataSource($EpCount, $this.RowBinder, $TargetIdx)
        $this.Dirty = $true
    }

    [Void]UpdatePlayingMarker(
        [String]$PlayingEpisodeGuid
    ) {
        $this.PlayingEpisodeGuid = ($null -NE $PlayingEpisodeGuid) ? $PlayingEpisodeGuid : ''
        $this.EpisodeList.RefreshVisibleRows()
    }
}
