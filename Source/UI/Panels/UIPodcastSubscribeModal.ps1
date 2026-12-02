using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# UI PODCAST SUBSCRIBE MODAL
#
# CENTERED MODAL SUPPORTING BOTH DIRECT RSS FEED URL SUBSCRIPTION AND LIVE
# PODCAST KEYWORD SEARCH VIA THE ITUNES SEARCH API.
#
###############################################################################

Class UIPodcastSubscribeModal : UIPanel {
    [UILabel]$PromptLabel
    [UITextInput]$QueryInput
    [UIList]$ResultsList
    [UILabel]$StatusLabel
    [ScriptBlock]$OnSubmitQuery
    [ScriptBlock]$OnSelectResult
    [ScriptBlock]$OnCancel

    UIPodcastSubscribeModal(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) : base() {
        [Int]$ModalWidth  = [Math]::Clamp(($LayoutWidth - 8), 64, 78)
        [Int]$ModalHeight = [Math]::Clamp(($LayoutHeight - 6), 14, 18)
        [Int]$TopRow      = [Math]::Max(3, [Int][Math]::Floor(($LayoutHeight - $ModalHeight) / 2))
        [Int]$LeftCol     = [Math]::Max(2, [Int][Math]::Floor(($LayoutWidth - $ModalWidth) / 2))

        $this.LeftTop     = [ATCoordinates]::new($TopRow, $LeftCol)
        $this.RightBottom = [ATCoordinates]::new(($TopRow + $ModalHeight), ($LeftCol + $ModalWidth))

        $this.UpdateDimensions()
        $this.SetupTitle('Subscribe Podcast', [ColorLibrary]::BoomboxModalBorder)
        $this.SetBorderColor([ColorLibrary]::BoomboxModalBorder)

        [UIPodcastSubscribeModal]$SelfModal = $this
        [Int]$InnerWidth                    = [Math]::Max(20, ($this.Width - 4))
        [Int]$InputVisibleWidth             = [Math]::Max(18, ($this.Width - 8))
        [Int]$ListRows                      = [Math]::Max(4, ($ModalHeight - 7))

        $this.PromptLabel = [UILabel]::new(
            'Enter RSS feed URL (http://...) or search term:',
            [ATCoordinates]::new(($TopRow + 2), ($LeftCol + 2)),
            [ColorLibrary]::TextActiveColor,
            $InnerWidth
        )

        $this.QueryInput = [UITextInput]::new(
            'https://example.com/feed.xml or podcast name...',
            [ATCoordinates]::new(($TopRow + 3), ($LeftCol + 2)),
            512,
            '',
            $InputVisibleWidth
        )
        $this.QueryInput.OnSubmit = {
            Param(
                [Context]$SubmitContext
            )

            If($null -NE $SelfModal.OnSubmitQuery) {
                $SelfModal.OnSubmitQuery.Invoke($SelfModal.QueryInput.Text, $SubmitContext)
            }
        }.GetNewClosure()

        $this.ResultsList = [UIList]::new(
            [ATCoordinates]::new(($TopRow + 5), ($LeftCol + 2)),
            $null,
            $ListRows
        )
        $this.ResultsList.SetMaxDisplayWidth($InnerWidth)
        $this.ResultsList.OnActivate = {
            Param(
                [UIList]$SourceList,
                [Context]$ActionContext
            )

            [UIListItem]$Item = $SourceList.GetSelectedItem()

            If(($null -NE $Item) -AND ($null -NE $SelfModal.OnSelectResult)) {
                [MMPodcastSearchResult]$SearchRes = $Item.Tag -AS [MMPodcastSearchResult]

                If($null -NE $SearchRes) {
                    $SelfModal.OnSelectResult.Invoke($SearchRes, $ActionContext)
                }
            }
        }.GetNewClosure()

        $this.StatusLabel = [UILabel]::new(
            '',
            [ATCoordinates]::new(($TopRow + $ModalHeight - 1), ($LeftCol + 2)),
            [ColorLibrary]::BoomboxFooterStatus,
            $InnerWidth
        )

        $this.OnSubmitQuery  = $null
        $this.OnSelectResult = $null
        $this.OnCancel       = $null

        $this.UiElementListing[0] = $this.PromptLabel
        $this.UiElementListing[1] = $this.QueryInput
        $this.UiElementListing[2] = $this.ResultsList
        $this.UiElementListing[3] = $this.StatusLabel
    }

    [Void]Resize(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) {
        [Int]$ModalWidth  = [Math]::Clamp(($LayoutWidth - 8), 64, 78)
        [Int]$ModalHeight = [Math]::Clamp(($LayoutHeight - 6), 14, 18)
        [Int]$TopRow      = [Math]::Max(3, [Int][Math]::Floor(($LayoutHeight - $ModalHeight) / 2))
        [Int]$LeftCol     = [Math]::Max(2, [Int][Math]::Floor(($LayoutWidth - $ModalWidth) / 2))

        $this.SetBounds([ATCoordinates]::new($TopRow, $LeftCol), [ATCoordinates]::new(($TopRow + $ModalHeight), ($LeftCol + $ModalWidth)))

        [Int]$InnerWidth        = [Math]::Max(20, ($this.Width - 4))
        [Int]$InputVisibleWidth = [Math]::Max(18, ($this.Width - 8))
        [Int]$ListRows          = [Math]::Max(4, ($ModalHeight - 7))

        $this.PromptLabel.SetLayout([ATCoordinates]::new(($TopRow + 2), ($LeftCol + 2)), $InnerWidth)
        $this.QueryInput.SetLayout([ATCoordinates]::new(($TopRow + 3), ($LeftCol + 2)), $InputVisibleWidth)
        $this.ResultsList.SetLayout([ATCoordinates]::new(($TopRow + 5), ($LeftCol + 2)), $ListRows, $InnerWidth)
        $this.StatusLabel.SetLayout([ATCoordinates]::new(($TopRow + $ModalHeight - 1), ($LeftCol + 2)), $InnerWidth)

        $this.InteriorClearDirty = $true
        $this.SetAllElementsDirty()
    }

    [Void]ResetModal() {
        $this.QueryInput.SetTextAndMoveEnd('')
        $this.ResultsList.ClearItems()
        $this.StatusLabel.SetActiveColor([ColorLibrary]::BoomboxFooterStatus)
        $this.StatusLabel.SetText('Enter RSS URL or keywords, then press Enter (Esc to cancel)')
        $this.SetAllElementsDirty()
    }

    [Void]SetInfoStatus(
        [String]$StatusText
    ) {
        $this.StatusLabel.SetActiveColor([ColorLibrary]::BoomboxFooterStatus)
        $this.StatusLabel.SetText($StatusText)
        $this.StatusLabel.Dirty = $true
    }

    [Void]SetErrorStatus(
        [String]$ErrorText
    ) {
        $this.StatusLabel.SetActiveColor([ColorLibrary]::BoomboxFooterError)
        $this.StatusLabel.SetText($ErrorText)
        $this.StatusLabel.Dirty = $true
    }

    [Void]SetSearchResults(
        [List[MMPodcastSearchResult]]$Results,
        [String]$Query
    ) {
        $this.ResultsList.ClearItems()

        If(($null -EQ $Results) -OR ($Results.Count -EQ 0)) {
            $this.SetInfoStatus("No podcast results found for '$($Query)'")

            Return
        }

        Foreach($Res in $Results) {
            [String]$AuthorPart = ($Res.Author.Length -GT 0) ? " - $($Res.Author)" : ''
            [String]$EpPart     = ($Res.EpisodeCount -GT 0) ? " [$($Res.EpisodeCount) ep]" : ''
            [String]$Label      = "$($Res.Title)$($AuthorPart)$($EpPart)"
            [UIListItem]$Item   = [UIListItem]::new($Label, [ATCoordinates]::new(1, 1), $Res)

            $this.ResultsList.AddItem($Item)
        }

        $this.ResultsList.SelectIndex(0)
        $this.SetInfoStatus("Found $($Results.Count) show(s); press Tab/Down + Enter to subscribe")
        $this.SetAllElementsDirty()
    }
}
