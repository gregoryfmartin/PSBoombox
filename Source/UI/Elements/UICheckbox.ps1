using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# UICHECKBOX
#
###############################################################################

Class UICheckbox : UIBase {
    Static [String]$UnicodeBoxUnchecked = '[ ]'
    Static [String]$UnicodeBoxChecked   = "[`u{2713}]"
    Static [String]$AsciiBoxChecked     = '[X]'

    [UICheckboxState]$State
    [ATCoordinates]$DrawCoordinates
    [ScriptBlock]$OnToggle

    UICheckbox() : base() {
        $this.State                  = [UICheckboxState]::Unchecked
        $this.DrawCoordinates        = [ATCoordinates]::new(1, 1)
        $this.OnToggle               = $null
        $this.Dirty                  = $true
        $this.Behavior.CanHaveFocus  = $true
        $this.Prefix.ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::UICheckboxInactiveColor)
        $this.SetupStates()
    }

    UICheckbox(
        [String]$LabelText
    ) : base() {
        $this.Dirty                  = $true
        $this.State                  = [UICheckboxState]::Unchecked
        $this.DrawCoordinates        = [ATCoordinates]::new(1, 1)
        $this.OnToggle               = $null
        $this.Behavior.CanHaveFocus  = $true
        $this.Prefix.ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::UICheckboxInactiveColor)
        $this.SetUserData($LabelText)
        $this.SetupStates()
    }

    UICheckbox(
        [String]$LabelText,
        [ATCoordinates]$DrawCoordinates
    ) : base() {
        $this.Dirty                  = $true
        $this.State                  = [UICheckboxState]::Unchecked
        $this.DrawCoordinates        = $DrawCoordinates
        $this.OnToggle               = $null
        $this.Behavior.CanHaveFocus  = $true
        $this.Prefix.ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::UICheckboxInactiveColor)
        $this.SetUserData($LabelText)
        $this.SetupStates()
    }

    [Void]SetupStates() {
        $this.Subscribe(@{
            'SMUiElementInactive_OnEnter' = {
                Param(
                    [Context]$Context
                )

                [UICheckbox]$SelfElement = $Context.References[[SMUiElementStateMachine]::ContextSelfElement]

                $SelfElement.Prefix.ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::UICheckboxInactiveColor)
                $SelfElement.Dirty                  = $true
            }
            'SMUiElementActive_OnEnter' = {
                Param(
                    [Context]$Context
                )

                [UICheckbox]$SelfElement = $Context.References[[SMUiElementStateMachine]::ContextSelfElement]

                $SelfElement.Prefix.ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::UICheckboxActive)
                $SelfElement.Dirty                  = $true
            }
            'SMUiElementFocused_OnEnter' = {
                Param(
                    [Context]$Context
                )

                [UICheckbox]$SelfElement = $Context.References[[SMUiElementStateMachine]::ContextSelfElement]

                $SelfElement.Prefix.ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::UICheckboxHasFocus)
                $SelfElement.Prefix.Decorations     = [ATDecoration]@{
                    Italic = $true
                }
                $SelfElement.Dirty                  = $true
            }
            'SMUiElementFocused_OnExit' = {
                Param(
                    [Context]$Context
                )

                [UICheckbox]$SelfElement = $Context.References[[SMUiElementStateMachine]::ContextSelfElement]

                $SelfElement.Prefix.Decorations = [ATDecorationNone]::new()
                $SelfElement.Dirty              = $true
            }
            'SMUiElementFocused_OnUpdate' = {
                Param(
                    [Context]$Context
                )

                [UICheckbox]$SelfElement = $Context.References[[SMUiElementStateMachine]::ContextSelfElement]

                If(($null -NE $Context) -AND ($Context.References.ContainsKey([SMState]::ContextKeysPressed) -EQ $true)) {
                    [List[ConsoleKeyInfo]]$KeysPressed = $Context.References[[SMState]::ContextKeysPressed]

                    If($null -NE $KeysPressed) {
                        Foreach($KeyInfo in $KeysPressed) {
                            $SelfElement.HandleKey($KeyInfo)
                        }
                    }
                }
            }
        })
    }

    [Void]SetCoordinates(
        [ATCoordinates]$DrawCoordinates
    ) {
        $this.DrawCoordinates = ($null -EQ $DrawCoordinates) ? [ATCoordinates]::new(1, 1) : $DrawCoordinates
        $this.Dirty           = $true
    }

    [Boolean]IsChecked() {
        Return ($this.State -EQ [UICheckboxState]::Checked)
    }

    [Void]SetChecked(
        [Boolean]$Checked
    ) {
        [UICheckboxState]$TargetState = ($Checked -EQ $true) ? [UICheckboxState]::Checked : [UICheckboxState]::Unchecked

        If($this.State -NE $TargetState) {
            $this.State = $TargetState
            $this.Dirty = $true
        }
    }

    [Void]ToggleCheckbox() {
        Switch($this.State) {
            ([UICheckboxState]::Unchecked) {
                $this.State = [UICheckboxState]::Checked

                Break
            }

            ([UICheckboxState]::Checked) {
                $this.State = [UICheckboxState]::Unchecked

                Break
            }

            Default {
                # DO NOTHING
            }
        }

        $this.Dirty = $true

        If($null -NE $this.OnToggle) {
            $this.OnToggle.Invoke($this)
        }
    }

    [Void]HandleKey(
        [ConsoleKeyInfo]$KeyInfo
    ) {
        If(($KeyInfo.Key -EQ [ConsoleKey]::Spacebar) -OR ($KeyInfo.Key -EQ [ConsoleKey]::Enter)) {
            $this.ToggleCheckbox()
        }
    }

    [String]ToAnsiControlSequenceString() {
        [ATStringComposite]$Composite = [ATStringComposite]::new()

        Switch($this.State) {
            ([UICheckboxState]::Unchecked) {
                $Composite.CompositeActual.Add(
                    [ATString]@{
                        Prefix = [ATStringPrefix]@{
                            ForegroundColor = ($this.IsActive() -EQ $true) ? [ColorLibrary]::TextColor : [ColorLibrary]::UICheckboxInactiveColor
                            Coordinates     = $this.DrawCoordinates
                        }
                        UserData   = "$([UICheckbox]::UnicodeBoxUnchecked) "
                        UseATReset = $true
                    }
                )

                Break
            }

            ([UICheckboxState]::Checked) {
                [String]$CheckedText = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? [UICheckbox]::AsciiBoxChecked : [UICheckbox]::UnicodeBoxChecked

                $Composite.CompositeActual.Add(
                    [ATString]@{
                        Prefix = [ATStringPrefix]@{
                            ForegroundColor = ($this.IsActive() -EQ $true) ? [ColorLibrary]::UICheckboxChecked : [ColorLibrary]::UICheckboxInactiveColor
                            Coordinates     = $this.DrawCoordinates
                        }
                        UserData   = "$($CheckedText) "
                        UseATReset = $true
                    }
                )

                Break
            }

            Default {
                $Composite.CompositeActual.Add(
                    [ATString]@{
                        Prefix = [ATStringPrefix]@{
                            ForegroundColor = ($this.IsActive() -EQ $true) ? [ColorLibrary]::TextColor : [ColorLibrary]::UICheckboxInactiveColor
                            Coordinates     = $this.DrawCoordinates
                        }
                        UserData   = "$([UICheckbox]::UnicodeBoxUnchecked) "
                        UseATReset = $true
                    }
                )

                Break
            }
        }

        $Composite.CompositeActual.Add(
            [ATString]@{
                Prefix = [ATStringPrefix]@{
                    ForegroundColor = $this.Prefix.ForegroundColor
                    Decorations     = $this.Prefix.Decorations
                }
                UserData   = "$($this.UserData)"
                UseATReset = $true
            }
        )

        Return "$($Composite.ToAnsiControlSequenceString())"
    }
}
