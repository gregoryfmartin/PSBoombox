using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# UI RADIO EQUALIZER PANEL
#
# FULL-WIDTH EMBEDDED 10-BAND ISO GRAPHIC EQUALIZER PANEL DEDICATED TO RADIO
# MODE WITH PREAMP, PRESET CYCLING, INLINE CUSTOM PRESET SAVING, AND FLAT
# RESET BOUND EXCLUSIVELY TO RADIOEQUALIZERSERVICE.
#
###############################################################################

Class UIRadioEqualizerPanel : UIPanel {
    [UIButton]$ToggleEqButton
    [UIButton]$PresetButton
    [UIButton]$SavePresetButton
    [UIButton]$DeletePresetButton
    [UIButton]$FlatButton
    [UILabel]$StatusLineLabel
    [UILabel]$DividerRuleLabel
    [UILabel]$SavePromptLabel
    [UITextInput]$PresetNameInput
    [UIButton]$ConfirmSaveButton
    [UIButton]$CancelSaveButton
    [UIVerticalSlider]$PreampSlider
    [UIVerticalSlider[]]$BandSliders
    [List[UILabel]]$VerticalDividerLabels
    [Boolean]$ShowDividerRule
    [Int]$CurrentBarHeight
    [Boolean]$IsNamingPreset
    [Boolean]$NamingRowClearDirty
    [Int]$LastFocusedSliderKey
    [Int]$NamingFocusSlot
    [String]$InlineStatusOverride
    [Int]$BandStepCols
    [Int]$SliderStartCol
    [ScriptBlock]$OnToggleEq
    [ScriptBlock]$OnCyclePreset
    [ScriptBlock]$OnPreampChanged
    [ScriptBlock]$OnBandChanged
    [ScriptBlock]$OnSavePreset
    [ScriptBlock]$OnDeletePreset
    [ScriptBlock]$OnResetFlat

    UIRadioEqualizerPanel(
        [Int]$TopRow,
        [Int]$BottomRow,
        [Int]$LeftCol,
        [Int]$RightCol
    ) : base() {
        $this.LeftTop               = [ATCoordinates]::new($TopRow, $LeftCol)
        $this.RightBottom           = [ATCoordinates]::new($BottomRow, $RightCol)
        $this.VerticalDividerLabels = [List[UILabel]]::new()
        $this.ShowDividerRule       = $false
        $this.CurrentBarHeight      = 9
        $this.IsNamingPreset        = $false
        $this.NamingRowClearDirty  = $false
        $this.LastFocusedSliderKey = 11
        $this.NamingFocusSlot      = 0
        $this.InlineStatusOverride = ''
        $this.BandStepCols         = 6
        $this.SliderStartCol       = $LeftCol + 16
        $this.OnToggleEq           = $null
        $this.OnCyclePreset        = $null
        $this.OnPreampChanged      = $null
        $this.OnBandChanged        = $null
        $this.OnSavePreset         = $null
        $this.OnDeletePreset       = $null
        $this.OnResetFlat          = $null

        $this.UpdateDimensions()
        $this.SetupTitle('Equalizer', [ColorLibrary]::TextActiveColor)

        [UIRadioEqualizerPanel]$SelfPanel = $this
        [Int]$ControlRow                  = $TopRow + 1
        [Int]$SliderTopRow                = $TopRow + 2
        [Int]$RightInfoCol                = $LeftCol + 58
        [Int]$RightInfoWidth              = [Math]::Max(18, ($RightCol - $RightInfoCol - 1))

        $this.ToggleEqButton = [UIButton]::new('EQ: Off', [ATCoordinates]::new($ControlRow, ($LeftCol + 2)), {
            Param(
                [Context]$ActionContext
            )

            If($null -NE $SelfPanel.OnToggleEq) {
                $SelfPanel.OnToggleEq.Invoke($ActionContext)
            }
        }.GetNewClosure())

        $this.PresetButton = [UIButton]::new($this.FormatPresetButtonLabel('Flat'), [ATCoordinates]::new($ControlRow, ($LeftCol + 13)), {
            Param(
                [Context]$ActionContext
            )

            If($null -NE $SelfPanel.OnCyclePreset) {
                $SelfPanel.OnCyclePreset.Invoke(1)
            }
        }.GetNewClosure())

        $this.SavePresetButton = [UIButton]::new('Save', [ATCoordinates]::new($ControlRow, ($LeftCol + 35)), {
            Param(
                [Context]$ActionContext
            )

            $SelfPanel.EnterNamingMode('', $ActionContext)
        }.GetNewClosure())

        $this.DeletePresetButton = [UIButton]::new('Del', [ATCoordinates]::new($ControlRow, ($LeftCol + 43)), {
            Param(
                [Context]$ActionContext
            )

            If($null -NE $SelfPanel.OnDeletePreset) {
                $SelfPanel.OnDeletePreset.Invoke($ActionContext)
            }
        }.GetNewClosure())

        $this.FlatButton = [UIButton]::new('Flat', [ATCoordinates]::new($ControlRow, ($LeftCol + 50)), {
            Param(
                [Context]$ActionContext
            )

            If($null -NE $SelfPanel.OnResetFlat) {
                $SelfPanel.OnResetFlat.Invoke($ActionContext)
            }
        }.GetNewClosure())

        $this.StatusLineLabel = [UILabel]::new(
            '',
            [ATCoordinates]::new($ControlRow, $RightInfoCol),
            [ColorLibrary]::BoomboxFooterStatus,
            $RightInfoWidth
        )

        [Int]$NameInputWidth = [Math]::Clamp(($RightInfoWidth - 20), 10, 24)
        $this.SavePromptLabel = [UILabel]::new(
            'Name:',
            [ATCoordinates]::new($ControlRow, $RightInfoCol),
            [ColorLibrary]::BoomboxModalBorder,
            5
        )
        $this.PresetNameInput = [UITextInput]::new(
            'Preset name...',
            [ATCoordinates]::new($ControlRow, ($RightInfoCol + 6)),
            32,
            '',
            $NameInputWidth
        )
        $this.PresetNameInput.OnSubmit = {
            Param(
                [Context]$SubmitContext
            )

            $SelfPanel.SubmitNamingPreset($SubmitContext)
        }.GetNewClosure()

        $this.ConfirmSaveButton = [UIButton]::new('OK', [ATCoordinates]::new($ControlRow, ($RightInfoCol + 7 + $NameInputWidth)), {
            Param(
                [Context]$ActionContext
            )

            $SelfPanel.SubmitNamingPreset($ActionContext)
        }.GetNewClosure())

        $this.CancelSaveButton = [UIButton]::new('Cancel', [ATCoordinates]::new($ControlRow, ($RightInfoCol + 13 + $NameInputWidth)), {
            Param(
                [Context]$ActionContext
            )

            $SelfPanel.ExitNamingMode($ActionContext, 'Cancelled preset save.')
        }.GetNewClosure())

        # OPTIONAL HORIZONTAL DIVIDER, LEFT DB SCALE, AND UP TO 15 VERTICAL DIVIDER SEGMENTS
        [String]$DividerChar   = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? '-' : ([String][Char]0x2500)
        [String]$RuleText      = $DividerChar * [Math]::Max(1, ($this.Width - 1))
        $this.DividerRuleLabel = [UILabel]::new($RuleText, [ATCoordinates]::new(($TopRow + 2), ($LeftCol + 1)), [ColorLibrary]::BoomboxEqSliderTrack, [Math]::Max(1, ($this.Width - 1)))

        $this.UiElementListing[30] = [UILabel]::new('+12', [ATCoordinates]::new(($SliderTopRow + 1), ($LeftCol + 2)), [ColorLibrary]::BoomboxFooterHint, 3)
        $this.UiElementListing[31] = [UILabel]::new(' +6', [ATCoordinates]::new(($SliderTopRow + 3), ($LeftCol + 2)), [ColorLibrary]::BoomboxFooterHint, 3)
        $this.UiElementListing[32] = [UILabel]::new('  0', [ATCoordinates]::new(($SliderTopRow + 5), ($LeftCol + 2)), [ColorLibrary]::BoomboxEqSliderZero, 3)
        $this.UiElementListing[33] = [UILabel]::new(' -6', [ATCoordinates]::new(($SliderTopRow + 7), ($LeftCol + 2)), [ColorLibrary]::BoomboxFooterHint, 3)
        $this.UiElementListing[34] = [UILabel]::new('-12', [ATCoordinates]::new(($SliderTopRow + 9), ($LeftCol + 2)), [ColorLibrary]::BoomboxFooterHint, 3)

        [String]$VertDivider = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? '|' : "`u{2502}"

        For([Int]$DivIdx = 0; $DivIdx -LT 15; $DivIdx++) {
            [UILabel]$DivSeg = [UILabel]::new(
                $VertDivider,
                [ATCoordinates]::new(($SliderTopRow + $DivIdx), ($LeftCol + 12)),
                [ColorLibrary]::BoomboxEqSliderTrack,
                1
            )

            $this.VerticalDividerLabels.Add($DivSeg)
            $this.UiElementListing[(35 + $DivIdx)] = $DivSeg
        }

        $this.PreampSlider = [UIVerticalSlider]::new('Pre', [ATCoordinates]::new($SliderTopRow, ($LeftCol + 6)), 0, -12, 12, 1)
        $this.PreampSlider.OnValueChanged = {
            Param(
                [UIVerticalSlider]$Slider
            )

            If($null -NE $SelfPanel.OnPreampChanged) {
                $SelfPanel.OnPreampChanged.Invoke($Slider.CurrentValue)
            }
        }.GetNewClosure()

        $this.BandSliders = [UIVerticalSlider[]]::new([MMEqualizerService]::BandCount)
        $this.ComputeSliderGeometry($LeftCol, $RightCol)

        For([Int]$BIdx = 0; $BIdx -LT [MMEqualizerService]::BandCount; $BIdx++) {
            [Int]$CaptureIdx          = $BIdx
            [String]$BandLabel        = [MMEqualizerService]::BandLabels[$BIdx]
            [Int]$BandCol             = $this.SliderStartCol + ($BIdx * $this.BandStepCols)
            [UIVerticalSlider]$Slider = [UIVerticalSlider]::new($BandLabel, [ATCoordinates]::new($SliderTopRow, $BandCol), 0, -12, 12, 1)

            $Slider.OnValueChanged = {
                Param(
                    [UIVerticalSlider]$ChangedSlider
                )

                If($null -NE $SelfPanel.OnBandChanged) {
                    $SelfPanel.OnBandChanged.Invoke($CaptureIdx, $ChangedSlider.CurrentValue)
                }
            }.GetNewClosure()

            $this.BandSliders[$BIdx]            = $Slider
            $this.UiElementListing[(11 + $BIdx)] = $Slider
        }

        $this.UiElementListing[1]  = $this.ToggleEqButton
        $this.UiElementListing[2]  = $this.PresetButton
        $this.UiElementListing[3]  = $this.SavePresetButton
        $this.UiElementListing[4]  = $this.DeletePresetButton
        $this.UiElementListing[5]  = $this.FlatButton
        $this.UiElementListing[7]  = $this.StatusLineLabel
        $this.UiElementListing[8]  = $this.DividerRuleLabel
        $this.UiElementListing[10] = $this.PreampSlider

        $this.ApplyVerticalLayout($TopRow, $BottomRow, $LeftCol, $RightCol)
    }

    [Void]ComputeSliderGeometry(
        [Int]$LeftCol,
        [Int]$RightCol
    ) {
        [Int]$AvailableWidth = [Math]::Max(54, ($RightCol - ($LeftCol + 14) - 2))
        [Int]$Step           = [Math]::Clamp([Int][Math]::Floor($AvailableWidth / 10), 6, 9)
        $this.BandStepCols   = $Step
        [Int]$UsedWidth      = ($Step * 9) + 5
        [Int]$ExtraPadding   = [Math]::Max(0, [Int][Math]::Floor(($AvailableWidth - $UsedWidth) / 2))
        $this.SliderStartCol = $LeftCol + 14 + $ExtraPadding
    }

    [Void]ApplyVerticalLayout(
        [Int]$TopRow,
        [Int]$BottomRow,
        [Int]$LeftCol,
        [Int]$RightCol
    ) {
        [Int]$PanelHeight  = $BottomRow - $TopRow
        [Int]$SliderTopRow = $TopRow + 2
        [Int]$BarHeight    = 9
        [Boolean]$ShowRule = $false

        If($PanelHeight -GE 18) {
            $ShowRule     = $true
            $SliderTopRow = $TopRow + 3
            $BarHeight    = 13
        } Elseif($PanelHeight -GE 16) {
            $ShowRule     = $true
            $SliderTopRow = $TopRow + 3
            $BarHeight    = 11
        } Elseif($PanelHeight -GE 14) {
            $ShowRule     = $true
            $SliderTopRow = $TopRow + 3
            $BarHeight    = 9
        } Elseif($PanelHeight -GE 13) {
            $ShowRule     = $false
            $SliderTopRow = $TopRow + 2
            $BarHeight    = 9
        } Else {
            $ShowRule          = $false
            $SliderTopRow      = $TopRow + 2
            [Int]$RawBar       = [Math]::Max(5, ($PanelHeight - 4))
            $BarHeight         = (($RawBar -BAND 1) -EQ 0) ? ($RawBar - 1) : $RawBar
        }

        $this.ShowDividerRule  = $ShowRule
        $this.CurrentBarHeight = $BarHeight

        [Int]$RuleWidth      = [Math]::Max(1, ($this.Width - 1))
        [String]$DividerChar = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? '-' : ([String][Char]0x2500)
        [String]$RuleText    = $DividerChar * $RuleWidth

        $this.DividerRuleLabel.SetText($RuleText)
        $this.DividerRuleLabel.SetActiveColor([ColorLibrary]::BoomboxEqSliderTrack)
        $this.DividerRuleLabel.SetLayout([ATCoordinates]::new(($TopRow + 2), ($LeftCol + 1)), $RuleWidth)

        [Int]$HalfBar    = [Math]::Max(1, [Int][Math]::Floor(($BarHeight - 1) / 2))
        [Int]$QuarterBar = [Math]::Max(1, [Int][Math]::Floor($HalfBar / 2))

        ($this.UiElementListing[30] -AS [UILabel]).SetLayout([ATCoordinates]::new(($SliderTopRow + 1), ($LeftCol + 2)), 3)
        ($this.UiElementListing[31] -AS [UILabel]).SetLayout([ATCoordinates]::new(($SliderTopRow + 1 + $QuarterBar), ($LeftCol + 2)), 3)
        ($this.UiElementListing[32] -AS [UILabel]).SetLayout([ATCoordinates]::new(($SliderTopRow + 1 + $HalfBar), ($LeftCol + 2)), 3)
        ($this.UiElementListing[33] -AS [UILabel]).SetLayout([ATCoordinates]::new(($SliderTopRow + 1 + $HalfBar + $QuarterBar), ($LeftCol + 2)), 3)
        ($this.UiElementListing[34] -AS [UILabel]).SetLayout([ATCoordinates]::new(($SliderTopRow + $BarHeight), ($LeftCol + 2)), 3)

        [Int]$DivCount = [Math]::Min($this.VerticalDividerLabels.Count, ($BarHeight + 2))

        For([Int]$DivIdx = 0; $DivIdx -LT $this.VerticalDividerLabels.Count; $DivIdx++) {
            [Int]$DivRow = ($DivIdx -LT $DivCount) ? ($SliderTopRow + $DivIdx) : ($SliderTopRow + $DivCount - 1)
            $this.VerticalDividerLabels[$DivIdx].SetActiveColor([ColorLibrary]::BoomboxEqSliderTrack)
            $this.VerticalDividerLabels[$DivIdx].SetLayout([ATCoordinates]::new($DivRow, ($LeftCol + 12)), 1)
        }

        $this.PreampSlider.SetBarHeight($BarHeight)
        $this.PreampSlider.SetCoordinates([ATCoordinates]::new($SliderTopRow, ($LeftCol + 6)))
        $this.ComputeSliderGeometry($LeftCol, $RightCol)

        For([Int]$BIdx = 0; $BIdx -LT [MMEqualizerService]::BandCount; $BIdx++) {
            [Int]$BandCol = $this.SliderStartCol + ($BIdx * $this.BandStepCols)
            $this.BandSliders[$BIdx].SetBarHeight($BarHeight)
            $this.BandSliders[$BIdx].SetCoordinates([ATCoordinates]::new($SliderTopRow, $BandCol))
        }
    }

    [Void]Resize(
        [Int]$TopRow,
        [Int]$BottomRow,
        [Int]$LeftCol,
        [Int]$RightCol
    ) {
        $this.SetBounds([ATCoordinates]::new($TopRow, $LeftCol), [ATCoordinates]::new($BottomRow, $RightCol))

        [Int]$ControlRow     = $TopRow + 1
        [Int]$RightInfoCol   = $LeftCol + 58
        [Int]$RightInfoWidth = [Math]::Max(18, ($RightCol - $RightInfoCol - 1))
        [Int]$NameInputWidth = [Math]::Clamp(($RightInfoWidth - 20), 10, 24)

        $this.ToggleEqButton.SetCoordinates([ATCoordinates]::new($ControlRow, ($LeftCol + 2)))
        $this.PresetButton.SetCoordinates([ATCoordinates]::new($ControlRow, ($LeftCol + 13)))
        $this.SavePresetButton.SetCoordinates([ATCoordinates]::new($ControlRow, ($LeftCol + 35)))
        $this.DeletePresetButton.SetCoordinates([ATCoordinates]::new($ControlRow, ($LeftCol + 43)))
        $this.FlatButton.SetCoordinates([ATCoordinates]::new($ControlRow, ($LeftCol + 50)))
        $this.StatusLineLabel.SetLayout([ATCoordinates]::new($ControlRow, $RightInfoCol), $RightInfoWidth)

        $this.SavePromptLabel.SetLayout([ATCoordinates]::new($ControlRow, $RightInfoCol), 5)
        $this.PresetNameInput.SetLayout([ATCoordinates]::new($ControlRow, ($RightInfoCol + 6)), $NameInputWidth)
        $this.ConfirmSaveButton.SetCoordinates([ATCoordinates]::new($ControlRow, ($RightInfoCol + 7 + $NameInputWidth)))
        $this.CancelSaveButton.SetCoordinates([ATCoordinates]::new($ControlRow, ($RightInfoCol + 13 + $NameInputWidth)))

        $this.ApplyVerticalLayout($TopRow, $BottomRow, $LeftCol, $RightCol)

        $this.NamingRowClearDirty = $true
        $this.SetAllElementsDirty()
    }

    [String]FormatPresetButtonLabel(
        [String]$PresetName
    ) {
        [String]$SafeName = ($null -EQ $PresetName) ? 'Flat' : $PresetName
        [String]$Padded   = Format-PaddedText $SafeName 14

        Return "< $($Padded) >"
    }

    [Void]SetInlineStatus(
        [String]$Message,
        [Boolean]$IsError
    ) {
        $this.InlineStatusOverride = ($null -EQ $Message) ? '' : $Message
        $this.StatusLineLabel.SetActiveColor(($IsError -EQ $true) ? [ColorLibrary]::BoomboxFooterError : [ColorLibrary]::BoomboxFooterStatus)
        $this.StatusLineLabel.SetText($this.InlineStatusOverride)
    }

    [Void]SyncFromService(
        [MMEqualizerService]$EqService
    ) {
        If($null -EQ $EqService) {
            Return
        }

        $this.ToggleEqButton.SetLabel(($EqService.Enabled -EQ $true) ? 'EQ: On ' : 'EQ: Off')
        $this.PresetButton.SetLabel($this.FormatPresetButtonLabel($EqService.ActivePresetName))

        $this.PreampSlider.SetValueSilent($EqService.PreampDb)
        $this.PreampSlider.SetEqEnabled($EqService.Enabled)

        For([Int]$Idx = 0; $Idx -LT [MMEqualizerService]::BandCount; $Idx++) {
            $this.BandSliders[$Idx].SetValueSilent($EqService.BandGainsDb[$Idx])
            $this.BandSliders[$Idx].SetEqEnabled($EqService.Enabled)
        }

        If(($this.IsNamingPreset -EQ $false) -AND ($this.InlineStatusOverride.Length -EQ 0)) {
            $this.StatusLineLabel.SetActiveColor([ColorLibrary]::BoomboxFooterStatus)
            $this.StatusLineLabel.SetText('')
        }
    }

    [Void]EnterNamingMode(
        [String]$InitialName,
        [Context]$Context
    ) {
        $this.IsNamingPreset       = $true
        $this.NamingRowClearDirty  = $true
        $this.NamingFocusSlot      = 0
        $this.InlineStatusOverride = ''

        $this.UnfocusAllElements($Context)

        If($this.SavePromptLabel.IsActive() -EQ $false) {
            $this.SavePromptLabel.Activate($Context)
        }

        If($this.PresetNameInput.IsActive() -EQ $false) {
            $this.PresetNameInput.Activate($Context)
        }

        If($this.ConfirmSaveButton.IsActive() -EQ $false) {
            $this.ConfirmSaveButton.Activate($Context)
        }

        If($this.CancelSaveButton.IsActive() -EQ $false) {
            $this.CancelSaveButton.Activate($Context)
        }

        $this.PresetNameInput.SetTextAndMoveEnd($InitialName)

        If($this.PresetNameInput.IsFocused() -EQ $false) {
            $this.PresetNameInput.Focus($Context)
        }

        $this.SavePromptLabel.Dirty   = $true
        $this.PresetNameInput.Dirty   = $true
        $this.ConfirmSaveButton.Dirty = $true
        $this.CancelSaveButton.Dirty  = $true
    }

    [Void]ExitNamingMode(
        [Context]$Context,
        [String]$StatusMsg
    ) {
        $this.IsNamingPreset      = $false
        $this.NamingRowClearDirty = $true

        If($this.PresetNameInput.IsFocused() -EQ $true) {
            $this.PresetNameInput.Unfocus($Context)
        }

        If($this.ConfirmSaveButton.IsFocused() -EQ $true) {
            $this.ConfirmSaveButton.Unfocus($Context)
        }

        If($this.CancelSaveButton.IsFocused() -EQ $true) {
            $this.CancelSaveButton.Unfocus($Context)
        }

        If($this.SavePromptLabel.IsActive() -EQ $true) {
            $this.SavePromptLabel.Deactivate($Context)
        }

        If($this.PresetNameInput.IsActive() -EQ $true) {
            $this.PresetNameInput.Deactivate($Context)
        }

        If($this.ConfirmSaveButton.IsActive() -EQ $true) {
            $this.ConfirmSaveButton.Deactivate($Context)
        }

        If($this.CancelSaveButton.IsActive() -EQ $true) {
            $this.CancelSaveButton.Deactivate($Context)
        }

        $this.StatusLineLabel.Dirty = $true

        If(($null -NE $StatusMsg) -AND ($StatusMsg.Length -GT 0)) {
            $this.SetInlineStatus($StatusMsg, $false)
        }

        [Int]$TargetFocus = (($this.LastFocusedSliderKey -GE 10) -AND ($this.LastFocusedSliderKey -LE 20)) ? $this.LastFocusedSliderKey : 11
        $this.FocusElementByKey($TargetFocus, $Context)
    }

    [Void]SubmitNamingPreset(
        [Context]$Context
    ) {
        [String]$EnteredName = $this.PresetNameInput.Text.Trim()

        If($null -NE $this.OnSavePreset) {
            [Object[]]$ResultArr = $this.OnSavePreset.Invoke($EnteredName)
            [Object]$RawFirst    = (($null -NE $ResultArr) -AND ($ResultArr.Count -GT 0)) ? $ResultArr[0] : $null
            [Hashtable]$Result   = ($null -NE $RawFirst) ? ($RawFirst -AS [Hashtable]) : @{ Success = $false; Message = 'Save failed.' }

            If(($null -NE $Result) -AND ($Result.Success -EQ $true)) {
                $this.ExitNamingMode($Context, $Result.Message)
            } Else {
                $this.PresetNameInput.SetTextAndMoveEnd($EnteredName)
            }
        }
    }

    [Void]UpdateNamingFocus(
        [Int]$Direction,
        [Context]$Context
    ) {
        [Int]$NextSlot = ($this.NamingFocusSlot + $Direction + 3) % 3

        If($this.PresetNameInput.IsFocused() -EQ $true) {
            $this.PresetNameInput.Unfocus($Context)
        }

        If($this.ConfirmSaveButton.IsFocused() -EQ $true) {
            $this.ConfirmSaveButton.Unfocus($Context)
        }

        If($this.CancelSaveButton.IsFocused() -EQ $true) {
            $this.CancelSaveButton.Unfocus($Context)
        }

        $this.NamingFocusSlot = $NextSlot

        Switch($NextSlot) {
            0 {
                $this.PresetNameInput.Focus($Context)
                Break
            }

            1 {
                $this.ConfirmSaveButton.Focus($Context)
                Break
            }

            2 {
                $this.CancelSaveButton.Focus($Context)
                Break
            }
        }
    }

    [Boolean]HandlePanelKey(
        [ConsoleKeyInfo]$KeyInfo,
        [Context]$Context,
        [MMEqualizerService]$EqService
    ) {
        If($this.IsNamingPreset -EQ $true) {
            If($KeyInfo.Key -EQ [ConsoleKey]::Escape) {
                $this.ExitNamingMode($Context, 'Preset save cancelled.')
                $this.SyncFromService($EqService)

                Return $true
            }

            If($KeyInfo.Key -EQ [ConsoleKey]::Tab) {
                [Int]$Dir = (($KeyInfo.Modifiers -BAND [ConsoleModifiers]::Shift) -EQ [ConsoleModifiers]::Shift) ? -1 : 1
                $this.UpdateNamingFocus($Dir, $Context)

                Return $true
            }

            Switch($this.NamingFocusSlot) {
                0 {
                    $this.PresetNameInput.HandleKey($KeyInfo, $Context)
                    Break
                }

                1 {
                    $this.ConfirmSaveButton.HandleKey($KeyInfo, $Context)
                    Break
                }

                2 {
                    $this.CancelSaveButton.HandleKey($KeyInfo, $Context)
                    Break
                }
            }

            Return $true
        }

        [Int]$CurKey = $this.ActiveIndex

        If(($CurKey -GE 10) -AND ($CurKey -LE 20)) {
            If($KeyInfo.Key -EQ [ConsoleKey]::LeftArrow) {
                If($CurKey -EQ 10) {
                    $this.FocusElementByKey(5, $Context)
                } Else {
                    [Int]$PrevSlider           = $CurKey - 1
                    $this.LastFocusedSliderKey = $PrevSlider
                    $this.FocusElementByKey($PrevSlider, $Context)
                }

                Return $true
            }

            If($KeyInfo.Key -EQ [ConsoleKey]::RightArrow) {
                If($CurKey -EQ 20) {
                    $this.FocusElementByKey(1, $Context)
                } Else {
                    [Int]$NextSlider           = $CurKey + 1
                    $this.LastFocusedSliderKey = $NextSlider
                    $this.FocusElementByKey($NextSlider, $Context)
                }

                Return $true
            }

            If(($KeyInfo.Key -EQ [ConsoleKey]::B) -AND ($KeyInfo.Modifiers -EQ [ConsoleModifiers]::None)) {
                Return $false
            }

            If($this.InlineStatusOverride.Length -GT 0) {
                $this.InlineStatusOverride = ''
                $this.StatusLineLabel.SetText('')
            }
            [UIVerticalSlider]$Slider  = $this.UiElementListing[$CurKey] -AS [UIVerticalSlider]

            If($null -NE $Slider) {
                $Slider.HandleKey($KeyInfo)
            }

            Return $true
        }

        If(($CurKey -GE 1) -AND ($CurKey -LE 5)) {
            If($KeyInfo.Key -EQ [ConsoleKey]::LeftArrow) {
                If($CurKey -EQ 1) {
                    $this.LastFocusedSliderKey = 20
                    $this.FocusElementByKey(20, $Context)
                } Else {
                    $this.FocusElementByKey(($CurKey - 1), $Context)
                }

                Return $true
            }

            If($KeyInfo.Key -EQ [ConsoleKey]::RightArrow) {
                If($CurKey -EQ 5) {
                    $this.LastFocusedSliderKey = 10
                    $this.FocusElementByKey(10, $Context)
                } Else {
                    $this.FocusElementByKey(($CurKey + 1), $Context)
                }

                Return $true
            }

            If($KeyInfo.Key -EQ [ConsoleKey]::DownArrow) {
                [Int]$RestoreSlider = (($this.LastFocusedSliderKey -GE 10) -AND ($this.LastFocusedSliderKey -LE 20)) ? $this.LastFocusedSliderKey : 11
                $this.FocusElementByKey($RestoreSlider, $Context)

                Return $true
            }

            [UIButton]$Btn = $this.UiElementListing[$CurKey] -AS [UIButton]

            If($null -NE $Btn) {
                $Btn.HandleKey($KeyInfo, $Context)
            }

            Return $true
        }

        Return $false
    }

    [Void]FocusDefaultEntry(
        [Context]$Context
    ) {
        [Int]$Target = (($this.LastFocusedSliderKey -GE 10) -AND ($this.LastFocusedSliderKey -LE 20)) ? $this.LastFocusedSliderKey : 11
        $this.FocusElementByKey($Target, $Context)
    }

    [Void]SetAllElementsDirty() {
        ([UIPanel]$this).SetAllElementsDirty()

        $this.SavePromptLabel.Dirty   = $true
        $this.PresetNameInput.Dirty   = $true
        $this.ConfirmSaveButton.Dirty = $true
        $this.CancelSaveButton.Dirty  = $true
    }

    [Void]Deactivate(
        [Context]$Context
    ) {
        If($this.IsNamingPreset -EQ $true) {
            $this.IsNamingPreset      = $false
            $this.NamingRowClearDirty = $true

            If($this.PresetNameInput.IsFocused() -EQ $true) {
                $this.PresetNameInput.Unfocus($Context)
            }

            If($this.ConfirmSaveButton.IsFocused() -EQ $true) {
                $this.ConfirmSaveButton.Unfocus($Context)
            }

            If($this.CancelSaveButton.IsFocused() -EQ $true) {
                $this.CancelSaveButton.Unfocus($Context)
            }

            If($this.SavePromptLabel.IsActive() -EQ $true) {
                $this.SavePromptLabel.Deactivate($Context)
            }

            If($this.PresetNameInput.IsActive() -EQ $true) {
                $this.PresetNameInput.Deactivate($Context)
            }

            If($this.ConfirmSaveButton.IsActive() -EQ $true) {
                $this.ConfirmSaveButton.Deactivate($Context)
            }

            If($this.CancelSaveButton.IsActive() -EQ $true) {
                $this.CancelSaveButton.Deactivate($Context)
            }
        }

        ([UIPanel]$this).Deactivate($Context)
    }

    [Void]Draw() {
        If($this.Width -GE 1) {
            ([UIContainer]$this).Draw()
        }

        If($this.NamingRowClearDirty -EQ $true) {
            [Int]$ControlRow    = $this.LeftTop.Row.Value + 1
            [Int]$RightInfoCol  = $this.LeftTop.Column.Value + 58
            [Int]$ClearLen      = [Math]::Max(1, ($this.RightBottom.Column.Value - $RightInfoCol))
            [String]$ClearTxt   = ' ' * $ClearLen
            [ATString]$ClrSlice = [ATString]@{
                Prefix = [ATStringPrefix]@{
                    Coordinates = [ATCoordinates]::new($ControlRow, $RightInfoCol)
                }
                UserData   = $ClearTxt
                UseATReset = $true
            }

            Write-Host "$($ClrSlice.ToAnsiControlSequenceString())" -NoNewline

            $this.NamingRowClearDirty = $false
        }

        Foreach($Key in $this.GetSortedElementKeys()) {
            If(($Key -EQ 7) -AND ($this.IsNamingPreset -EQ $true)) {
                Continue
            }

            If(($Key -EQ 8) -AND ($this.ShowDividerRule -EQ $false)) {
                Continue
            }

            If(($Key -GE 35) -AND ($Key -GE (35 + $this.CurrentBarHeight + 2))) {
                Continue
            }

            [UIBase]$UiElement = $this.UiElementListing[$Key] -AS [UIBase]

            If($null -NE $UiElement) {
                $UiElement.Draw()
            }
        }

        If($this.IsNamingPreset -EQ $true) {
            $this.SavePromptLabel.Draw()
            $this.PresetNameInput.Draw()
            $this.ConfirmSaveButton.Draw()
            $this.CancelSaveButton.Draw()
        }

        $this.Dirty = $false
    }
}