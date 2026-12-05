using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# FINITE STATE MACHINE IMPLEMENTATION
#
# SMSTATEMACHINE
#
# THE STATE MACHINE DEFINITION.
#
###############################################################################

Class SMStateMachine {
    Static [Int]$TotalInvalidTransitions = 0
    Static [String]$LastGlobalWarning     = ''
    Static [String]$LastGlobalError       = ''

    [String]$CurrentState
    [Dictionary[String, SMState]]$States
    [List[SMTransition]]$Transitions
    [String]$LastWarning
    [String]$LastError
    [Int]$InvalidTransitionCount

    SMStateMachine(
        [String]$InitialState
    ) {
        $this.CurrentState           = $InitialState
        $this.States                 = [Dictionary[String, SMState]]::new()
        $this.Transitions            = [List[SMTransition]]::new()
        $this.LastWarning            = ''
        $this.LastError              = ''
        $this.InvalidTransitionCount = 0
    }

    Static [Void]ResetDiagnostics() {
        [SMStateMachine]::TotalInvalidTransitions = 0
        [SMStateMachine]::LastGlobalWarning       = ''
        [SMStateMachine]::LastGlobalError         = ''
    }

    [Boolean]CanTrigger(
        [String]$StateEvent
    ) {
        If(($null -EQ $StateEvent) -OR ($StateEvent.Length -EQ 0)) {
            Return $false
        }

        Foreach($Transition in $this.Transitions) {
            If(($Transition.FromState -EQ $this.CurrentState) -AND ($Transition.UserEvent -EQ $StateEvent)) {
                Return $true
            }
        }

        Return $false
    }

    [Void]AddState(
        [SMState]$State
    ) {
        $this.States[$State.Name] = $State
    }

    [Void]AddStates(
        [SMState[]]$States
    ) {
        Foreach($State in $States) {
            $this.States[$State.Name] = $State
        }
    }

    [Void]AddTransition(
        [SMTransition]$Transition
    ) {
        $this.Transitions.Add($Transition)
    }

    [Void]AddTransitions(
        [SMTransition[]]$Transitions
    ) {
        Foreach($Transition in $Transitions) {
            $this.Transitions.Add($Transition)
        }
    }

    [Void]Update(
        [Context]$Context
    ) {
        [SMState]$CurrentStateObject = $this.States[$this.CurrentState]

        If(($null -NE $CurrentStateObject) -AND ($null -NE $CurrentStateObject.OnUpdate)) {
            If($null -NE $Context) {
                $Context.References[[SMState]::ContextSelfState] = $CurrentStateObject
            }

            Try {
                $CurrentStateObject.OnUpdate.Invoke(@($Context))
            } Catch {
                $this.LastError                  = $_.Exception.Message
                [SMStateMachine]::LastGlobalError = $this.LastError
            }
        }
    }

    [Void]Trigger(
        [String]$StateEvent,
        [Context]$Context
    ) {
        # FIND A VALID TRANSITION FOR THE CURRENT STATE AND EVENT
        [SMTransition]$ValidTransition = $null

        Foreach($Transition in $this.Transitions) {
            If(($Transition.FromState -EQ $this.CurrentState) -AND ($Transition.UserEvent -EQ $StateEvent)) {
                $ValidTransition = $Transition

                Break
            }
        }

        # HANDLE INVALID EVENTS SILENTLY WITHOUT CONSOLE STREAM POLLUTION
        If($null -EQ $ValidTransition) {
            [String]$WarnMsg                   = "Event '$($StateEvent)' is not valid for current state '$($this.CurrentState)'."
            $this.LastWarning                  = $WarnMsg
            $this.InvalidTransitionCount++
            [SMStateMachine]::TotalInvalidTransitions++
            [SMStateMachine]::LastGlobalWarning = $WarnMsg

            Return
        }

        [String]$NextStateName    = $ValidTransition.ToState
        [SMState]$CurrentStateObj = $this.States[$this.CurrentState]
        [SMState]$NextStateObj    = $this.States[$NextStateName]

        # STEP 1: EXECUTE ONEXIT FOR THE CURRENT STATE
        If(($null -NE $CurrentStateObj) -AND ($null -NE $CurrentStateObj.OnExit)) {
            If($null -NE $Context) {
                $Context.References[[SMState]::ContextSelfState] = $CurrentStateObj
            }

            Try {
                $CurrentStateObj.OnExit.Invoke($Context)
            } Catch {
                $this.LastError                   = $_.Exception.Message
                [SMStateMachine]::LastGlobalError = $this.LastError
            }
        }

        # STEP 2: EXECUTE TRANSITION SPECIFIC ACTION (IF ANY)
        If($null -NE $ValidTransition.Action) {
            Try {
                $ValidTransition.Action.Invoke($Context)
            } Catch {
                $this.LastError                   = $_.Exception.Message
                [SMStateMachine]::LastGlobalError = $this.LastError
            }
        }

        # STEP 3: CHANGE THE CURRENT STATE
        $this.CurrentState = $NextStateName

        # STEP 4: EXECUTE ONENTER FOR THE NEW STATE
        If(($null -NE $NextStateObj) -AND ($null -NE $NextStateObj.OnEnter)) {
            If($null -NE $Context) {
                $Context.References[[SMState]::ContextSelfState] = $NextStateObj
            }

            Try {
                $NextStateObj.OnEnter.Invoke($Context)
            } Catch {
                $this.LastError                   = $_.Exception.Message
                [SMStateMachine]::LastGlobalError = $this.LastError
            }
        }
    }
}
