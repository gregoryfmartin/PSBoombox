using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI QUIT CONFIRM MODAL
#
# CENTERED CONFIRMATION DIALOG INTERCEPTING QUIT REQUESTS WHEN ENABLED,
# OFFERING EXPLICIT QUIT / CANCEL BUTTONS AND Y / N / ESC SHORTCUTS.
#
###############################################################################

Class UIQuitConfirmModal : UIPanel {
    [UILabel]$PromptLabel
    [UILabel]$HintLabel
    [UIButton]$QuitButton
    [UIButton]$CancelButton
    [ScriptBlock]$OnConfirmQuit
    [ScriptBlock]$OnCancelQuit

    UIQuitConfirmModal(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) : base() {
        [Hashtable]$Bounds = $this.ComputeModalBounds($LayoutWidth, $LayoutHeight)

        $this.LeftTop       = [ATCoordinates]::new($Bounds.TopRow, $Bounds.LeftCol)
        $this.RightBottom   = [ATCoordinates]::new($Bounds.BottomRow, $Bounds.RightCol)
        $this.OnConfirmQuit = $null
        $this.OnCancelQuit  = $null

        $this.UpdateDimensions()
        $this.SetupTitle('Quit PSBoombox?', [ColorLibrary]::BoomboxModalBorder)
        $this.SetBorderColor([ColorLibrary]::BoomboxModalBorder)

        [UIQuitConfirmModal]$SelfModal = $this
        [Int]$TopRow                   = $Bounds.TopRow
        [Int]$LeftCol                  = $Bounds.LeftCol
        [Int]$InnerWidth               = $Bounds.InnerWidth

        $this.PromptLabel = [UILabel]::new(
            'Are you sure you want to quit PSBoombox?',
            [ATCoordinates]::new(($TopRow + 2), ($LeftCol + 2)),
            [ColorLibrary]::TextActiveColor,
            $InnerWidth
        )

        $this.HintLabel = [UILabel]::new(
            'Playback will stop and the session will close.',
            [ATCoordinates]::new(($TopRow + 3), ($LeftCol + 2)),
            [ColorLibrary]::BoomboxFooterHint,
            $InnerWidth
        )

        $this.QuitButton = [UIButton]::new(
            'Quit',
            [ATCoordinates]::new(($TopRow + 5), ($LeftCol + 2)),
            {
                Param(
                    [Context]$ActionContext
                )

                If($null -NE $SelfModal.OnConfirmQuit) {
                    $SelfModal.OnConfirmQuit.Invoke($ActionContext)
                }
            }.GetNewClosure()
        )

        $this.CancelButton = [UIButton]::new(
            'Cancel',
            [ATCoordinates]::new(($TopRow + 5), ($LeftCol + 12)),
            {
                Param(
                    [Context]$ActionContext
                )

                If($null -NE $SelfModal.OnCancelQuit) {
                    $SelfModal.OnCancelQuit.Invoke($ActionContext)
                }
            }.GetNewClosure()
        )

        $this.UiElementListing[0] = $this.PromptLabel
        $this.UiElementListing[1] = $this.HintLabel
        $this.UiElementListing[2] = $this.QuitButton
        $this.UiElementListing[3] = $this.CancelButton
    }

    [Hashtable]ComputeModalBounds(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) {
        [Int]$ModalWidth  = [Math]::Clamp(($LayoutWidth - 16), 46, 56)
        [Int]$ModalHeight = 7
        [Int]$TopRow      = [Math]::Max(3, [Int][Math]::Floor(($LayoutHeight - $ModalHeight) / 2))
        [Int]$LeftCol     = [Math]::Max(3, [Int][Math]::Floor(($LayoutWidth - $ModalWidth) / 2))
        [Int]$InnerWidth  = [Math]::Max(20, ($ModalWidth - 3))

        Return @{
            Width      = $ModalWidth
            Height     = $ModalHeight
            TopRow     = $TopRow
            LeftCol    = $LeftCol
            BottomRow  = ($TopRow + $ModalHeight)
            RightCol   = ($LeftCol + $ModalWidth)
            InnerWidth = $InnerWidth
        }
    }

    [Void]Resize(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) {
        [Hashtable]$Bounds = $this.ComputeModalBounds($LayoutWidth, $LayoutHeight)

        $this.SetBounds(
            [ATCoordinates]::new($Bounds.TopRow, $Bounds.LeftCol),
            [ATCoordinates]::new($Bounds.BottomRow, $Bounds.RightCol)
        )

        [Int]$TopRow     = $Bounds.TopRow
        [Int]$LeftCol    = $Bounds.LeftCol
        [Int]$InnerWidth = $Bounds.InnerWidth

        $this.PromptLabel.SetLayout([ATCoordinates]::new(($TopRow + 2), ($LeftCol + 2)), $InnerWidth)
        $this.HintLabel.SetLayout([ATCoordinates]::new(($TopRow + 3), ($LeftCol + 2)), $InnerWidth)
        $this.QuitButton.SetCoordinates([ATCoordinates]::new(($TopRow + 5), ($LeftCol + 2)))
        $this.CancelButton.SetCoordinates([ATCoordinates]::new(($TopRow + 5), ($LeftCol + 12)))

        $this.MarkAllDirtyForThemeChange()
    }

    [Void]MarkAllDirtyForThemeChange() {
        $this.SetBorderColor([ColorLibrary]::BoomboxModalBorder)
        $this.SetupTitle('Quit PSBoombox?', [ColorLibrary]::BoomboxModalBorder)
        $this.PromptLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.HintLabel.SetActiveColor([ColorLibrary]::BoomboxFooterHint)

        $this.InteriorClearDirty = $true

        $this.SetAllElementsDirty()
    }

    [Void]OpenPrompt(
        [Context]$Context
    ) {
        $this.OpenPrompt($Context, $false, 0)
    }

    [Void]OpenPrompt(
        [Context]$Context,
        [Boolean]$RadioOnAir,
        [Int]$ListenerCount
    ) {
        If($RadioOnAir -EQ $true) {
            $this.HintLabel.SetText("Radio is ON-AIR ($($ListenerCount) listener(s)) and will stop.")
        } Else {
            $this.HintLabel.SetText('Playback will stop and the session will close.')
        }

        $this.Activate($Context)
        $this.MarkAllDirtyForThemeChange()
        $this.FocusElementByKey(3, $Context)
    }

    [Boolean]HandleModalKey(
        [ConsoleKeyInfo]$KeyInfo,
        [Context]$Context
    ) {
        If($KeyInfo.Key -EQ [ConsoleKey]::Y) {
            If($null -NE $this.OnConfirmQuit) {
                $this.OnConfirmQuit.Invoke($Context)
            }

            Return $false
        }

        If(($KeyInfo.Key -EQ [ConsoleKey]::N) -OR ($KeyInfo.Key -EQ [ConsoleKey]::Escape)) {
            If($null -NE $this.OnCancelQuit) {
                $this.OnCancelQuit.Invoke($Context)
            }

            Return $false
        }

        If(($KeyInfo.Key -EQ [ConsoleKey]::Tab) -OR ($KeyInfo.Key -EQ [ConsoleKey]::LeftArrow) -OR ($KeyInfo.Key -EQ [ConsoleKey]::RightArrow)) {
            [Int]$NextKey = ($this.ActiveIndex -EQ 2) ? 3 : 2
            $this.FocusElementByKey($NextKey, $Context)

            Return $true
        }

        If(($KeyInfo.Key -EQ [ConsoleKey]::Enter) -OR ($KeyInfo.Key -EQ [ConsoleKey]::Spacebar)) {
            [UIButton]$TargetBtn = ($this.ActiveIndex -EQ 2) ? $this.QuitButton : $this.CancelButton
            $TargetBtn.Invoke($Context)

            Return $false
        }

        Return $true
    }
}
