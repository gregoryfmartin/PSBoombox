using namespace System
using namespace System.Collections.Generic
using namespace System.Text

Set-StrictMode -Version Latest





###############################################################################
#
# UI LIST
#
# A SCROLLABLE VERTICAL LIST OF SELECTABLE UILISTITEM ELEMENTS WITH
# VIEWPORT BLANK-ROW CLEARING, PAGING KEYS, AND ITEM ACTIVATION SUPPORT.
#
###############################################################################

Class UIList : UIBase {
    Static [Int]$DefaultVisibleItemCount = 10
    Static [String]$ScrollUpGlyph        = "`u{25B2}"
    Static [String]$ScrollDownGlyph      = "`u{25BC}"
    Static [String]$AsciiScrollUpGlyph   = '^'
    Static [String]$AsciiScrollDownGlyph = 'v'

    [Int]$SelectedIndex
    [Int]$ViewportOffset
    [Int]$VisibleItemCount
    [Int]$MaxItemWidth
    [Int]$MaxDisplayWidth
    [Boolean]$ViewportBlankDirty
    [Boolean]$UseVirtualData
    [Int]$VirtualItemCount
    [List[UIListItem]]$Items
    [List[UIListItem]]$RowPool
    [ATCoordinates]$DrawCoordinates
    [ScriptBlock]$OnSelectionChanged
    [ScriptBlock]$OnActivate
    [ScriptBlock]$OnBindRow

    UIList() : base() {
        $this.Initialize(
            [ATCoordinates]::new(1, 1),
            $null,
            [UIList]::DefaultVisibleItemCount
        )
    }

    UIList(
        [ATCoordinates]$DrawCoordinates
    ) : base() {
        $this.Initialize(
            $DrawCoordinates,
            $null,
            [UIList]::DefaultVisibleItemCount
        )
    }

    UIList(
        [ATCoordinates]$DrawCoordinates,
        [String[]]$Labels
    ) : base() {
        $this.Initialize(
            $DrawCoordinates,
            $Labels,
            [UIList]::DefaultVisibleItemCount
        )
    }

    UIList(
        [ATCoordinates]$DrawCoordinates,
        [String[]]$Labels,
        [Int]$VisibleItemCount
    ) : base() {
        $this.Initialize(
            $DrawCoordinates,
            $Labels,
            $VisibleItemCount
        )
    }

    [Void]Initialize(
        [ATCoordinates]$DrawCoordinates,
        [String[]]$Labels,
        [Int]$VisibleItemCount
    ) {
        $this.SelectedIndex         = -1
        $this.ViewportOffset        = 0
        $this.VisibleItemCount      = ($VisibleItemCount -GT 0) ? $VisibleItemCount : [UIList]::DefaultVisibleItemCount
        $this.MaxItemWidth          = 0
        $this.MaxDisplayWidth       = 0
        $this.ViewportBlankDirty    = $true
        $this.UseVirtualData        = $false
        $this.VirtualItemCount      = 0
        $this.Items                 = [List[UIListItem]]::new()
        $this.RowPool               = [List[UIListItem]]::new()
        $this.DrawCoordinates       = ($null -EQ $DrawCoordinates) ? [ATCoordinates]::new(1, 1) : $DrawCoordinates
        $this.OnSelectionChanged    = $null
        $this.OnActivate            = $null
        $this.OnBindRow             = $null
        $this.Dirty                 = $true
        $this.Behavior.CanHaveFocus = $true

        $this.SetupStates()

        If($null -NE $Labels) {
            $this.SetItems($Labels)
        }
    }

    [Void]SetupStates() {
        $this.Subscribe(@{
            'SMUiElementInactive_OnEnter' = {
                Param(
                    [Context]$Context
                )

                [UIList]$SelfElement            = $Context.References[[SMUiElementStateMachine]::ContextSelfElement]
                $SelfElement.ViewportBlankDirty = $true
                $SelfElement.Dirty              = $true
            }
            'SMUiElementActive_OnEnter' = {
                Param(
                    [Context]$Context
                )

                [UIList]$SelfElement            = $Context.References[[SMUiElementStateMachine]::ContextSelfElement]
                $SelfElement.ViewportBlankDirty = $true
                $SelfElement.Dirty              = $true
            }
            'SMUiElementFocused_OnEnter' = {
                Param(
                    [Context]$Context
                )

                [UIList]$SelfElement            = $Context.References[[SMUiElementStateMachine]::ContextSelfElement]
                $SelfElement.ViewportBlankDirty = $true
                $SelfElement.Dirty              = $true
            }
            'SMUiElementFocused_OnUpdate' = {
                Param(
                    [Context]$Context
                )

                [UIList]$SelfElement = $Context.References[[SMUiElementStateMachine]::ContextSelfElement]

                If(($null -NE $Context) -AND ($Context.References.ContainsKey([SMState]::ContextKeysPressed) -EQ $true)) {
                    [List[ConsoleKeyInfo]]$KeysPressed = $Context.References[[SMState]::ContextKeysPressed]

                    If($null -NE $KeysPressed) {
                        Foreach($KeyInfo in $KeysPressed) {
                            $SelfElement.HandleKey($KeyInfo, $Context)
                        }
                    }
                }
            }
        })
    }

    [Int]GetItemCount() {
        If($this.UseVirtualData -EQ $true) {
            Return $this.VirtualItemCount
        }

        Return $this.Items.Count
    }

    [Boolean]HasOverflow() {
        Return ($this.GetItemCount() -GT [Math]::Max(1, $this.VisibleItemCount))
    }

    [Boolean]CanScrollUp() {
        Return ($this.ViewportOffset -GT 0)
    }

    [Boolean]CanScrollDown() {
        Return (($this.ViewportOffset + [Math]::Max(1, $this.VisibleItemCount)) -LT $this.GetItemCount())
    }

    [Int]GetEffectiveItemWidth() {
        If($this.MaxDisplayWidth -LE 0) {
            Return 0
        }

        If(($this.HasOverflow() -EQ $true) -AND ($this.MaxDisplayWidth -GT 4)) {
            Return ($this.MaxDisplayWidth - 2)
        }

        Return $this.MaxDisplayWidth
    }

    [Void]SetMaxDisplayWidth(
        [Int]$Width
    ) {
        $this.MaxDisplayWidth = [Math]::Max(0, $Width)

        [Int]$EffectiveWidth = $this.GetEffectiveItemWidth()

        If($this.UseVirtualData -EQ $true) {
            Foreach($Holder in $this.RowPool) {
                $Holder.MaxDisplayWidth = $EffectiveWidth
            }
        } Else {
            Foreach($Item in $this.Items) {
                $Item.MaxDisplayWidth = $EffectiveWidth
            }
        }

        $this.LayoutItems()

        $this.ViewportBlankDirty = $true
        $this.Dirty              = $true
    }

    [Void]SetLayout(
        [ATCoordinates]$DrawCoordinates,
        [Int]$VisibleItemCount,
        [Int]$MaxDisplayWidth
    ) {
        $this.DrawCoordinates  = ($null -EQ $DrawCoordinates) ? [ATCoordinates]::new(1, 1) : $DrawCoordinates
        $this.VisibleItemCount = ($VisibleItemCount -GT 0) ? $VisibleItemCount : [UIList]::DefaultVisibleItemCount
        $this.MaxDisplayWidth  = [Math]::Max(0, $MaxDisplayWidth)

        [Int]$EffectiveWidth = $this.GetEffectiveItemWidth()

        If($this.UseVirtualData -EQ $true) {
            Foreach($Holder in $this.RowPool) {
                $Holder.MaxDisplayWidth = $EffectiveWidth
            }
        } Else {
            Foreach($Item in $this.Items) {
                $Item.MaxDisplayWidth = $EffectiveWidth
            }
        }

        $this.LayoutItems()

        $this.ViewportBlankDirty = $true
        $this.Dirty              = $true
    }

    [Void]AddItem(
        [UIListItem]$Item
    ) {
        If($null -EQ $Item) {
            Return
        }

        $this.UseVirtualData   = $false
        $this.VirtualItemCount = 0
        $this.OnBindRow        = $null

        $this.Items.Add($Item)

        $Item.MaxDisplayWidth = $this.GetEffectiveItemWidth()

        [Int]$LabelCells = Get-TerminalDisplayWidth $Item.LabelText

        If($LabelCells -GT $this.MaxItemWidth) {
            $this.MaxItemWidth = $LabelCells
        }

        If($this.IsActive() -EQ $true) {
            If($Item.IsActive() -EQ $false) {
                $Item.Activate($null)
            }

            If(($this.IsFocused() -EQ $true) -AND ($Item.IsFocused() -EQ $false)) {
                $Item.Focus($null)
            }
        }

        If($this.SelectedIndex -LT 0) {
            $this.SelectedIndex = 0

            $Item.SetSelected($true)
        }

        $this.LayoutItems()

        $this.ViewportBlankDirty = $true
        $this.Dirty              = $true
    }

    [Void]AddItem(
        [String]$LabelText
    ) {
        [UIListItem]$Item = [UIListItem]::new($LabelText)

        $this.AddItem($Item)
    }

    [Void]AddItems(
        [List[UIListItem]]$NewItems
    ) {
        If(($null -EQ $NewItems) -OR ($NewItems.Count -EQ 0)) {
            Return
        }

        $this.UseVirtualData   = $false
        $this.VirtualItemCount = 0
        $this.OnBindRow        = $null

        [Int]$EffectiveWidth = $this.GetEffectiveItemWidth()

        Foreach($Item in $NewItems) {
            If($null -EQ $Item) {
                Continue
            }

            $this.Items.Add($Item)

            $Item.MaxDisplayWidth = $EffectiveWidth

            [Int]$LabelCells = Get-TerminalDisplayWidth $Item.LabelText

            If($LabelCells -GT $this.MaxItemWidth) {
                $this.MaxItemWidth = $LabelCells
            }

            If($this.SelectedIndex -LT 0) {
                $this.SelectedIndex = $this.Items.Count - 1

                $Item.SetSelected($true)
            }
        }

        $this.LayoutItems()

        $this.ViewportBlankDirty = $true
        $this.Dirty              = $true
    }

    [Void]ClearItems() {
        $this.Items.Clear()

        $this.VirtualItemCount   = 0
        $this.SelectedIndex      = -1
        $this.ViewportOffset     = 0
        $this.MaxItemWidth       = 0
        $this.ViewportBlankDirty = $true
        $this.Dirty              = $true
    }

    [Void]EnsureRowPool(
        [Int]$RequiredSlots
    ) {
        While($this.RowPool.Count -LT $RequiredSlots) {
            [UIListItem]$Holder = [UIListItem]::new('', [ATCoordinates]::new(1, 1), $null)
            $this.RowPool.Add($Holder)
        }
    }

    [Void]BindVirtualSlot(
        [Int]$SlotIdx,
        [Int]$DataIdx,
        [Int]$EffectiveItemWidth
    ) {
        If(($SlotIdx -LT 0) -OR ($SlotIdx -GE $this.RowPool.Count)) {
            Return
        }

        [UIListItem]$Holder     = $this.RowPool[$SlotIdx]
        [Int]$VisualRow         = $this.DrawCoordinates.Row.Value + $SlotIdx
        $Holder.DrawCoordinates = [ATCoordinates]::new($VisualRow, $this.DrawCoordinates.Column.Value)
        $Holder.MaxDisplayWidth = $EffectiveItemWidth

        If($null -NE $this.OnBindRow) {
            $this.OnBindRow.Invoke($Holder, $DataIdx, ($DataIdx -EQ $this.SelectedIndex))
        } Else {
            $Holder.BindData('', $null, $false, $false, $null)
        }
    }

    [Void]SetVirtualDataSource(
        [Int]$ItemCount,
        [ScriptBlock]$OnBindRow,
        [Int]$DesiredIndex
    ) {
        $this.Items.Clear()

        $this.UseVirtualData     = $true
        $this.VirtualItemCount   = [Math]::Max(0, $ItemCount)
        $this.OnBindRow          = $OnBindRow
        $this.ViewportOffset     = 0
        $this.SelectedIndex      = ($this.VirtualItemCount -GT 0) ? [Math]::Clamp([Math]::Max(0, $DesiredIndex), 0, ($this.VirtualItemCount - 1)) : -1
        $this.ViewportBlankDirty = $true
        $this.Dirty              = $true

        $this.LayoutItems()
    }

    [Void]RefreshVisibleRows() {
        If(($this.UseVirtualData -EQ $false) -OR ($this.VirtualItemCount -LE 0)) {
            Return
        }

        [Int]$EndIdx       = $this.GetVisibleEndIndex()
        [Int]$VisibleCount = ($EndIdx -GE $this.ViewportOffset) ? (($EndIdx - $this.ViewportOffset) + 1) : 0

        If($VisibleCount -LE 0) {
            Return
        }

        $this.EnsureRowPool($VisibleCount)
        $this.SyncVisibleItemsState($null)

        [Int]$EffectiveItemWidth = $this.GetEffectiveItemWidth()

        For([Int]$SlotIdx = 0; $SlotIdx -LT $VisibleCount; $SlotIdx++) {
            $this.BindVirtualSlot($SlotIdx, ($this.ViewportOffset + $SlotIdx), $EffectiveItemWidth)
        }

        $this.Dirty = $true
    }

    [Void]SetItems(
        [String[]]$Labels
    ) {
        $this.ClearItems()

        If($null -NE $Labels) {
            Foreach($Label in $Labels) {
                $this.AddItem($Label)
            }
        }
    }

    [Int]GetVisibleEndIndex() {
        [Int]$Count = $this.GetItemCount()

        If($Count -EQ 0) {
            Return -1
        }

        [Int]$EffectiveVisibleCount = [Math]::Max(1, $this.VisibleItemCount)

        Return [Math]::Min(($Count - 1), ($this.ViewportOffset + $EffectiveVisibleCount - 1))
    }

    [Void]SyncVisibleItemsState(
        [Context]$Context
    ) {
        [Int]$Count = $this.GetItemCount()

        If($Count -EQ 0) {
            Return
        }

        [Int]$EndIdx = $this.GetVisibleEndIndex()

        If($EndIdx -LT $this.ViewportOffset) {
            Return
        }

        [Boolean]$WantActive  = $this.IsActive()
        [Boolean]$WantFocused = ($WantActive -EQ $true) -AND ($this.IsFocused() -EQ $true)

        If($this.UseVirtualData -EQ $true) {
            [Int]$VisibleCount = ($EndIdx - $this.ViewportOffset) + 1
            $this.EnsureRowPool($VisibleCount)

            For([Int]$SlotIdx = 0; $SlotIdx -LT $VisibleCount; $SlotIdx++) {
                [UIListItem]$Holder = $this.RowPool[$SlotIdx]

                If($WantActive -EQ $true) {
                    If($Holder.IsActive() -EQ $false) {
                        $Holder.Activate($Context)
                    }

                    If($WantFocused -EQ $true) {
                        If($Holder.IsFocused() -EQ $false) {
                            $Holder.Focus($Context)
                        }
                    } Elseif($Holder.IsFocused() -EQ $true) {
                        $Holder.Unfocus($Context)
                    }
                } Else {
                    If($Holder.IsFocused() -EQ $true) {
                        $Holder.Unfocus($Context)
                    }

                    If($Holder.IsActive() -EQ $true) {
                        $Holder.Deactivate($Context)
                    }
                }
            }

            Return
        }

        For([Int]$Idx = $this.ViewportOffset; $Idx -LE $EndIdx; $Idx++) {
            [UIListItem]$Item = $this.Items[$Idx]

            If($WantActive -EQ $true) {
                If($Item.IsActive() -EQ $false) {
                    $Item.Activate($Context)
                }

                If($WantFocused -EQ $true) {
                    If($Item.IsFocused() -EQ $false) {
                        $Item.Focus($Context)
                    }
                } Elseif($Item.IsFocused() -EQ $true) {
                    $Item.Unfocus($Context)
                }
            } Else {
                If($Item.IsFocused() -EQ $true) {
                    $Item.Unfocus($Context)
                }

                If($Item.IsActive() -EQ $true) {
                    $Item.Deactivate($Context)
                }
            }
        }
    }

    [Void]LayoutItems() {
        [Int]$Count = $this.GetItemCount()

        If($Count -EQ 0) {
            $this.ViewportOffset     = 0
            $this.ViewportBlankDirty = $true

            Return
        }

        [Int]$EffectiveVisibleCount = [Math]::Max(1, $this.VisibleItemCount)

        If($this.SelectedIndex -GE 0) {
            If($this.SelectedIndex -LT $this.ViewportOffset) {
                $this.ViewportOffset = $this.SelectedIndex
            } Elseif($this.SelectedIndex -GE ($this.ViewportOffset + $EffectiveVisibleCount)) {
                $this.ViewportOffset = $this.SelectedIndex - $EffectiveVisibleCount + 1
            }
        }

        [Int]$MaxOffset          = [Math]::Max(0, ($Count - $EffectiveVisibleCount))
        $this.ViewportOffset     = [Math]::Clamp($this.ViewportOffset, 0, $MaxOffset)
        [Int]$EndIdx             = $this.GetVisibleEndIndex()
        [Int]$EffectiveItemWidth = $this.GetEffectiveItemWidth()

        If($this.UseVirtualData -EQ $true) {
            [Int]$VisibleCount = ($EndIdx -GE $this.ViewportOffset) ? (($EndIdx - $this.ViewportOffset) + 1) : 0

            If($VisibleCount -GT 0) {
                $this.EnsureRowPool($VisibleCount)
                $this.SyncVisibleItemsState($null)

                For([Int]$SlotIdx = 0; $SlotIdx -LT $VisibleCount; $SlotIdx++) {
                    $this.BindVirtualSlot($SlotIdx, ($this.ViewportOffset + $SlotIdx), $EffectiveItemWidth)
                }
            }

            $this.ViewportBlankDirty = $true

            Return
        }

        If($this.MaxDisplayWidth -LE 0) {
            [Int]$ComputedMaxWidth = 0

            Foreach($Item in $this.Items) {
                [Int]$LabelCells = Get-TerminalDisplayWidth $Item.LabelText

                If($LabelCells -GT $ComputedMaxWidth) {
                    $ComputedMaxWidth = $LabelCells
                }
            }

            $this.MaxItemWidth = $ComputedMaxWidth
        }

        $this.SyncVisibleItemsState($null)

        For([Int]$Idx = $this.ViewportOffset; $Idx -LE $EndIdx; $Idx++) {
            [UIListItem]$VisibleItem     = $this.Items[$Idx]
            [Int]$VisualRow              = $this.DrawCoordinates.Row.Value + ($Idx - $this.ViewportOffset)
            $VisibleItem.DrawCoordinates = [ATCoordinates]::new($VisualRow, $this.DrawCoordinates.Column.Value)
            $VisibleItem.MaxDisplayWidth = $EffectiveItemWidth

            If($EffectiveItemWidth -GT 0) {
                $VisibleItem.ApplyVisuals()
            } Else {
                $VisibleItem.SetBlankSize($this.MaxItemWidth + 2)
                $VisibleItem.Dirty = $true
            }
        }

        $this.ViewportBlankDirty = $true
    }

    [Void]SelectIndex(
        [Int]$Index
    ) {
        [Int]$Count = $this.GetItemCount()

        If($Count -EQ 0) {
            $this.SelectedIndex = -1

            Return
        }

        [Int]$PreviousIndex = $this.SelectedIndex
        [Int]$TargetIndex   = [Math]::Clamp($Index, 0, ($Count - 1))

        If($this.UseVirtualData -EQ $true) {
            [Int]$EffectiveVisibleCount = [Math]::Max(1, $this.VisibleItemCount)
            [Int]$OldOffset             = $this.ViewportOffset
            [Int]$NewOffset             = $OldOffset

            If($TargetIndex -LT $OldOffset) {
                $NewOffset = $TargetIndex
            } Elseif($TargetIndex -GE ($OldOffset + $EffectiveVisibleCount)) {
                $NewOffset = $TargetIndex - $EffectiveVisibleCount + 1
            }

            [Int]$MaxOffset = [Math]::Max(0, ($Count - $EffectiveVisibleCount))
            $NewOffset      = [Math]::Clamp($NewOffset, 0, $MaxOffset)
            [Int]$EndIdx    = [Math]::Min(($Count - 1), ($NewOffset + $EffectiveVisibleCount - 1))
            [Int]$VisCount  = ($EndIdx -GE $NewOffset) ? (($EndIdx - $NewOffset) + 1) : 0

            $this.SelectedIndex = $TargetIndex

            If(($NewOffset -EQ $OldOffset) -AND ($this.RowPool.Count -GE $VisCount)) {
                [Int]$EffectiveItemWidth = $this.GetEffectiveItemWidth()

                If(($PreviousIndex -GE $OldOffset) -AND ($PreviousIndex -LE $EndIdx) -AND ($PreviousIndex -NE $TargetIndex)) {
                    $this.BindVirtualSlot(($PreviousIndex - $OldOffset), $PreviousIndex, $EffectiveItemWidth)
                }

                If(($TargetIndex -GE $OldOffset) -AND ($TargetIndex -LE $EndIdx)) {
                    $this.BindVirtualSlot(($TargetIndex - $OldOffset), $TargetIndex, $EffectiveItemWidth)
                }
            } Else {
                $this.LayoutItems()
            }

            $this.Dirty = $true

            If(($TargetIndex -NE $PreviousIndex) -AND ($null -NE $this.OnSelectionChanged)) {
                $this.OnSelectionChanged.Invoke($this)
            }

            Return
        }

        If(($PreviousIndex -GE 0) -AND ($PreviousIndex -LT $Count) -AND ($PreviousIndex -NE $TargetIndex)) {
            $this.Items[$PreviousIndex].SetSelected($false)
        }

        $this.SelectedIndex = $TargetIndex

        $this.Items[$TargetIndex].SetSelected($true)
        $this.LayoutItems()

        $this.Dirty = $true

        If(($TargetIndex -NE $PreviousIndex) -AND ($null -NE $this.OnSelectionChanged)) {
            $this.OnSelectionChanged.Invoke($this)
        }
    }

    [Void]MoveUp() {
        [Int]$Count = $this.GetItemCount()

        If($Count -EQ 0) {
            Return
        }

        [Int]$NextIndex = ($this.SelectedIndex -LE 0) ? ($Count - 1) : ($this.SelectedIndex - 1)

        $this.SelectIndex($NextIndex)
    }

    [Void]MoveDown() {
        [Int]$Count = $this.GetItemCount()

        If($Count -EQ 0) {
            Return
        }

        [Int]$NextIndex = (($this.SelectedIndex -LT 0) -OR ($this.SelectedIndex -GE ($Count - 1))) ? 0 : ($this.SelectedIndex + 1)

        $this.SelectIndex($NextIndex)
    }

    [Void]MovePageUp() {
        [Int]$Count = $this.GetItemCount()

        If($Count -EQ 0) {
            Return
        }

        [Int]$Step      = [Math]::Max(1, $this.VisibleItemCount)
        [Int]$NextIndex = [Math]::Max(0, ($this.SelectedIndex - $Step))

        $this.SelectIndex($NextIndex)
    }

    [Void]MovePageDown() {
        [Int]$Count = $this.GetItemCount()

        If($Count -EQ 0) {
            Return
        }

        [Int]$Step      = [Math]::Max(1, $this.VisibleItemCount)
        [Int]$NextIndex = [Math]::Min(($Count - 1), ([Math]::Max(0, $this.SelectedIndex) + $Step))

        $this.SelectIndex($NextIndex)
    }

    [Void]MoveHome() {
        If($this.GetItemCount() -GT 0) {
            $this.SelectIndex(0)
        }
    }

    [Void]MoveEnd() {
        [Int]$Count = $this.GetItemCount()

        If($Count -GT 0) {
            $this.SelectIndex($Count - 1)
        }
    }

    [UIListItem]GetSelectedItem() {
        [Int]$Count = $this.GetItemCount()

        If(($this.SelectedIndex -LT 0) -OR ($this.SelectedIndex -GE $Count)) {
            Return $null
        }

        If($this.UseVirtualData -EQ $true) {
            [Int]$SlotIdx = $this.SelectedIndex - $this.ViewportOffset

            If(($SlotIdx -GE 0) -AND ($SlotIdx -LT $this.RowPool.Count)) {
                Return $this.RowPool[$SlotIdx]
            }

            Return $null
        }

        Return $this.Items[$this.SelectedIndex]
    }

    [String]GetSelectedLabel() {
        [UIListItem]$Selected = $this.GetSelectedItem()

        If($null -NE $Selected) {
            Return $Selected.LabelText
        }

        Return ''
    }

    [Void]HandleKey(
        [ConsoleKeyInfo]$KeyInfo
    ) {
        $this.HandleKey($KeyInfo, $null)
    }

    [Void]HandleKey(
        [ConsoleKeyInfo]$KeyInfo,
        [Context]$Context
    ) {
        Switch($KeyInfo.Key) {
            ([ConsoleKey]::UpArrow) {
                If(($KeyInfo.Modifiers -BAND [ConsoleModifiers]::Shift) -NE [ConsoleModifiers]::Shift) {
                    $this.MoveUp()
                }

                Break
            }

            ([ConsoleKey]::DownArrow) {
                If(($KeyInfo.Modifiers -BAND [ConsoleModifiers]::Shift) -NE [ConsoleModifiers]::Shift) {
                    $this.MoveDown()
                }

                Break
            }

            ([ConsoleKey]::PageUp) {
                $this.MovePageUp()

                Break
            }

            ([ConsoleKey]::PageDown) {
                $this.MovePageDown()

                Break
            }

            ([ConsoleKey]::Home) {
                $this.MoveHome()

                Break
            }

            ([ConsoleKey]::End) {
                $this.MoveEnd()

                Break
            }

            ([ConsoleKey]::Enter) {
                If($null -NE $this.OnActivate) {
                    $this.OnActivate.Invoke($this, $Context)
                }

                Break
            }

            Default {
                # IGNORE UNHANDLED KEYS
            }
        }
    }

    [Void]Activate(
        [Context]$Context
    ) {
        If($this.IsActive() -EQ $false) {
            ([UIBase]$this).Activate($Context)
        }

        $this.SyncVisibleItemsState($Context)
        $this.LayoutItems()

        $this.ViewportBlankDirty = $true
        $this.Dirty              = $true
    }

    [Void]Deactivate(
        [Context]$Context
    ) {
        If($this.IsActive() -EQ $true) {
            ([UIBase]$this).Deactivate($Context)
        }

        $this.SyncVisibleItemsState($Context)

        $this.ViewportBlankDirty = $true
        $this.Dirty              = $true
    }

    [Void]Focus(
        [Context]$Context
    ) {
        If(($this.IsActive() -EQ $true) -AND ($this.Behavior.CanHaveFocus -EQ $true) -AND ($this.IsFocused() -EQ $false)) {
            ([UIBase]$this).Focus($Context)
        }

        $this.SyncVisibleItemsState($Context)

        $this.Dirty = $true
    }

    [Void]Unfocus(
        [Context]$Context
    ) {
        If($this.IsFocused() -EQ $true) {
            ([UIBase]$this).Unfocus($Context)
        }

        $this.SyncVisibleItemsState($Context)

        $this.Dirty = $true
    }

    [Void]Update(
        [Context]$Context
    ) {
        ([UIBase]$this).Update($Context)

        [Int]$Count = $this.GetItemCount()

        If(($this.IsActive() -EQ $true) -AND ($Count -GT 0)) {
            [Int]$EndIdx = $this.GetVisibleEndIndex()

            If($this.UseVirtualData -EQ $true) {
                For([Int]$Idx = $this.ViewportOffset; $Idx -LE $EndIdx; $Idx++) {
                    [Int]$SlotIdx = $Idx - $this.ViewportOffset

                    If($SlotIdx -LT $this.RowPool.Count) {
                        $this.RowPool[$SlotIdx].Update($Context)
                    }
                }
            } Else {
                For([Int]$Idx = $this.ViewportOffset; $Idx -LE $EndIdx; $Idx++) {
                    $this.Items[$Idx].Update($Context)
                }
            }
        }
    }

    [String]BuildUnusedRowsBlankString(
        [Int]$DrawnCount
    ) {
        [Int]$EffectiveVisibleCount = [Math]::Max(1, $this.VisibleItemCount)

        If($DrawnCount -GE $EffectiveVisibleCount) {
            Return ''
        }

        [Int]$ClearWidth             = ($this.MaxDisplayWidth -GT 0) ? $this.MaxDisplayWidth : [Math]::Max(4, ($this.MaxItemWidth + 2))
        [String]$BlankRow            = ' ' * $ClearWidth
        [ATStringComposite]$Blanks   = [ATStringComposite]::new()

        For([Int]$SlotIdx = $DrawnCount; $SlotIdx -LT $EffectiveVisibleCount; $SlotIdx++) {
            $Blanks.CompositeActual.Add(
                [ATString]@{
                    Prefix = [ATStringPrefix]@{
                        Coordinates = [ATCoordinates]::new(($this.DrawCoordinates.Row.Value + $SlotIdx), $this.DrawCoordinates.Column.Value)
                    }
                    UserData   = "$($BlankRow)"
                    UseATReset = $true
                }
            )
        }

        Return "$($Blanks.ToAnsiControlSequenceString())"
    }

    [String]BuildScrollIndicatorString() {
        If(($this.HasOverflow() -EQ $false) -OR ($this.MaxDisplayWidth -LE 4)) {
            Return ''
        }

        [Int]$EffectiveVisibleCount   = [Math]::Max(1, $this.VisibleItemCount)
        [Int]$GutterCol               = $this.DrawCoordinates.Column.Value + $this.MaxDisplayWidth - 2
        [Boolean]$ShowUp              = $this.CanScrollUp()
        [Boolean]$ShowDown            = $this.CanScrollDown()
        [TrueColor]$GlyphColor        = ($this.IsActive() -EQ $true) ? [ColorLibrary]::UIListScrollIndicator : [ColorLibrary]::UIListItemInactive
        [String]$UpGlyph               = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? [UIList]::AsciiScrollUpGlyph : [UIList]::ScrollUpGlyph
        [String]$DownGlyph             = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? [UIList]::AsciiScrollDownGlyph : [UIList]::ScrollDownGlyph
        [ATStringComposite]$Indicators = [ATStringComposite]::new()

        For([Int]$RowIdx = 0; $RowIdx -LT $EffectiveVisibleCount; $RowIdx++) {
            [String]$CellText = '  '

            If($EffectiveVisibleCount -EQ 1) {
                If($ShowDown -EQ $true) {
                    $CellText = " $($DownGlyph)"
                } Elseif($ShowUp -EQ $true) {
                    $CellText = " $($UpGlyph)"
                }
            } Elseif(($RowIdx -EQ 0) -AND ($ShowUp -EQ $true)) {
                $CellText = " $($UpGlyph)"
            } Elseif(($RowIdx -EQ ($EffectiveVisibleCount - 1)) -AND ($ShowDown -EQ $true)) {
                $CellText = " $($DownGlyph)"
            }

            $Indicators.CompositeActual.Add(
                [ATString]@{
                    Prefix = [ATStringPrefix]@{
                        ForegroundColor = [ATForegroundColor24]::new($GlyphColor)
                        Coordinates     = [ATCoordinates]::new(($this.DrawCoordinates.Row.Value + $RowIdx), $GutterCol)
                    }
                    UserData   = "$($CellText)"
                    UseATReset = $true
                }
            )
        }

        Return "$($Indicators.ToAnsiControlSequenceString())"
    }

    [String]ToAnsiControlSequenceString() {
        [String]$Composite = ''
        [Int]$Count        = $this.GetItemCount()
        [Int]$EndIdx       = $this.GetVisibleEndIndex()
        [Int]$DrawnCount   = 0

        If(($Count -GT 0) -AND ($EndIdx -GE $this.ViewportOffset)) {
            If($this.UseVirtualData -EQ $true) {
                For([Int]$Idx = $this.ViewportOffset; $Idx -LE $EndIdx; $Idx++) {
                    [Int]$SlotIdx = $Idx - $this.ViewportOffset

                    If($SlotIdx -LT $this.RowPool.Count) {
                        $Composite += $this.RowPool[$SlotIdx].ToAnsiControlSequenceString()
                        $DrawnCount++
                    }
                }
            } Else {
                For([Int]$Idx = $this.ViewportOffset; $Idx -LE $EndIdx; $Idx++) {
                    $Composite += $this.Items[$Idx].ToAnsiControlSequenceString()
                    $DrawnCount++
                }
            }
        }

        $Composite += $this.BuildUnusedRowsBlankString($DrawnCount)
        $Composite += $this.BuildScrollIndicatorString()

        Return "$($Composite)"
    }

    [Void]Draw() {
        [Int]$Count             = $this.GetItemCount()
        [Int]$EndIdx            = $this.GetVisibleEndIndex()
        [Int]$DrawnCount        = 0
        [Boolean]$ForceItemDraw = ($this.Dirty -EQ $true) -OR ($this.ViewportBlankDirty -EQ $true)
        [StringBuilder]$FrameSb = [StringBuilder]::new(2048)

        If(($Count -GT 0) -AND ($EndIdx -GE $this.ViewportOffset)) {
            If($this.UseVirtualData -EQ $true) {
                For([Int]$Idx = $this.ViewportOffset; $Idx -LE $EndIdx; $Idx++) {
                    [Int]$SlotIdx = $Idx - $this.ViewportOffset

                    If($SlotIdx -LT $this.RowPool.Count) {
                        [UIListItem]$Row = $this.RowPool[$SlotIdx]

                        If(($ForceItemDraw -EQ $true) -OR ($Row.Dirty -EQ $true)) {
                            [Void]$FrameSb.Append($Row.ToAnsiControlSequenceString())
                            $Row.Dirty = $false
                        }

                        $DrawnCount++
                    }
                }
            } Else {
                For([Int]$Idx = $this.ViewportOffset; $Idx -LE $EndIdx; $Idx++) {
                    [UIListItem]$Row = $this.Items[$Idx]

                    If(($ForceItemDraw -EQ $true) -OR ($Row.Dirty -EQ $true)) {
                        [Void]$FrameSb.Append($Row.ToAnsiControlSequenceString())
                        $Row.Dirty = $false
                    }

                    $DrawnCount++
                }
            }
        }

        If($this.ViewportBlankDirty -EQ $true) {
            [String]$ClearOutput = $this.BuildUnusedRowsBlankString($DrawnCount)

            If($ClearOutput.Length -GT 0) {
                [Void]$FrameSb.Append($ClearOutput)
            }

            $this.ViewportBlankDirty = $false
        }

        If($ForceItemDraw -EQ $true) {
            [String]$ScrollAnsi = $this.BuildScrollIndicatorString()

            If($ScrollAnsi.Length -GT 0) {
                [Void]$FrameSb.Append($ScrollAnsi)
            }
        }

        If($FrameSb.Length -GT 0) {
            Write-Host "$($FrameSb.ToString())" -NoNewline
        }

        $this.Dirty = $false
    }
}
