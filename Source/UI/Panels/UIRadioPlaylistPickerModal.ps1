using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# UI RADIO PLAYLIST PICKER MODAL
#
# CENTERED MODAL FILE PICKER STARTING IN CWD THAT FILTERS DIRECTORY ENTRIES TO
# SUBDIRECTORIES AND SUPPORTED RADIO PLAYLIST FILES (.M3U/.M3U8/.PLS/.WPL).
#
###############################################################################

Class UIRadioPlaylistPickerModal : UIPanel {
    [UILabel]$PathLabel
    [UIList]$FileList
    [UILabel]$ErrorLabel
    [UILabel]$HintLabel
    [Int]$ListDisplayWidth
    [String]$LastRenderedPath
    [Int]$LastPlaylistCount
    [ScriptBlock]$OnEntryActivated
    [ScriptBlock]$OnCancel

    UIRadioPlaylistPickerModal(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) : base() {
        [Hashtable]$Bounds      = $this.ComputeModalBounds($LayoutWidth, $LayoutHeight)
        $this.LeftTop           = [ATCoordinates]::new($Bounds.TopRow, $Bounds.LeftCol)
        $this.RightBottom       = [ATCoordinates]::new($Bounds.BottomRow, $Bounds.RightCol)
        $this.ListDisplayWidth  = $Bounds.InnerWidth
        $this.LastRenderedPath  = ''
        $this.LastPlaylistCount = 0
        $this.OnEntryActivated  = $null
        $this.OnCancel          = $null

        $this.UpdateDimensions()
        $this.SetupTitle('Load Radio Playlist', [ColorLibrary]::BoomboxModalBorder)
        $this.SetBorderColor([ColorLibrary]::BoomboxModalBorder)

        [UIRadioPlaylistPickerModal]$SelfModal = $this
        [Int]$TopRow                           = $Bounds.TopRow
        [Int]$BottomRow                        = $Bounds.BottomRow
        [Int]$ContentCol                       = $Bounds.ContentCol
        [Int]$InnerWidth                       = $Bounds.InnerWidth
        [Int]$VisibleRows                      = $Bounds.VisibleRows

        $this.PathLabel = [UILabel]::new(
            '',
            [ATCoordinates]::new(($TopRow + 1), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            $InnerWidth
        )

        $this.FileList = [UIList]::new(
            [ATCoordinates]::new(($TopRow + 2), $ContentCol),
            $null,
            $VisibleRows
        )
        $this.FileList.SetMaxDisplayWidth($InnerWidth)
        $this.FileList.OnActivate = {
            Param(
                [UIList]$SourceList,
                [Context]$ActionContext
            )

            [MMDirectoryEntry]$SelectedEntry = $SelfModal.GetSelectedEntry()

            If(($null -NE $SelectedEntry) -AND ($null -NE $SelfModal.OnEntryActivated)) {
                $SelfModal.OnEntryActivated.Invoke($SelectedEntry, $ActionContext)
            }
        }.GetNewClosure()
        $this.FileList.OnSelectionChanged = {
            Param(
                [UIList]$SourceList
            )

            If($SelfModal.ErrorLabel.RawText.Length -GT 0) {
                $SelfModal.ClearError()
            }
        }.GetNewClosure()

        $this.ErrorLabel = [UILabel]::new(
            '',
            [ATCoordinates]::new(($BottomRow - 2), $ContentCol),
            [ColorLibrary]::BoomboxFooterError,
            $InnerWidth
        )

        $this.HintLabel = [UILabel]::new(
            'Enter: Open/Load  Backspace: Up  Esc: Cancel',
            [ATCoordinates]::new(($BottomRow - 1), $ContentCol),
            [ColorLibrary]::BoomboxFooterHint,
            $InnerWidth
        )

        $this.UiElementListing[0] = $this.PathLabel
        $this.UiElementListing[1] = $this.FileList
        $this.UiElementListing[2] = $this.ErrorLabel
        $this.UiElementListing[3] = $this.HintLabel
    }

    [Hashtable]ComputeModalBounds(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) {
        [Int]$ModalWidth  = [Math]::Clamp(($LayoutWidth - 10), 58, 78)
        [Int]$ModalHeight = [Math]::Clamp(($LayoutHeight - 8), 14, 18)
        [Int]$MaxTopRow   = [Math]::Max(2, ($LayoutHeight - 1 - $ModalHeight))
        [Int]$RawTopRow   = [Int][Math]::Floor(($LayoutHeight - $ModalHeight) / 2)
        [Int]$TopRow      = [Math]::Clamp($RawTopRow, 2, $MaxTopRow)
        [Int]$LeftCol     = [Math]::Max(2, [Int][Math]::Floor(($LayoutWidth - $ModalWidth) / 2))
        [Int]$BottomRow   = $TopRow + $ModalHeight
        [Int]$RightCol    = $LeftCol + $ModalWidth
        [Int]$InnerWidth  = [Math]::Max(20, ($ModalWidth - 3))
        [Int]$VisibleRows = [Math]::Max(4, ($ModalHeight - 4))

        Return @{
            Width       = $ModalWidth
            Height      = $ModalHeight
            TopRow      = $TopRow
            LeftCol     = $LeftCol
            BottomRow   = $BottomRow
            RightCol    = $RightCol
            InnerWidth  = $InnerWidth
            VisibleRows = $VisibleRows
            ContentCol  = ($LeftCol + 2)
        }
    }

    [Void]Resize(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) {
        [Hashtable]$Bounds     = $this.ComputeModalBounds($LayoutWidth, $LayoutHeight)
        [Int]$TopRow           = $Bounds.TopRow
        [Int]$BottomRow        = $Bounds.BottomRow
        [Int]$ContentCol       = $Bounds.ContentCol
        [Int]$InnerWidth       = $Bounds.InnerWidth
        [Int]$VisibleRows      = $Bounds.VisibleRows
        $this.ListDisplayWidth = $InnerWidth

        $this.SetBounds([ATCoordinates]::new($TopRow, $Bounds.LeftCol), [ATCoordinates]::new($BottomRow, $Bounds.RightCol))
        $this.PathLabel.SetLayout([ATCoordinates]::new(($TopRow + 1), $ContentCol), $InnerWidth)
        $this.FileList.SetLayout([ATCoordinates]::new(($TopRow + 2), $ContentCol), $VisibleRows, $InnerWidth)
        $this.ErrorLabel.SetLayout([ATCoordinates]::new(($BottomRow - 2), $ContentCol), $InnerWidth)
        $this.HintLabel.SetLayout([ATCoordinates]::new(($BottomRow - 1), $ContentCol), $InnerWidth)

        If($this.LastRenderedPath.Length -GT 0) {
            $this.UpdatePathHeader($this.LastRenderedPath, $this.LastPlaylistCount)
        }

        $this.InteriorClearDirty          = $true
        $this.FileList.ViewportBlankDirty = $true

        $this.SetAllElementsDirty()
    }

    [Void]UpdatePathHeader(
        [String]$DirectoryPath,
        [Int]$PlaylistCount
    ) {
        [String]$CompactPath = Format-CompactDirectoryPath $DirectoryPath
        [String]$CountSuffix = ($PlaylistCount -EQ 1) ? ' (1 playlist)' : " ($($PlaylistCount) playlists)"
        [Int]$MaxPathLen     = [Math]::Max(10, ($this.ListDisplayWidth - $CountSuffix.Length))
        [String]$ClippedPath = Format-TruncatedText $CompactPath $MaxPathLen

        $this.PathLabel.SetText("$($ClippedPath)$($CountSuffix)")
    }

    [MMDirectoryEntry]GetSelectedEntry() {
        [UIListItem]$SelectedItem = $this.FileList.GetSelectedItem()

        If($null -NE $SelectedItem) {
            Return ($SelectedItem.Tag -AS [MMDirectoryEntry])
        }

        Return $null
    }

    [Void]SyncFromService(
        [MMDirectoryService]$DirService
    ) {
        If($null -EQ $DirService) {
            Return
        }

        [Int]$PreviousIndex     = $this.FileList.SelectedIndex
        [Int]$PlaylistCount     = $DirService.GetPlaylistFileCount()
        $this.LastPlaylistCount = $PlaylistCount

        $this.UpdatePathHeader($DirService.CurrentPath, $PlaylistCount)
        $this.ClearError()
        $this.FileList.ClearItems()

        Foreach($Entry in $DirService.Entries) {
            [UIListItem]$Item = [UIListItem]::new($Entry.DisplayLabel, [ATCoordinates]::new(1, 1), $Entry)

            Switch($Entry.EntryType) {
                ([DirectoryEntryType]::ParentDirectory) {
                    $Item.SetCustomActiveColor([ColorLibrary]::BoomboxParentDirEntry)

                    Break
                }

                ([DirectoryEntryType]::Directory) {
                    $Item.SetCustomActiveColor([ColorLibrary]::BoomboxDirEntry)

                    Break
                }

                Default {
                    $Item.SetCustomActiveColor([ColorLibrary]::BoomboxPlaylistFileEntry)

                    Break
                }
            }

            $this.FileList.AddItem($Item)
        }

        If($this.FileList.Items.Count -GT 0) {
            [Boolean]$SamePath = [String]::Equals($DirService.CurrentPath, $this.LastRenderedPath, [StringComparison]::OrdinalIgnoreCase)
            [Int]$RestoredIdx  = (($SamePath -EQ $true) -AND ($PreviousIndex -GE 0)) ? [Math]::Clamp($PreviousIndex, 0, ($this.FileList.Items.Count - 1)) : 0
            $this.FileList.SelectIndex($RestoredIdx)
        }

        $this.LastRenderedPath            = $DirService.CurrentPath
        $this.FileList.ViewportBlankDirty = $true
        $this.Dirty                       = $true
    }

    [Void]SetError(
        [String]$ErrorText
    ) {
        [String]$SafeError = ($null -EQ $ErrorText) ? '' : $ErrorText
        $this.ErrorLabel.SetText($SafeError)
        $this.ErrorLabel.Dirty = $true
    }

    [Void]ClearError() {
        If($this.ErrorLabel.RawText.Length -GT 0) {
            $this.ErrorLabel.SetText('')
            $this.ErrorLabel.Dirty = $true
        }
    }

    [Void]MarkAllDirtyForThemeChange() {
        $this.SetupTitle('Load Radio Playlist', [ColorLibrary]::BoomboxModalBorder)
        $this.SetBorderColor([ColorLibrary]::BoomboxModalBorder)
        $this.PathLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.ErrorLabel.SetActiveColor([ColorLibrary]::BoomboxFooterError)
        $this.HintLabel.SetActiveColor([ColorLibrary]::BoomboxFooterHint)

        $this.InteriorClearDirty          = $true
        $this.FileList.ViewportBlankDirty = $true

        $this.SetAllElementsDirty()
    }
}
