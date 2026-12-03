using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# UI OPTIONS MODAL
#
# CENTERED TABBED MODAL DIALOG PROVIDING GENERAL AND PODCAST SETTINGS WITH
# EXPLICIT SAVE / CANCEL BUTTONS AND IN-MODAL DOWNLOAD RELOCATION PROMPT.
#
###############################################################################

Class UIOptionsModal : UITabContainer {
    [UIPanel]$GeneralPanel
    [UICheckbox]$BurntToastCheckbox
    [UILabel]$BurntToastHintLabel
    [UICheckbox]$PromptToQuitCheckbox
    [UILabel]$PromptToQuitHintLabel

    [UIPanel]$PodcastsPanel
    [UICheckbox]$RefreshStartupCheckbox
    [UILabel]$RetentionLabel
    [UINumberSpinner]$RetentionSpinner
    [UILabel]$RetentionUnitLabel
    [UILabel]$DownloadDirLabel
    [UITextInput]$DownloadDirInput
    [UILabel]$DefaultDirHintLabel

    [UILabel]$ErrorLabel
    [UIButton]$SaveButton
    [UIButton]$CancelButton

    [Boolean]$IsRelocationPromptActive
    [UILabel]$RelocateHeaderLabel
    [UILabel]$RelocateLine1Label
    [UILabel]$RelocateLine2Label
    [UILabel]$RelocateLine3Label
    [UILabel]$RelocateLine4Label
    [UIButton]$RelocateMoveButton
    [UIButton]$RelocateLeaveButton
    [UIButton]$RelocateBackButton

    [Hashtable]$PendingDraft
    [String]$PendingOldDir
    [String]$PendingNewDir
    [Int]$PendingFileCount
    [String]$FocusedTarget
    [String]$DefaultDownloadPathDisplay

    [ScriptBlock]$OnSaveRequested
    [ScriptBlock]$OnCancelRequested
    [ScriptBlock]$OnRelocationDecision

    UIOptionsModal(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) : base() {
        $this.IsRelocationPromptActive   = $false
        $this.PendingDraft               = $null
        $this.PendingOldDir              = ''
        $this.PendingNewDir              = ''
        $this.PendingFileCount           = 0
        $this.FocusedTarget              = 'TabControl:0'
        $this.DefaultDownloadPathDisplay = ''
        $this.OnSaveRequested            = $null
        $this.OnCancelRequested          = $null
        $this.OnRelocationDecision       = $null

        [Hashtable]$Bounds = $this.ComputeModalBounds($LayoutWidth, $LayoutHeight)

        $this.SetBounds(
            [ATCoordinates]::new($Bounds.TopRow, $Bounds.LeftCol),
            [ATCoordinates]::new($Bounds.BottomRow, $Bounds.RightCol)
        )
        $this.SetupTitle('Options', [ColorLibrary]::BoomboxModalBorder)
        $this.SetBorderColor([ColorLibrary]::BoomboxModalBorder)

        [UIOptionsModal]$SelfModal = $this
        [Int]$TopRow               = $Bounds.TopRow
        [Int]$ContentCol           = $Bounds.ContentCol
        [Int]$InnerWidth           = $Bounds.InnerWidth
        [Int]$InputVisibleWidth    = [Math]::Max(16, ($InnerWidth - 4))
        [Int]$UnitWidth            = [Math]::Max(12, ($InnerWidth - 33))

        # TAB 0: GENERAL
        $this.GeneralPanel       = [UIPanel]::new()
        $this.BurntToastCheckbox = [UICheckbox]::new(
            'Enable BurntToast desktop notifications',
            [ATCoordinates]::new(($TopRow + 2), $ContentCol)
        )
        $this.BurntToastHintLabel = [UILabel]::new(
            'Show Windows toast notifications when playback starts or changes.',
            [ATCoordinates]::new(($TopRow + 3), ($ContentCol + 4)),
            [ColorLibrary]::BoomboxFooterHint,
            [Math]::Max(16, ($InnerWidth - 4))
        )
        $this.PromptToQuitCheckbox = [UICheckbox]::new(
            'Prompt before quitting',
            [ATCoordinates]::new(($TopRow + 5), $ContentCol)
        )
        $this.PromptToQuitHintLabel = [UILabel]::new(
            'Ask for confirmation before closing PSBoombox.',
            [ATCoordinates]::new(($TopRow + 6), ($ContentCol + 4)),
            [ColorLibrary]::BoomboxFooterHint,
            [Math]::Max(16, ($InnerWidth - 4))
        )

        $this.GeneralPanel.UiElementListing[0] = $this.BurntToastCheckbox
        $this.GeneralPanel.UiElementListing[1] = $this.BurntToastHintLabel
        $this.GeneralPanel.UiElementListing[2] = $this.PromptToQuitCheckbox
        $this.GeneralPanel.UiElementListing[3] = $this.PromptToQuitHintLabel

        # TAB 1: PODCASTS
        $this.PodcastsPanel          = [UIPanel]::new()
        $this.RefreshStartupCheckbox = [UICheckbox]::new(
            'Refresh podcast feeds on program start',
            [ATCoordinates]::new(($TopRow + 2), $ContentCol)
        )
        $this.RetentionLabel = [UILabel]::new(
            'Keep completed downloads:',
            [ATCoordinates]::new(($TopRow + 4), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            25
        )
        $this.RetentionSpinner = [UINumberSpinner]::new(
            [ATCoordinates]::new(($TopRow + 4), ($ContentCol + 26)),
            [PBConfigService]::DefaultPodcastRetentionDays,
            [PBConfigService]::MinPodcastRetentionDays,
            [PBConfigService]::MaxPodcastRetentionDays,
            1
        )
        $this.RetentionUnitLabel = [UILabel]::new(
            'days',
            [ATCoordinates]::new(($TopRow + 4), ($ContentCol + 33)),
            [ColorLibrary]::BoomboxFooterHint,
            $UnitWidth
        )
        $this.RetentionSpinner.OnValueChanged = {
            Param(
                [UINumberSpinner]$ChangedSpinner
            )

            $SelfModal.UpdateRetentionUnitLabel()
        }.GetNewClosure()

        $this.DownloadDirLabel = [UILabel]::new(
            'Podcast download directory (clear for default):',
            [ATCoordinates]::new(($TopRow + 6), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            $InnerWidth
        )
        $this.DownloadDirInput = [UITextInput]::new(
            'Default podcast download directory...',
            [ATCoordinates]::new(($TopRow + 7), $ContentCol),
            260,
            '',
            $InputVisibleWidth
        )
        $this.DownloadDirInput.OnSubmit = {
            Param(
                [Context]$SubmitContext
            )

            $SelfModal.RequestSave($SubmitContext)
        }.GetNewClosure()

        $this.DefaultDirHintLabel = [UILabel]::new(
            '',
            [ATCoordinates]::new(($TopRow + 8), $ContentCol),
            [ColorLibrary]::BoomboxFooterHint,
            $InnerWidth
        )

        $this.PodcastsPanel.UiElementListing[0] = $this.RefreshStartupCheckbox
        $this.PodcastsPanel.UiElementListing[1] = $this.RetentionLabel
        $this.PodcastsPanel.UiElementListing[2] = $this.RetentionSpinner
        $this.PodcastsPanel.UiElementListing[3] = $this.RetentionUnitLabel
        $this.PodcastsPanel.UiElementListing[4] = $this.DownloadDirLabel
        $this.PodcastsPanel.UiElementListing[5] = $this.DownloadDirInput
        $this.PodcastsPanel.UiElementListing[6] = $this.DefaultDirHintLabel

        $null = $this.AddTab('General', $this.GeneralPanel)
        $null = $this.AddTab('Podcasts', $this.PodcastsPanel)

        # SHARED BOTTOM CONTROLS
        $this.ErrorLabel = [UILabel]::new(
            '',
            [ATCoordinates]::new(($TopRow + 10), $ContentCol),
            [ColorLibrary]::BoomboxFooterError,
            $InnerWidth
        )
        $this.SaveButton = [UIButton]::new(
            'Save',
            [ATCoordinates]::new(($TopRow + 12), $ContentCol),
            {
                Param(
                    [Context]$ActionContext
                )

                $SelfModal.RequestSave($ActionContext)
            }.GetNewClosure()
        )
        $this.CancelButton = [UIButton]::new(
            'Cancel',
            [ATCoordinates]::new(($TopRow + 12), ($ContentCol + 10)),
            {
                Param(
                    [Context]$ActionContext
                )

                If($null -NE $SelfModal.OnCancelRequested) {
                    $SelfModal.OnCancelRequested.Invoke($ActionContext)
                }
            }.GetNewClosure()
        )

        # RELOCATION CONFIRMATION PROMPT CONTROLS
        $this.RelocateHeaderLabel = [UILabel]::new(
            'Existing Managed Podcasts Found',
            [ATCoordinates]::new(($TopRow + 2), $ContentCol),
            [ColorLibrary]::BoomboxWarningTitle,
            $InnerWidth
        )
        $this.RelocateLine1Label = [UILabel]::new(
            '',
            [ATCoordinates]::new(($TopRow + 4), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            $InnerWidth
        )
        $this.RelocateLine2Label = [UILabel]::new(
            '',
            [ATCoordinates]::new(($TopRow + 5), $ContentCol),
            [ColorLibrary]::BoomboxFooterHint,
            $InnerWidth
        )
        $this.RelocateLine3Label = [UILabel]::new(
            '',
            [ATCoordinates]::new(($TopRow + 6), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            $InnerWidth
        )
        $this.RelocateLine4Label = [UILabel]::new(
            '',
            [ATCoordinates]::new(($TopRow + 8), $ContentCol),
            [ColorLibrary]::BoomboxWarningTitle,
            $InnerWidth
        )
        $this.RelocateMoveButton = [UIButton]::new(
            'Move Files',
            [ATCoordinates]::new(($TopRow + 12), $ContentCol),
            {
                Param(
                    [Context]$ActionContext
                )

                $SelfModal.SubmitRelocationDecision('Move', $ActionContext)
            }.GetNewClosure()
        )
        $this.RelocateLeaveButton = [UIButton]::new(
            'Leave Orphaned',
            [ATCoordinates]::new(($TopRow + 12), ($ContentCol + 16)),
            {
                Param(
                    [Context]$ActionContext
                )

                $SelfModal.SubmitRelocationDecision('Leave', $ActionContext)
            }.GetNewClosure()
        )
        $this.RelocateBackButton = [UIButton]::new(
            'Back',
            [ATCoordinates]::new(($TopRow + 12), ($ContentCol + 36)),
            {
                Param(
                    [Context]$ActionContext
                )

                $SelfModal.ExitRelocationPrompt($ActionContext)
            }.GetNewClosure()
        )
    }

    [Hashtable]ComputeModalBounds(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) {
        [Int]$ModalWidth  = [Math]::Clamp(($LayoutWidth - 6), 68, 76)
        [Int]$ModalHeight = 14
        [Int]$MaxTopRow   = [Math]::Max(4, ($LayoutHeight - 2 - $ModalHeight))
        [Int]$RawTopRow   = [Int][Math]::Floor(($LayoutHeight - $ModalHeight) / 2)
        [Int]$TopRow      = [Math]::Clamp($RawTopRow, 4, $MaxTopRow)
        [Int]$LeftCol     = [Math]::Max(2, [Int][Math]::Floor(($LayoutWidth - $ModalWidth) / 2))
        [Int]$BottomRow   = $TopRow + $ModalHeight
        [Int]$RightCol    = $LeftCol + $ModalWidth
        [Int]$InnerWidth  = [Math]::Max(20, ($ModalWidth - 3))

        Return @{
            Width      = $ModalWidth
            Height     = $ModalHeight
            TopRow     = $TopRow
            LeftCol    = $LeftCol
            BottomRow  = $BottomRow
            RightCol   = $RightCol
            InnerWidth = $InnerWidth
            ContentCol = ($LeftCol + 2)
        }
    }

    [Void]Resize(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) {
        [Hashtable]$Bounds = $this.ComputeModalBounds($LayoutWidth, $LayoutHeight)

        ([UITabContainer]$this).Resize(
            [ATCoordinates]::new($Bounds.TopRow, $Bounds.LeftCol),
            [ATCoordinates]::new($Bounds.BottomRow, $Bounds.RightCol)
        )

        [Int]$TopRow            = $Bounds.TopRow
        [Int]$ContentCol        = $Bounds.ContentCol
        [Int]$InnerWidth        = $Bounds.InnerWidth
        [Int]$InputVisibleWidth = [Math]::Max(16, ($InnerWidth - 4))
        [Int]$UnitWidth         = [Math]::Max(12, ($InnerWidth - 33))

        $this.BurntToastCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 2), $ContentCol))
        $this.BurntToastHintLabel.SetLayout([ATCoordinates]::new(($TopRow + 3), ($ContentCol + 4)), [Math]::Max(16, ($InnerWidth - 4)))
        $this.PromptToQuitCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 5), $ContentCol))
        $this.PromptToQuitHintLabel.SetLayout([ATCoordinates]::new(($TopRow + 6), ($ContentCol + 4)), [Math]::Max(16, ($InnerWidth - 4)))

        $this.RefreshStartupCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 2), $ContentCol))
        $this.RetentionLabel.SetLayout([ATCoordinates]::new(($TopRow + 4), $ContentCol), 25)
        $this.RetentionSpinner.SetCoordinates([ATCoordinates]::new(($TopRow + 4), ($ContentCol + 26)))
        $this.RetentionUnitLabel.SetLayout([ATCoordinates]::new(($TopRow + 4), ($ContentCol + 33)), $UnitWidth)
        $this.DownloadDirLabel.SetLayout([ATCoordinates]::new(($TopRow + 6), $ContentCol), $InnerWidth)
        $this.DownloadDirInput.SetLayout([ATCoordinates]::new(($TopRow + 7), $ContentCol), $InputVisibleWidth)
        $this.DefaultDirHintLabel.SetLayout([ATCoordinates]::new(($TopRow + 8), $ContentCol), $InnerWidth)

        $this.ErrorLabel.SetLayout([ATCoordinates]::new(($TopRow + 10), $ContentCol), $InnerWidth)
        $this.SaveButton.SetCoordinates([ATCoordinates]::new(($TopRow + 12), $ContentCol))
        $this.CancelButton.SetCoordinates([ATCoordinates]::new(($TopRow + 12), ($ContentCol + 10)))

        $this.RelocateHeaderLabel.SetLayout([ATCoordinates]::new(($TopRow + 2), $ContentCol), $InnerWidth)
        $this.RelocateLine1Label.SetLayout([ATCoordinates]::new(($TopRow + 4), $ContentCol), $InnerWidth)
        $this.RelocateLine2Label.SetLayout([ATCoordinates]::new(($TopRow + 5), $ContentCol), $InnerWidth)
        $this.RelocateLine3Label.SetLayout([ATCoordinates]::new(($TopRow + 6), $ContentCol), $InnerWidth)
        $this.RelocateLine4Label.SetLayout([ATCoordinates]::new(($TopRow + 8), $ContentCol), $InnerWidth)
        $this.RelocateMoveButton.SetCoordinates([ATCoordinates]::new(($TopRow + 12), $ContentCol))
        $this.RelocateLeaveButton.SetCoordinates([ATCoordinates]::new(($TopRow + 12), ($ContentCol + 16)))
        $this.RelocateBackButton.SetCoordinates([ATCoordinates]::new(($TopRow + 12), ($ContentCol + 36)))

        $this.MarkAllDirtyForThemeChange()
    }

    [Void]UpdateRetentionUnitLabel() {
        [Int]$Days = $this.RetentionSpinner.CurrentValue

        If($Days -EQ 0) {
            $this.RetentionUnitLabel.SetText('days (Permanent)')
        } Elseif($Days -EQ 1) {
            $this.RetentionUnitLabel.SetText('day')
        } Else {
            $this.RetentionUnitLabel.SetText('days')
        }
    }

    [Void]SetError(
        [String]$ErrorText
    ) {
        $this.ErrorLabel.SetText(($null -EQ $ErrorText) ? '' : $ErrorText)
        $this.ErrorLabel.Dirty = $true
    }

    [Hashtable]GetDraftOptions() {
        Return @{
            BurntToastEnabled      = $this.BurntToastCheckbox.IsChecked()
            PromptToQuit           = $this.PromptToQuitCheckbox.IsChecked()
            RefreshOnStartup       = $this.RefreshStartupCheckbox.IsChecked()
            CompletedRetentionDays = $this.RetentionSpinner.CurrentValue
            DownloadDirectory      = $this.DownloadDirInput.Text
        }
    }

    [Void]RequestSave(
        [Context]$Context
    ) {
        $this.SetError('')

        If($null -NE $this.OnSaveRequested) {
            $this.OnSaveRequested.Invoke($this.GetDraftOptions(), $Context)
        }
    }

    [Void]SubmitRelocationDecision(
        [String]$Decision,
        [Context]$Context
    ) {
        If($null -NE $this.OnRelocationDecision) {
            $this.OnRelocationDecision.Invoke($this.PendingDraft, $Decision, $Context)
        }
    }

    [Void]OpenFromConfig(
        [PBConfigService]$ConfigService,
        [MMNotificationService]$NotificationService,
        [Context]$Context
    ) {
        $this.IsRelocationPromptActive = $false
        $this.PendingDraft             = $null
        $this.PendingOldDir            = ''
        $this.PendingNewDir            = ''
        $this.PendingFileCount         = 0

        [Boolean]$ToastChecked = $false

        If($null -NE $NotificationService) {
            $ToastChecked = $NotificationService.IsEnabled
        } Elseif($null -NE $ConfigService) {
            $ToastChecked = $ConfigService.BurntToastEnabled
        }

        [Boolean]$PromptQuit   = ($null -NE $ConfigService) ? $ConfigService.GeneralPromptToQuit : $true
        [Boolean]$RefreshStart = ($null -NE $ConfigService) ? $ConfigService.PodcastRefreshOnStartup : $false
        [Int]$RetentionDays    = ($null -NE $ConfigService) ? $ConfigService.PodcastCompletedRetentionDays : [PBConfigService]::DefaultPodcastRetentionDays
        [String]$ResolvedDir   = ($null -NE $ConfigService) ? $ConfigService.GetResolvedPodcastDownloadDirectory() : ''
        [String]$DefaultDir    = ($null -NE $ConfigService) ? $ConfigService.GetDefaultPodcastDownloadDirectory() : ''

        $this.DefaultDownloadPathDisplay = $DefaultDir

        $this.BurntToastCheckbox.SetChecked($ToastChecked)
        $this.PromptToQuitCheckbox.SetChecked($PromptQuit)
        $this.RefreshStartupCheckbox.SetChecked($RefreshStart)
        $this.RetentionSpinner.SetBaseValue($RetentionDays)
        $this.UpdateRetentionUnitLabel()
        $this.DownloadDirInput.SetTextAndMoveEnd($ResolvedDir)
        $this.DefaultDirHintLabel.SetText("Default: $($DefaultDir)")
        $this.SetError('')

        $this.SelectTab(0, $Context)
        $this.Activate($Context)
        $this.FocusTarget('TabControl:0', $Context)
        $this.MarkAllDirtyForThemeChange()
    }

    [Void]EnterRelocationPrompt(
        [Hashtable]$Draft,
        [String]$OldDir,
        [String]$NewDir,
        [Int]$FileCount,
        [Boolean]$WillInterruptActivity,
        [Context]$Context
    ) {
        $this.IsRelocationPromptActive = $true
        $this.PendingDraft             = $Draft
        $this.PendingOldDir            = $OldDir
        $this.PendingNewDir            = $NewDir
        $this.PendingFileCount         = $FileCount

        [String]$Noun = ($FileCount -EQ 1) ? 'podcast file' : 'podcast files'

        $this.RelocateLine1Label.SetText("Found $($FileCount) managed $($Noun) in:")
        $this.RelocateLine2Label.SetText($OldDir)
        $this.RelocateLine3Label.SetText('Move managed files to the new folder, or leave them orphaned?')

        If($WillInterruptActivity -EQ $true) {
            $this.RelocateLine4Label.SetText('Note: Moving will stop active playback / cancel download.')
        } Else {
            $this.RelocateLine4Label.SetText('')
        }

        $this.UnfocusAllElementsForPrompt($Context)
        $this.FocusTarget('RelocateMove', $Context)
        $this.InteriorDirty = $true
        $this.MarkRelocationElementsDirty()
    }

    [Void]ExitRelocationPrompt(
        [Context]$Context
    ) {
        $this.IsRelocationPromptActive = $false
        $this.PendingDraft             = $null
        $this.PendingOldDir            = ''
        $this.PendingNewDir            = ''
        $this.PendingFileCount         = 0

        $this.UnfocusAllRelocationButtons($Context)
        $this.SelectTab(1, $Context)
        $this.FocusTarget('TabControl:5', $Context)
        $this.InteriorDirty = $true
        $this.MarkAllDirtyForThemeChange()
    }

    [String[]]GetNormalFocusOrder() {
        If($this.ActivePageIndex -EQ 1) {
            Return @('TabGroup', 'TabControl:0', 'TabControl:2', 'TabControl:5', 'Save', 'Cancel')
        }

        Return @('TabGroup', 'TabControl:0', 'TabControl:2', 'Save', 'Cancel')
    }

    [UIBase]ResolveTargetElement(
        [String]$TargetName
    ) {
        Switch($TargetName) {
            'TabGroup'      { Return $this.TabGroup }
            'Save'          { Return $this.SaveButton }
            'Cancel'        { Return $this.CancelButton }
            'RelocateMove'  { Return $this.RelocateMoveButton }
            'RelocateLeave' { Return $this.RelocateLeaveButton }
            'RelocateBack'  { Return $this.RelocateBackButton }
        }

        If($TargetName.StartsWith('TabControl:', [StringComparison]::Ordinal) -EQ $true) {
            [Int]$Key          = [Int]$TargetName.Substring(11)
            [UIPanel]$ActiveP  = $this.GetActiveContentPanel()

            If(($null -NE $ActiveP) -AND ($ActiveP.UiElementListing.ContainsKey($Key) -EQ $true)) {
                Return ($ActiveP.UiElementListing[$Key] -AS [UIBase])
            }
        }

        Return $null
    }

    [Void]UnfocusAllElementsForPrompt(
        [Context]$Context
    ) {
        $this.TabGroupFocused = $false

        If($this.TabGroup.IsFocused() -EQ $true) {
            $this.TabGroup.Unfocus($Context)
        }

        $this.UnfocusActiveContent($Context)

        If($this.SaveButton.IsFocused() -EQ $true) {
            $this.SaveButton.Unfocus($Context)
        }

        If($this.CancelButton.IsFocused() -EQ $true) {
            $this.CancelButton.Unfocus($Context)
        }
    }

    [Void]UnfocusAllRelocationButtons(
        [Context]$Context
    ) {
        If($this.RelocateMoveButton.IsFocused() -EQ $true) {
            $this.RelocateMoveButton.Unfocus($Context)
        }

        If($this.RelocateLeaveButton.IsFocused() -EQ $true) {
            $this.RelocateLeaveButton.Unfocus($Context)
        }

        If($this.RelocateBackButton.IsFocused() -EQ $true) {
            $this.RelocateBackButton.Unfocus($Context)
        }
    }

    [Void]FocusTarget(
        [String]$TargetName,
        [Context]$Context
    ) {
        If($this.IsActive() -EQ $false) {
            Return
        }

        $this.UnfocusAllElementsForPrompt($Context)
        $this.UnfocusAllRelocationButtons($Context)

        $this.FocusedTarget = $TargetName

        If($TargetName -EQ 'TabGroup') {
            $this.TabGroupFocused = $true

            If($this.TabGroup.IsFocused() -EQ $false) {
                $this.TabGroup.Focus($Context)
            }

            Return
        }

        [UIBase]$Elem = $this.ResolveTargetElement($TargetName)

        If($null -NE $Elem) {
            If($Elem.IsActive() -EQ $false) {
                $Elem.Activate($Context)
            }

            If(($Elem.Behavior.CanHaveFocus -EQ $true) -AND ($Elem.IsFocused() -EQ $false)) {
                $Elem.Focus($Context)
            }
        }
    }

    [Void]StepNormalFocus(
        [Int]$Direction,
        [Context]$Context
    ) {
        [String[]]$Order = $this.GetNormalFocusOrder()
        [Int]$CurIdx     = [Array]::IndexOf($Order, $this.FocusedTarget)

        If($CurIdx -LT 0) {
            $CurIdx = 0
        } Else {
            $CurIdx = ($CurIdx + $Direction + $Order.Length) % $Order.Length
        }

        $this.FocusTarget($Order[$CurIdx], $Context)
    }

    [Void]StepRelocationFocus(
        [Int]$Direction,
        [Context]$Context
    ) {
        [String[]]$Order = @('RelocateMove', 'RelocateLeave', 'RelocateBack')
        [Int]$CurIdx     = [Array]::IndexOf($Order, $this.FocusedTarget)

        If($CurIdx -LT 0) {
            $CurIdx = 0
        } Else {
            $CurIdx = ($CurIdx + $Direction + $Order.Length) % $Order.Length
        }

        $this.FocusTarget($Order[$CurIdx], $Context)
    }

    [Void]MarkRelocationElementsDirty() {
        $this.RelocateHeaderLabel.Dirty = $true
        $this.RelocateLine1Label.Dirty  = $true
        $this.RelocateLine2Label.Dirty  = $true
        $this.RelocateLine3Label.Dirty  = $true
        $this.RelocateLine4Label.Dirty  = $true
        $this.RelocateMoveButton.Dirty  = $true
        $this.RelocateLeaveButton.Dirty = $true
        $this.RelocateBackButton.Dirty  = $true
    }

    [Void]MarkAllDirtyForThemeChange() {
        $this.SetBorderColor([ColorLibrary]::BoomboxModalBorder)
        $this.SetupTitle('Options', [ColorLibrary]::BoomboxModalBorder)

        $this.ErrorLabel.SetActiveColor([ColorLibrary]::BoomboxFooterError)
        $this.BurntToastHintLabel.SetActiveColor([ColorLibrary]::BoomboxFooterHint)
        $this.PromptToQuitHintLabel.SetActiveColor([ColorLibrary]::BoomboxFooterHint)
        $this.RetentionLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.RetentionUnitLabel.SetActiveColor([ColorLibrary]::BoomboxFooterHint)
        $this.DownloadDirLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.DefaultDirHintLabel.SetActiveColor([ColorLibrary]::BoomboxFooterHint)
        $this.RelocateHeaderLabel.SetActiveColor([ColorLibrary]::BoomboxWarningTitle)
        $this.RelocateLine1Label.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.RelocateLine2Label.SetActiveColor([ColorLibrary]::BoomboxFooterHint)
        $this.RelocateLine3Label.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.RelocateLine4Label.SetActiveColor([ColorLibrary]::BoomboxWarningTitle)

        $this.InteriorDirty      = $true
        $this.ErrorLabel.Dirty   = $true
        $this.SaveButton.Dirty   = $true
        $this.CancelButton.Dirty = $true

        $this.MarkRelocationElementsDirty()
        $this.GeneralPanel.SetAllElementsDirty()
        $this.PodcastsPanel.SetAllElementsDirty()
        $this.SetAllDirty()
    }

    [Boolean]HandleModalKey(
        [ConsoleKeyInfo]$KeyInfo,
        [Context]$Context
    ) {
        If($this.IsRelocationPromptActive -EQ $true) {
            If($KeyInfo.Key -EQ [ConsoleKey]::Escape) {
                $this.ExitRelocationPrompt($Context)

                Return $true
            }

            If($KeyInfo.Key -EQ [ConsoleKey]::F3) {
                If($null -NE $this.OnCancelRequested) {
                    $this.OnCancelRequested.Invoke($Context)
                }

                Return $false
            }

            If(($KeyInfo.Key -EQ [ConsoleKey]::Tab) -OR ($KeyInfo.Key -EQ [ConsoleKey]::LeftArrow) -OR ($KeyInfo.Key -EQ [ConsoleKey]::RightArrow)) {
                [Boolean]$Reverse = ($KeyInfo.Key -EQ [ConsoleKey]::LeftArrow) -OR (($KeyInfo.Modifiers -BAND [ConsoleModifiers]::Shift) -EQ [ConsoleModifiers]::Shift)
                $this.StepRelocationFocus(($Reverse -EQ $true) ? -1 : 1, $Context)

                Return $true
            }

            [UIBase]$FocusedPromptBtn = $this.ResolveTargetElement($this.FocusedTarget)

            If($FocusedPromptBtn -IS [UIButton]) {
                ($FocusedPromptBtn -AS [UIButton]).HandleKey($KeyInfo, $Context)
            }

            Return ($this.IsActive() -EQ $true)
        }

        If(($KeyInfo.Key -EQ [ConsoleKey]::Escape) -OR ($KeyInfo.Key -EQ [ConsoleKey]::F3)) {
            If($null -NE $this.OnCancelRequested) {
                $this.OnCancelRequested.Invoke($Context)
            }

            Return $false
        }

        If($KeyInfo.Key -EQ [ConsoleKey]::Tab) {
            [Boolean]$Reverse = (($KeyInfo.Modifiers -BAND [ConsoleModifiers]::Shift) -EQ [ConsoleModifiers]::Shift)
            $this.StepNormalFocus(($Reverse -EQ $true) ? -1 : 1, $Context)

            Return $true
        }

        If($KeyInfo.Key -EQ [ConsoleKey]::UpArrow) {
            $this.StepNormalFocus(-1, $Context)

            Return $true
        }

        If($KeyInfo.Key -EQ [ConsoleKey]::DownArrow) {
            $this.StepNormalFocus(1, $Context)

            Return $true
        }

        If($this.FocusedTarget -EQ 'TabGroup') {
            If($KeyInfo.Key -EQ [ConsoleKey]::LeftArrow) {
                $this.SelectPreviousTab($Context)
                $this.FocusTarget('TabGroup', $Context)
                $this.ErrorLabel.Dirty   = $true
                $this.SaveButton.Dirty   = $true
                $this.CancelButton.Dirty = $true

                Return $true
            }

            If($KeyInfo.Key -EQ [ConsoleKey]::RightArrow) {
                $this.SelectNextTab($Context)
                $this.FocusTarget('TabGroup', $Context)
                $this.ErrorLabel.Dirty   = $true
                $this.SaveButton.Dirty   = $true
                $this.CancelButton.Dirty = $true

                Return $true
            }

            If($KeyInfo.Key -EQ [ConsoleKey]::Enter) {
                $this.FocusTarget('TabControl:0', $Context)
            }

            Return $true
        }

        If(($this.FocusedTarget -EQ 'Save') -OR ($this.FocusedTarget -EQ 'Cancel')) {
            If(($KeyInfo.Key -EQ [ConsoleKey]::LeftArrow) -OR ($KeyInfo.Key -EQ [ConsoleKey]::RightArrow)) {
                [String]$NextBtn = ($this.FocusedTarget -EQ 'Save') ? 'Cancel' : 'Save'
                $this.FocusTarget($NextBtn, $Context)

                Return $true
            }

            [UIButton]$Btn = ($this.FocusedTarget -EQ 'Save') ? $this.SaveButton : $this.CancelButton
            $Btn.HandleKey($KeyInfo, $Context)

            Return ($this.IsActive() -EQ $true)
        }

        [UIBase]$FocusedElem = $this.ResolveTargetElement($this.FocusedTarget)

        If($FocusedElem -IS [UICheckbox]) {
            ($FocusedElem -AS [UICheckbox]).HandleKey($KeyInfo)
        } Elseif($FocusedElem -IS [UINumberSpinner]) {
            ($FocusedElem -AS [UINumberSpinner]).HandleKey($KeyInfo)
        } Elseif($FocusedElem -IS [UITextInput]) {
            ($FocusedElem -AS [UITextInput]).HandleKey($KeyInfo, $Context)
        } Elseif($FocusedElem -IS [UIButton]) {
            ($FocusedElem -AS [UIButton]).HandleKey($KeyInfo, $Context)
        }

        Return ($this.IsActive() -EQ $true)
    }

    [Void]Activate(
        [Context]$Context
    ) {
        ([UITabContainer]$this).Activate($Context)

        $this.ErrorLabel.Activate($Context)
        $this.SaveButton.Activate($Context)
        $this.CancelButton.Activate($Context)

        $this.RelocateHeaderLabel.Activate($Context)
        $this.RelocateLine1Label.Activate($Context)
        $this.RelocateLine2Label.Activate($Context)
        $this.RelocateLine3Label.Activate($Context)
        $this.RelocateLine4Label.Activate($Context)
        $this.RelocateMoveButton.Activate($Context)
        $this.RelocateLeaveButton.Activate($Context)
        $this.RelocateBackButton.Activate($Context)
    }

    [Void]Deactivate(
        [Context]$Context
    ) {
        $this.IsRelocationPromptActive = $false

        $this.UnfocusAllRelocationButtons($Context)
        $this.ErrorLabel.Deactivate($Context)
        $this.SaveButton.Deactivate($Context)
        $this.CancelButton.Deactivate($Context)

        $this.RelocateHeaderLabel.Deactivate($Context)
        $this.RelocateLine1Label.Deactivate($Context)
        $this.RelocateLine2Label.Deactivate($Context)
        $this.RelocateLine3Label.Deactivate($Context)
        $this.RelocateLine4Label.Deactivate($Context)
        $this.RelocateMoveButton.Deactivate($Context)
        $this.RelocateLeaveButton.Deactivate($Context)
        $this.RelocateBackButton.Deactivate($Context)

        ([UITabContainer]$this).Deactivate($Context)
    }

    [Void]Update(
        [Context]$Context
    ) {
        ([UITabContainer]$this).Update($Context)

        If($this.IsActive() -EQ $true) {
            If($this.IsRelocationPromptActive -EQ $true) {
                $this.RelocateHeaderLabel.Update($Context)
                $this.RelocateLine1Label.Update($Context)
                $this.RelocateLine2Label.Update($Context)
                $this.RelocateLine3Label.Update($Context)
                $this.RelocateLine4Label.Update($Context)
                $this.RelocateMoveButton.Update($Context)
                $this.RelocateLeaveButton.Update($Context)
                $this.RelocateBackButton.Update($Context)
            } Else {
                $this.ErrorLabel.Update($Context)
                $this.SaveButton.Update($Context)
                $this.CancelButton.Update($Context)
            }
        }
    }

    [Void]Draw() {
        If($this.IsRelocationPromptActive -EQ $true) {
            If(($this.InteriorDirty -EQ $true) -AND ($this.Width -GT 1) -AND ($this.Height -GT 1)) {
                ([UIContainer]$this).ClearInterior()

                $this.InteriorDirty = $false
                $this.MarkRelocationElementsDirty()
            }

            ([UIContainer]$this).Draw()

            $this.RelocateHeaderLabel.Draw()
            $this.RelocateLine1Label.Draw()
            $this.RelocateLine2Label.Draw()
            $this.RelocateLine3Label.Draw()
            $this.RelocateLine4Label.Draw()
            $this.RelocateMoveButton.Draw()
            $this.RelocateLeaveButton.Draw()
            $this.RelocateBackButton.Draw()

            $this.Dirty = $false

            Return
        }

        If($this.InteriorDirty -EQ $true) {
            $this.ErrorLabel.Dirty   = $true
            $this.SaveButton.Dirty   = $true
            $this.CancelButton.Dirty = $true
        }

        ([UITabContainer]$this).Draw()

        $this.ErrorLabel.Draw()
        $this.SaveButton.Draw()
        $this.CancelButton.Draw()
    }
}
