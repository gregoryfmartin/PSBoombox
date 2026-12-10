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
    [UICheckbox]$ShowDotfilesCheckbox
    [UILabel]$ShowDotfilesHintLabel

    [UIPanel]$PodcastsPanel
    [UICheckbox]$RefreshStartupCheckbox
    [UILabel]$RetentionLabel
    [UINumberSpinner]$RetentionSpinner
    [UILabel]$RetentionUnitLabel
    [UILabel]$DownloadDirLabel
    [UITextInput]$DownloadDirInput
    [UILabel]$DefaultDirHintLabel

    [UIPanel]$RadioPanel
    [UICheckbox]$RadioAllowLanCheckbox
    [UICheckbox]$RadioWebPlayerCheckbox
    [UILabel]$RadioPortLabel
    [UITextInput]$RadioPortInput
    [UILabel]$RadioBitrateLabel
    [UIButton]$RadioBitrateButton
    [UILabel]$RadioMaxLabel
    [UINumberSpinner]$RadioMaxListenersSpinner
    [UILabel]$RadioMountLabel
    [UITextInput]$RadioMountInput
    [UILabel]$RadioStationLabel
    [UITextInput]$RadioStationInput
    [Int]$SelectedRadioBitrateKbps

    [UIPanel]$VisualizersPanel
    [UILabel]$VisualizersIntroLabel
    [UICheckbox]$VizSpringCheckbox
    [UICheckbox]$VizSummerCheckbox
    [UICheckbox]$VizFallCheckbox
    [UICheckbox]$VizChristmasCheckbox
    [UILabel]$VisualizersHintLabel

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
            'Enable desktop notifications',
            [ATCoordinates]::new(($TopRow + 2), $ContentCol)
        )
        $this.BurntToastHintLabel = [UILabel]::new(
            'Show desktop notifications when playback starts or changes.',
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
        $this.ShowDotfilesCheckbox = [UICheckbox]::new(
            'Show dotfiles in Directory Browser',
            [ATCoordinates]::new(($TopRow + 8), $ContentCol)
        )
        $this.ShowDotfilesHintLabel = [UILabel]::new(
            'Display hidden files and folders starting with a dot.',
            [ATCoordinates]::new(($TopRow + 9), ($ContentCol + 4)),
            [ColorLibrary]::BoomboxFooterHint,
            [Math]::Max(16, ($InnerWidth - 4))
        )

        $this.GeneralPanel.UiElementListing[0] = $this.BurntToastCheckbox
        $this.GeneralPanel.UiElementListing[1] = $this.BurntToastHintLabel
        $this.GeneralPanel.UiElementListing[2] = $this.PromptToQuitCheckbox
        $this.GeneralPanel.UiElementListing[3] = $this.PromptToQuitHintLabel
        $this.GeneralPanel.UiElementListing[4] = $this.ShowDotfilesCheckbox
        $this.GeneralPanel.UiElementListing[5] = $this.ShowDotfilesHintLabel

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

        # TAB 2: RADIO
        $this.RadioPanel               = [UIPanel]::new()
        $this.SelectedRadioBitrateKbps = [PBConfigService]::DefaultRadioBitrateKbps

        [Int]$RadioFieldCol   = $ContentCol + 16
        [Int]$RadioInputWidth = [Math]::Max(16, ($InnerWidth - 20))

        $this.RadioAllowLanCheckbox = [UICheckbox]::new(
            'Allow LAN/VPN connections (0.0.0.0)',
            [ATCoordinates]::new(($TopRow + 2), $ContentCol)
        )
        $this.RadioWebPlayerCheckbox = [UICheckbox]::new(
            'Enable built-in Web Player (/)',
            [ATCoordinates]::new(($TopRow + 3), $ContentCol)
        )
        $this.RadioPortLabel = [UILabel]::new(
            'Port:',
            [ATCoordinates]::new(($TopRow + 5), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            15
        )
        $this.RadioPortInput = [UITextInput]::new(
            '8000',
            [ATCoordinates]::new(($TopRow + 5), $RadioFieldCol),
            5,
            '8000',
            7
        )
        $this.RadioPortInput.OnSubmit = {
            Param(
                [Context]$SubmitContext
            )

            $SelfModal.RequestSave($SubmitContext)
        }.GetNewClosure()

        $this.RadioBitrateLabel = [UILabel]::new(
            'Bitrate:',
            [ATCoordinates]::new(($TopRow + 6), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            15
        )
        $this.RadioBitrateButton = [UIButton]::new(
            '< 128 kbps >',
            [ATCoordinates]::new(($TopRow + 6), $RadioFieldCol),
            {
                Param(
                    [Context]$ActionContext
                )

                $SelfModal.CycleRadioBitrate(1)
            }.GetNewClosure()
        )
        $this.RadioMaxLabel = [UILabel]::new(
            'Max Listeners:',
            [ATCoordinates]::new(($TopRow + 7), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            15
        )
        $this.RadioMaxListenersSpinner = [UINumberSpinner]::new(
            [ATCoordinates]::new(($TopRow + 7), $RadioFieldCol),
            [PBConfigService]::DefaultRadioMaxListeners,
            [PBConfigService]::MinRadioMaxListeners,
            [PBConfigService]::MaxRadioMaxListeners,
            1
        )
        $this.RadioMountLabel = [UILabel]::new(
            'Mount:',
            [ATCoordinates]::new(($TopRow + 8), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            15
        )
        $this.RadioMountInput = [UITextInput]::new(
            '/stream',
            [ATCoordinates]::new(($TopRow + 8), $RadioFieldCol),
            32,
            '/stream',
            $RadioInputWidth
        )
        $this.RadioMountInput.OnSubmit = {
            Param(
                [Context]$SubmitContext
            )

            $SelfModal.RequestSave($SubmitContext)
        }.GetNewClosure()

        $this.RadioStationLabel = [UILabel]::new(
            'Station ID:',
            [ATCoordinates]::new(($TopRow + 9), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            15
        )
        $this.RadioStationInput = [UITextInput]::new(
            'PSBoombox Radio',
            [ATCoordinates]::new(($TopRow + 9), $RadioFieldCol),
            64,
            'PSBoombox Radio',
            $RadioInputWidth
        )
        $this.RadioStationInput.OnSubmit = {
            Param(
                [Context]$SubmitContext
            )

            $SelfModal.RequestSave($SubmitContext)
        }.GetNewClosure()

        $this.RadioPanel.UiElementListing[0]  = $this.RadioAllowLanCheckbox
        $this.RadioPanel.UiElementListing[1]  = $this.RadioWebPlayerCheckbox
        $this.RadioPanel.UiElementListing[2]  = $this.RadioPortInput
        $this.RadioPanel.UiElementListing[3]  = $this.RadioBitrateButton
        $this.RadioPanel.UiElementListing[4]  = $this.RadioMaxListenersSpinner
        $this.RadioPanel.UiElementListing[5]  = $this.RadioMountInput
        $this.RadioPanel.UiElementListing[6]  = $this.RadioStationInput
        $this.RadioPanel.UiElementListing[10] = $this.RadioPortLabel
        $this.RadioPanel.UiElementListing[11] = $this.RadioBitrateLabel
        $this.RadioPanel.UiElementListing[12] = $this.RadioMaxLabel
        $this.RadioPanel.UiElementListing[13] = $this.RadioMountLabel
        $this.RadioPanel.UiElementListing[14] = $this.RadioStationLabel

        # TAB 3: VISUALIZERS
        $this.VisualizersPanel      = [UIPanel]::new()
        $this.VisualizersIntroLabel = [UILabel]::new(
            'Enable seasonal visualizer sets (defaults always stay on):',
            [ATCoordinates]::new(($TopRow + 2), $ContentCol),
            [ColorLibrary]::TextActiveColor,
            $InnerWidth
        )
        $this.VizSpringCheckbox = [UICheckbox]::new(
            'Spring (Spring Meadow, Flower Garden)',
            [ATCoordinates]::new(($TopRow + 4), $ContentCol)
        )
        $this.VizSummerCheckbox = [UICheckbox]::new(
            'Summer (Beach Volleyball, Ocean Waves)',
            [ATCoordinates]::new(($TopRow + 5), $ContentCol)
        )
        $this.VizFallCheckbox = [UICheckbox]::new(
            'Fall (Autumn Path, Autumn Bike Ride)',
            [ATCoordinates]::new(($TopRow + 6), $ContentCol)
        )
        $this.VizChristmasCheckbox = [UICheckbox]::new(
            'Christmas (Tree, Cabin, Fireplace, Rudolph, Sleigh)',
            [ATCoordinates]::new(($TopRow + 7), $ContentCol)
        )
        $this.VisualizersHintLabel = [UILabel]::new(
            'Press Tab in Visualizer Mode to cycle enabled visualizers.',
            [ATCoordinates]::new(($TopRow + 9), $ContentCol),
            [ColorLibrary]::BoomboxFooterHint,
            $InnerWidth
        )

        $this.VisualizersPanel.UiElementListing[0]  = $this.VizSpringCheckbox
        $this.VisualizersPanel.UiElementListing[1]  = $this.VizSummerCheckbox
        $this.VisualizersPanel.UiElementListing[2]  = $this.VizFallCheckbox
        $this.VisualizersPanel.UiElementListing[3]  = $this.VizChristmasCheckbox
        $this.VisualizersPanel.UiElementListing[10] = $this.VisualizersIntroLabel
        $this.VisualizersPanel.UiElementListing[11] = $this.VisualizersHintLabel

        $null = $this.AddTab('General', $this.GeneralPanel)
        $null = $this.AddTab('Podcasts', $this.PodcastsPanel)
        $null = $this.AddTab('Radio', $this.RadioPanel)
        $null = $this.AddTab('Visualizers', $this.VisualizersPanel)

        # SHARED BOTTOM CONTROLS
        $this.ErrorLabel = [UILabel]::new(
            '',
            [ATCoordinates]::new(($TopRow + 11), $ContentCol),
            [ColorLibrary]::BoomboxFooterError,
            $InnerWidth
        )
        $this.SaveButton = [UIButton]::new(
            'Save',
            [ATCoordinates]::new(($TopRow + 13), $ContentCol),
            {
                Param(
                    [Context]$ActionContext
                )

                $SelfModal.RequestSave($ActionContext)
            }.GetNewClosure()
        )
        $this.CancelButton = [UIButton]::new(
            'Cancel',
            [ATCoordinates]::new(($TopRow + 13), ($ContentCol + 10)),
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
            [ATCoordinates]::new(($TopRow + 13), $ContentCol),
            {
                Param(
                    [Context]$ActionContext
                )

                $SelfModal.SubmitRelocationDecision('Move', $ActionContext)
            }.GetNewClosure()
        )
        $this.RelocateLeaveButton = [UIButton]::new(
            'Leave Orphaned',
            [ATCoordinates]::new(($TopRow + 13), ($ContentCol + 16)),
            {
                Param(
                    [Context]$ActionContext
                )

                $SelfModal.SubmitRelocationDecision('Leave', $ActionContext)
            }.GetNewClosure()
        )
        $this.RelocateBackButton = [UIButton]::new(
            'Back',
            [ATCoordinates]::new(($TopRow + 13), ($ContentCol + 36)),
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
        [Int]$ModalHeight = 15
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
        $this.ShowDotfilesCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 8), $ContentCol))
        $this.ShowDotfilesHintLabel.SetLayout([ATCoordinates]::new(($TopRow + 9), ($ContentCol + 4)), [Math]::Max(16, ($InnerWidth - 4)))

        $this.RefreshStartupCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 2), $ContentCol))
        $this.RetentionLabel.SetLayout([ATCoordinates]::new(($TopRow + 4), $ContentCol), 25)
        $this.RetentionSpinner.SetCoordinates([ATCoordinates]::new(($TopRow + 4), ($ContentCol + 26)))
        $this.RetentionUnitLabel.SetLayout([ATCoordinates]::new(($TopRow + 4), ($ContentCol + 33)), $UnitWidth)
        $this.DownloadDirLabel.SetLayout([ATCoordinates]::new(($TopRow + 6), $ContentCol), $InnerWidth)
        $this.DownloadDirInput.SetLayout([ATCoordinates]::new(($TopRow + 7), $ContentCol), $InputVisibleWidth)
        $this.DefaultDirHintLabel.SetLayout([ATCoordinates]::new(($TopRow + 8), $ContentCol), $InnerWidth)

        [Int]$RadioFieldCol   = $ContentCol + 16
        [Int]$RadioInputWidth = [Math]::Max(16, ($InnerWidth - 20))

        $this.RadioAllowLanCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 2), $ContentCol))
        $this.RadioWebPlayerCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 3), $ContentCol))
        $this.RadioPortLabel.SetLayout([ATCoordinates]::new(($TopRow + 5), $ContentCol), 15)
        $this.RadioPortInput.SetLayout([ATCoordinates]::new(($TopRow + 5), $RadioFieldCol), 7)
        $this.RadioBitrateLabel.SetLayout([ATCoordinates]::new(($TopRow + 6), $ContentCol), 15)
        $this.RadioBitrateButton.SetCoordinates([ATCoordinates]::new(($TopRow + 6), $RadioFieldCol))
        $this.RadioMaxLabel.SetLayout([ATCoordinates]::new(($TopRow + 7), $ContentCol), 15)
        $this.RadioMaxListenersSpinner.SetCoordinates([ATCoordinates]::new(($TopRow + 7), $RadioFieldCol))
        $this.RadioMountLabel.SetLayout([ATCoordinates]::new(($TopRow + 8), $ContentCol), 15)
        $this.RadioMountInput.SetLayout([ATCoordinates]::new(($TopRow + 8), $RadioFieldCol), $RadioInputWidth)
        $this.RadioStationLabel.SetLayout([ATCoordinates]::new(($TopRow + 9), $ContentCol), 15)
        $this.RadioStationInput.SetLayout([ATCoordinates]::new(($TopRow + 9), $RadioFieldCol), $RadioInputWidth)

        $this.VisualizersIntroLabel.SetLayout([ATCoordinates]::new(($TopRow + 2), $ContentCol), $InnerWidth)
        $this.VizSpringCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 4), $ContentCol))
        $this.VizSummerCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 5), $ContentCol))
        $this.VizFallCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 6), $ContentCol))
        $this.VizChristmasCheckbox.SetCoordinates([ATCoordinates]::new(($TopRow + 7), $ContentCol))
        $this.VisualizersHintLabel.SetLayout([ATCoordinates]::new(($TopRow + 9), $ContentCol), $InnerWidth)

        $this.ErrorLabel.SetLayout([ATCoordinates]::new(($TopRow + 11), $ContentCol), $InnerWidth)
        $this.SaveButton.SetCoordinates([ATCoordinates]::new(($TopRow + 13), $ContentCol))
        $this.CancelButton.SetCoordinates([ATCoordinates]::new(($TopRow + 13), ($ContentCol + 10)))

        $this.RelocateHeaderLabel.SetLayout([ATCoordinates]::new(($TopRow + 2), $ContentCol), $InnerWidth)
        $this.RelocateLine1Label.SetLayout([ATCoordinates]::new(($TopRow + 4), $ContentCol), $InnerWidth)
        $this.RelocateLine2Label.SetLayout([ATCoordinates]::new(($TopRow + 5), $ContentCol), $InnerWidth)
        $this.RelocateLine3Label.SetLayout([ATCoordinates]::new(($TopRow + 6), $ContentCol), $InnerWidth)
        $this.RelocateLine4Label.SetLayout([ATCoordinates]::new(($TopRow + 8), $ContentCol), $InnerWidth)
        $this.RelocateMoveButton.SetCoordinates([ATCoordinates]::new(($TopRow + 13), $ContentCol))
        $this.RelocateLeaveButton.SetCoordinates([ATCoordinates]::new(($TopRow + 13), ($ContentCol + 16)))
        $this.RelocateBackButton.SetCoordinates([ATCoordinates]::new(($TopRow + 13), ($ContentCol + 36)))

        $this.MarkAllDirtyForThemeChange()
    }

    [Void]CycleRadioBitrate(
        [Int]$Direction
    ) {
        [Int[]]$Allowed = [PBConfigService]::AllowedRadioBitrates
        [Int]$CurIdx    = [Array]::IndexOf($Allowed, $this.SelectedRadioBitrateKbps)

        If($CurIdx -LT 0) {
            $CurIdx = 1
        } Else {
            [Int]$Step = ($Direction -LT 0) ? -1 : 1
            $CurIdx    = ($CurIdx + $Step + $Allowed.Length) % $Allowed.Length
        }

        $this.SelectedRadioBitrateKbps = $Allowed[$CurIdx]
        $this.RadioBitrateButton.SetLabel("< $($this.SelectedRadioBitrateKbps) kbps >")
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
        [Int]$ParsedPort     = 0
        [Boolean]$ValidPort  = [Int]::TryParse($this.RadioPortInput.Text.Trim(), [Ref]$ParsedPort)

        Return @{
            BurntToastEnabled        = $this.BurntToastCheckbox.IsChecked()
            PromptToQuit             = $this.PromptToQuitCheckbox.IsChecked()
            ShowDotfiles             = $this.ShowDotfilesCheckbox.IsChecked()
            RefreshOnStartup         = $this.RefreshStartupCheckbox.IsChecked()
            CompletedRetentionDays   = $this.RetentionSpinner.CurrentValue
            DownloadDirectory        = $this.DownloadDirInput.Text
            RadioAllowLanConnections = $this.RadioAllowLanCheckbox.IsChecked()
            RadioEnableWebPlayer     = $this.RadioWebPlayerCheckbox.IsChecked()
            RadioPortText            = $this.RadioPortInput.Text.Trim()
            RadioPort                = $ValidPort ? $ParsedPort : -1
            RadioBitrateKbps         = $this.SelectedRadioBitrateKbps
            RadioMaxListeners        = $this.RadioMaxListenersSpinner.CurrentValue
            RadioMountPath           = $this.RadioMountInput.Text
            RadioStationName         = $this.RadioStationInput.Text
            VisualizersEnableSpring    = $this.VizSpringCheckbox.IsChecked()
            VisualizersEnableSummer    = $this.VizSummerCheckbox.IsChecked()
            VisualizersEnableFall      = $this.VizFallCheckbox.IsChecked()
            VisualizersEnableChristmas = $this.VizChristmasCheckbox.IsChecked()
        }
    }

    [Void]RequestSave(
        [Context]$Context
    ) {
        $this.SetError('')

        [Hashtable]$Draft   = $this.GetDraftOptions()
        [Int]$CandidatePort = [Int]$Draft.RadioPort

        If(($CandidatePort -LT [PBConfigService]::MinRadioPort) -OR ($CandidatePort -GT [PBConfigService]::MaxRadioPort)) {
            $this.SetError("Radio Port must be an integer between $([PBConfigService]::MinRadioPort) and $([PBConfigService]::MaxRadioPort).")

            If($this.ActivePageIndex -NE 2) {
                $this.SelectTab(2, $Context)
            }

            $this.FocusTarget('TabControl:2', $Context)

            Return
        }

        [String]$CandidateMount = ($null -NE $Draft.RadioMountPath) ? ([String]$Draft.RadioMountPath).Trim() : ''

        If($CandidateMount.Length -EQ 0) {
            $this.SetError('Radio Mount Path cannot be empty (e.g. /stream).')

            If($this.ActivePageIndex -NE 2) {
                $this.SelectTab(2, $Context)
            }

            $this.FocusTarget('TabControl:5', $Context)

            Return
        }

        If($null -NE $this.OnSaveRequested) {
            $this.OnSaveRequested.Invoke($Draft, $Context)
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
        [Boolean]$ShowDotfiles = ($null -NE $ConfigService) ? $ConfigService.GeneralShowDotfiles : $false
        [Boolean]$RefreshStart = ($null -NE $ConfigService) ? $ConfigService.PodcastRefreshOnStartup : $false
        [Int]$RetentionDays    = ($null -NE $ConfigService) ? $ConfigService.PodcastCompletedRetentionDays : [PBConfigService]::DefaultPodcastRetentionDays
        [String]$ResolvedDir   = ($null -NE $ConfigService) ? $ConfigService.GetResolvedPodcastDownloadDirectory() : ''
        [String]$DefaultDir    = ($null -NE $ConfigService) ? $ConfigService.GetDefaultPodcastDownloadDirectory() : ''

        [Boolean]$AllowLan     = ($null -NE $ConfigService) ? $ConfigService.RadioAllowLanConnections : $false
        [Boolean]$WebEnabled   = ($null -NE $ConfigService) ? $ConfigService.RadioEnableWebPlayer : $true
        [Int]$RadioPort        = ($null -NE $ConfigService) ? $ConfigService.RadioPort : [PBConfigService]::DefaultRadioPort
        [Int]$RadioBitrate     = ($null -NE $ConfigService) ? $ConfigService.RadioBitrateKbps : [PBConfigService]::DefaultRadioBitrateKbps
        [Int]$RadioMax         = ($null -NE $ConfigService) ? $ConfigService.RadioMaxListeners : [PBConfigService]::DefaultRadioMaxListeners
        [String]$RadioMount    = ($null -NE $ConfigService) ? $ConfigService.RadioMountPath : [PBConfigService]::DefaultRadioMountPath
        [String]$RadioStation  = ($null -NE $ConfigService) ? $ConfigService.RadioStationName : [PBConfigService]::DefaultRadioStationName
        [Boolean]$VizSpring    = ($null -NE $ConfigService) ? $ConfigService.VisualizersEnableSpring : $false
        [Boolean]$VizSummer    = ($null -NE $ConfigService) ? $ConfigService.VisualizersEnableSummer : $false
        [Boolean]$VizFall      = ($null -NE $ConfigService) ? $ConfigService.VisualizersEnableFall : $false
        [Boolean]$VizChristmas = ($null -NE $ConfigService) ? $ConfigService.VisualizersEnableChristmas : $false

        $this.DefaultDownloadPathDisplay = $DefaultDir

        $this.BurntToastCheckbox.SetChecked($ToastChecked)
        $this.PromptToQuitCheckbox.SetChecked($PromptQuit)
        $this.ShowDotfilesCheckbox.SetChecked($ShowDotfiles)
        $this.RefreshStartupCheckbox.SetChecked($RefreshStart)
        $this.RetentionSpinner.SetBaseValue($RetentionDays)
        $this.UpdateRetentionUnitLabel()
        $this.DownloadDirInput.SetTextAndMoveEnd($ResolvedDir)
        $this.DefaultDirHintLabel.SetText("Default: $($DefaultDir)")

        $this.RadioAllowLanCheckbox.SetChecked($AllowLan)
        $this.RadioWebPlayerCheckbox.SetChecked($WebEnabled)
        $this.RadioPortInput.SetTextAndMoveEnd([String]$RadioPort)
        $this.SelectedRadioBitrateKbps = [PBConfigService]::NormalizeRadioBitrate($RadioBitrate)
        $this.RadioBitrateButton.SetLabel("< $($this.SelectedRadioBitrateKbps) kbps >")
        $this.RadioMaxListenersSpinner.SetBaseValue($RadioMax)
        $this.RadioMountInput.SetTextAndMoveEnd($RadioMount)
        $this.RadioStationInput.SetTextAndMoveEnd($RadioStation)
        $this.VizSpringCheckbox.SetChecked($VizSpring)
        $this.VizSummerCheckbox.SetChecked($VizSummer)
        $this.VizFallCheckbox.SetChecked($VizFall)
        $this.VizChristmasCheckbox.SetChecked($VizChristmas)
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

        If($this.ActivePageIndex -EQ 2) {
            Return @('TabGroup', 'TabControl:0', 'TabControl:1', 'TabControl:2', 'TabControl:3', 'TabControl:4', 'TabControl:5', 'TabControl:6', 'Save', 'Cancel')
        }

        If($this.ActivePageIndex -EQ 3) {
            Return @('TabGroup', 'TabControl:0', 'TabControl:1', 'TabControl:2', 'TabControl:3', 'Save', 'Cancel')
        }

        Return @('TabGroup', 'TabControl:0', 'TabControl:2', 'TabControl:4', 'Save', 'Cancel')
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
        $this.ShowDotfilesHintLabel.SetActiveColor([ColorLibrary]::BoomboxFooterHint)
        $this.RetentionLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.RetentionUnitLabel.SetActiveColor([ColorLibrary]::BoomboxFooterHint)
        $this.DownloadDirLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.DefaultDirHintLabel.SetActiveColor([ColorLibrary]::BoomboxFooterHint)
        $this.RadioPortLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.RadioBitrateLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.RadioMaxLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.RadioMountLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.RadioStationLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.VisualizersIntroLabel.SetActiveColor([ColorLibrary]::TextActiveColor)
        $this.VisualizersHintLabel.SetActiveColor([ColorLibrary]::BoomboxFooterHint)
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
        $this.RadioPanel.SetAllElementsDirty()
        $this.VisualizersPanel.SetAllElementsDirty()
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

            If([PBConfigService]::IsOptionsHotkey($KeyInfo) -EQ $true) {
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

        [UIBase]$CurrentFocused  = $this.ResolveTargetElement($this.FocusedTarget)
        [Boolean]$TextInputFocus = ($CurrentFocused -IS [UITextInput])
        [Boolean]$IsOptionsClose = ($TextInputFocus -EQ $false) -AND ([PBConfigService]::IsOptionsHotkey($KeyInfo) -EQ $true)

        If(($KeyInfo.Key -EQ [ConsoleKey]::Escape) -OR ($IsOptionsClose -EQ $true)) {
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

        [UIBase[]]$ExtraElements = @(
            $this.ErrorLabel,
            $this.SaveButton,
            $this.CancelButton,
            $this.RelocateHeaderLabel,
            $this.RelocateLine1Label,
            $this.RelocateLine2Label,
            $this.RelocateLine3Label,
            $this.RelocateLine4Label,
            $this.RelocateMoveButton,
            $this.RelocateLeaveButton,
            $this.RelocateBackButton
        )

        Foreach($Elem in $ExtraElements) {
            If(($null -NE $Elem) -AND ($Elem.IsActive() -EQ $false)) {
                $Elem.Activate($Context)
            }
        }
    }

    [Void]Deactivate(
        [Context]$Context
    ) {
        $this.IsRelocationPromptActive = $false

        If($this.SaveButton.IsFocused() -EQ $true) {
            $this.SaveButton.Unfocus($Context)
        }

        If($this.CancelButton.IsFocused() -EQ $true) {
            $this.CancelButton.Unfocus($Context)
        }

        $this.UnfocusAllRelocationButtons($Context)

        [UIBase[]]$ExtraElements = @(
            $this.ErrorLabel,
            $this.SaveButton,
            $this.CancelButton,
            $this.RelocateHeaderLabel,
            $this.RelocateLine1Label,
            $this.RelocateLine2Label,
            $this.RelocateLine3Label,
            $this.RelocateLine4Label,
            $this.RelocateMoveButton,
            $this.RelocateLeaveButton,
            $this.RelocateBackButton
        )

        Foreach($Elem in $ExtraElements) {
            If(($null -NE $Elem) -AND ($Elem.IsActive() -EQ $true)) {
                $Elem.Deactivate($Context)
            }
        }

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
