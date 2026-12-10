using namespace System
using namespace System.Collections.Generic

Set-StrictMode -Version Latest





###############################################################################
#
# UI RADIO BROADCAST PANEL
#
# UPPER-LEFT RADIO MODE PANEL DISPLAYING LIVE BROADCAST STATUS, IDENTITY,
# URLS, TELEMETRY, OUTPUT METER, ICY STATE, BUFFER PRESSURE, AND CONNECTED
# LISTENERS IN A SCROLLABLE LIST ABOVE THE ACTION BUTTONS.
#
###############################################################################

Class UIRadioBroadcastPanel : UIPanel {
    [UIList]$StatsList
    [UIButton]$ToggleBroadcastButton
    [UIButton]$LoadPlaylistButton
    [Int]$VisibleInfoRows
    [ScriptBlock]$OnToggleBroadcast
    [ScriptBlock]$OnLoadPlaylist

    UIRadioBroadcastPanel(
        [Int]$TopRow,
        [Int]$BottomRow,
        [Int]$LeftCol,
        [Int]$RightCol
    ) : base() {
        $this.LeftTop           = [ATCoordinates]::new($TopRow, $LeftCol)
        $this.RightBottom       = [ATCoordinates]::new($BottomRow, $RightCol)
        $this.VisibleInfoRows   = 5
        $this.OnToggleBroadcast = $null
        $this.OnLoadPlaylist    = $null

        $this.UpdateDimensions()
        $this.SetupTitle('Broadcast Info', [ColorLibrary]::TextActiveColor)

        [UIRadioBroadcastPanel]$SelfPanel = $this
        [Int]$InnerWidth                  = [Math]::Max(20, ($this.Width - 3))
        [Int]$ContentCol                  = $LeftCol + 2
        [Int]$ActionRow                   = [Math]::Max(($TopRow + 2), ($BottomRow - 1))
        [Int]$InfoRows                    = [Math]::Max(1, ($ActionRow - ($TopRow + 1)))

        $this.VisibleInfoRows = $InfoRows
        $this.StatsList       = [UIList]::new([ATCoordinates]::new(($TopRow + 1), $ContentCol), $null, $InfoRows)

        $this.StatsList.SetMaxDisplayWidth($InnerWidth)

        $this.ToggleBroadcastButton = [UIButton]::new('Go On-Air', [ATCoordinates]::new($ActionRow, $ContentCol), {
            Param(
                [Context]$ActionContext
            )

            If($null -NE $SelfPanel.OnToggleBroadcast) {
                $SelfPanel.OnToggleBroadcast.Invoke($ActionContext)
            }
        }.GetNewClosure())

        $this.LoadPlaylistButton = [UIButton]::new('Load Playlist', [ATCoordinates]::new($ActionRow, ($ContentCol + 16)), {
            Param(
                [Context]$ActionContext
            )

            If($null -NE $SelfPanel.OnLoadPlaylist) {
                $SelfPanel.OnLoadPlaylist.Invoke($ActionContext)
            }
        }.GetNewClosure())

        $this.UiElementListing[0]  = $this.StatsList
        $this.UiElementListing[10] = $this.ToggleBroadcastButton
        $this.UiElementListing[11] = $this.LoadPlaylistButton

        $this.ApplyRowLayout($TopRow, $BottomRow, $LeftCol, $RightCol)
    }

    [Void]ApplyRowLayout(
        [Int]$TopRow,
        [Int]$BottomRow,
        [Int]$LeftCol,
        [Int]$RightCol
    ) {
        [Int]$InnerWidth = [Math]::Max(20, ($this.Width - 3))
        [Int]$ContentCol = $LeftCol + 2
        [Int]$ActionRow  = [Math]::Max(($TopRow + 2), ($BottomRow - 1))
        [Int]$InfoRows   = [Math]::Max(1, ($ActionRow - ($TopRow + 1)))

        $this.VisibleInfoRows = $InfoRows

        $this.StatsList.SetLayout([ATCoordinates]::new(($TopRow + 1), $ContentCol), $InfoRows, $InnerWidth)
        $this.ToggleBroadcastButton.SetCoordinates([ATCoordinates]::new($ActionRow, $ContentCol))
        $this.LoadPlaylistButton.SetCoordinates([ATCoordinates]::new($ActionRow, ($ContentCol + 16)))
    }

    [Void]Resize(
        [Int]$TopRow,
        [Int]$BottomRow,
        [Int]$LeftCol,
        [Int]$RightCol
    ) {
        $this.SetBounds([ATCoordinates]::new($TopRow, $LeftCol), [ATCoordinates]::new($BottomRow, $RightCol))
        $this.ApplyRowLayout($TopRow, $BottomRow, $LeftCol, $RightCol)
        $this.InteriorClearDirty = $true
        $this.SetAllElementsDirty()
    }

    [Boolean]HandleZoneNavigationKey(
        [ConsoleKeyInfo]$KeyInfo,
        [Context]$Context
    ) {
        If($this.ActiveIndex -EQ 0) {
            If($KeyInfo.Key -EQ [ConsoleKey]::LeftArrow) {
                $this.FocusElementByKey(10, $Context)

                Return $true
            }

            If($KeyInfo.Key -EQ [ConsoleKey]::RightArrow) {
                $this.FocusElementByKey(11, $Context)

                Return $true
            }

            Return $false
        }

        If(($this.ActiveIndex -EQ 10) -OR ($this.ActiveIndex -EQ 11)) {
            If(($KeyInfo.Key -EQ [ConsoleKey]::LeftArrow) -OR ($KeyInfo.Key -EQ [ConsoleKey]::RightArrow)) {
                [Int]$NextKey = ($this.ActiveIndex -EQ 10) ? 11 : 10
                $this.FocusElementByKey($NextKey, $Context)

                Return $true
            }

            If(($KeyInfo.Key -EQ [ConsoleKey]::UpArrow) -OR ($KeyInfo.Key -EQ [ConsoleKey]::DownArrow) -OR ($KeyInfo.Key -EQ [ConsoleKey]::PageUp) -OR ($KeyInfo.Key -EQ [ConsoleKey]::PageDown)) {
                $this.FocusElementByKey(0, $Context)

                If(($KeyInfo.Key -EQ [ConsoleKey]::DownArrow) -OR ($KeyInfo.Key -EQ [ConsoleKey]::PageDown)) {
                    $this.StatsList.HandleKey($KeyInfo, $Context)
                }

                Return $true
            }
        }

        Return $false
    }

    [String]FormatByteCount(
        [Int64]$Bytes
    ) {
        [Int64]$SafeBytes = [Math]::Max([Int64]0, $Bytes)

        If($SafeBytes -LT 1024) {
            Return "$($SafeBytes) B"
        }

        If($SafeBytes -LT 1048576) {
            [Double]$Kb = [Math]::Round(($SafeBytes / 1024.0), 1)

            Return "$($Kb.ToString('0.0')) KB"
        }

        If($SafeBytes -LT 1073741824) {
            [Double]$Mb = [Math]::Round(($SafeBytes / 1048576.0), 2)

            Return "$($Mb.ToString('0.00')) MB"
        }

        [Double]$Gb = [Math]::Round(($SafeBytes / 1073741824.0), 2)

        Return "$($Gb.ToString('0.00')) GB"
    }

    [String]FormatOutputMeter(
        [Double]$Dbfs,
        [Boolean]$IsActiveFeed
    ) {
        [Int]$Segments     = 12
        [String]$EmptyChar = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? '-' : "`u{2591}"
        [String]$FillChar  = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? '#' : "`u{2588}"

        If(($IsActiveFeed -EQ $false) -OR ($Dbfs -LE -59.5)) {
            [String]$IdleBar = ($EmptyChar * $Segments)

            Return "[$($IdleBar)] -inf dB"
        }

        [Double]$Clamped  = [Math]::Clamp($Dbfs, -60.0, 0.0)
        [Int]$RoundedDb   = [Int][Math]::Round($Clamped)
        [Int]$Filled      = [Int][Math]::Clamp([Int][Math]::Round((($RoundedDb + 60.0) / 60.0) * $Segments), 0, $Segments)
        [Int]$Empty       = $Segments - $Filled
        [String]$Bar      = ($FillChar * $Filled) + ($EmptyChar * $Empty)

        Return "[$($Bar)] $($RoundedDb) dB"
    }

    [String]GetStatLineByPrefix(
        [String]$Prefix
    ) {
        If(($null -EQ $this.StatsList) -OR ($null -EQ $Prefix)) {
            Return ''
        }

        Foreach($Item in $this.StatsList.Items) {
            If(($null -NE $Item) -AND ($Item.LabelText.StartsWith($Prefix) -EQ $true)) {
                Return $Item.LabelText
            }
        }

        Return ''
    }

    [Void]SyncStatRows(
        [List[Hashtable]]$Rows
    ) {
        If(($null -EQ $Rows) -OR ($Rows.Count -EQ 0)) {
            If($this.StatsList.Items.Count -GT 0) {
                $this.StatsList.ClearItems()
            }

            Return
        }

        If($Rows.Count -EQ $this.StatsList.Items.Count) {
            [Boolean]$AnyChanged = $false

            For([Int]$Idx = 0; $Idx -LT $Rows.Count; $Idx++) {
                [UIListItem]$Item    = $this.StatsList.Items[$Idx]
                [Hashtable]$RowSpec  = $Rows[$Idx]
                [String]$RowText     = [String]$RowSpec.Text
                [TrueColor]$RowColor = $RowSpec.Color -AS [TrueColor]
                [Boolean]$TextDiff   = ($Item.LabelText -NE $RowText)
                [Boolean]$ColorDiff  = ([Object]::ReferenceEquals($Item.CustomActiveColor, $RowColor) -EQ $false)

                If(($TextDiff -EQ $true) -OR ($ColorDiff -EQ $true)) {
                    If($ColorDiff -EQ $true) {
                        $Item.CustomActiveColor = $RowColor
                    }

                    If($TextDiff -EQ $true) {
                        $Item.SetLabel($RowText)
                    } Else {
                        $Item.ApplyVisuals()
                    }

                    $AnyChanged = $true
                }
            }

            If($AnyChanged -EQ $true) {
                $this.StatsList.Dirty = $true
            }

            Return
        }

        [Int]$PrevSel                   = $this.StatsList.SelectedIndex
        [Int]$PrevOff                   = $this.StatsList.ViewportOffset
        [List[UIListItem]]$NewItems     = [List[UIListItem]]::new()

        Foreach($RowSpec in $Rows) {
            [UIListItem]$NewItem        = [UIListItem]::new([String]$RowSpec.Text, [ATCoordinates]::new(1, 1), $null)
            $NewItem.CustomActiveColor  = $RowSpec.Color -AS [TrueColor]
            $NewItems.Add($NewItem)
        }

        $this.StatsList.ClearItems()
        $this.StatsList.AddItems($NewItems)

        If($NewItems.Count -GT 0) {
            $this.StatsList.SelectedIndex = ($PrevSel -GE 0) ? [Math]::Clamp($PrevSel, 0, ($NewItems.Count - 1)) : 0
            [Int]$MaxOff                  = [Math]::Max(0, ($NewItems.Count - [Math]::Max(1, $this.StatsList.VisibleItemCount)))
            $this.StatsList.ViewportOffset = [Math]::Clamp($PrevOff, 0, $MaxOff)
        }

        $this.StatsList.LayoutItems()
        $this.StatsList.SyncVisibleItemsState($null)
    }

    [Void]SyncFromRadio(
        [MMRadioService]$RadioService
    ) {
        If($null -EQ $RadioService) {
            Return
        }

        [Hashtable]$Stats     = $RadioService.GetBroadcastStats()
        [Boolean]$OnAir       = ($Stats.IsOnAir -EQ $true)
        [String]$Health       = [String]$Stats.Health
        [String]$BindScope    = [String]$Stats.BindScope
        [String]$StationName  = [String]$Stats.StationName
        [String]$LastError    = [String]$Stats.LastError

        [TrueColor]$StateColor = [ColorLibrary]::BoomboxStatusStopped

        If($OnAir -EQ $true) {
            $StateColor = ($Health -EQ 'Degraded') ? [ColorLibrary]::BoomboxStatusPaused : [ColorLibrary]::BoomboxStatusPlaying
        } Elseif(($Health -EQ 'Error') -OR ($LastError.Length -GT 0)) {
            $StateColor = [ColorLibrary]::BoomboxStatusError
        }

        [String]$OnAirPrefix = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? '* ON-AIR' : '● ON-AIR'
        [String]$OnAirToken  = ($OnAir -EQ $true) ? $OnAirPrefix : 'OFF-AIR'
        [String]$StatusLine  = "Status : $($OnAirToken)  $($Health)  [$($BindScope)]"
        [String]$WebDisplay  = ($Stats.WebEnabled -EQ $true) ? [String]$Stats.WebUrl : 'Disabled'
        [TrueColor]$WebColor = ($Stats.WebEnabled -EQ $true) ? [ColorLibrary]::TextColor : [ColorLibrary]::BoomboxFooterHint
        [String]$WebLine     = "Web    : $($WebDisplay)"
        [String]$FormatLine  = "Format : AAC-ADTS 44.1kHz $($Stats.BitrateKbps)k  Bind: $($BindScope)"
        [String]$ListenLine  = "Listen : $($Stats.ListenerCount)/$($Stats.MaxListeners)  Peak: $($Stats.PeakListeners)  Tot: $($Stats.TotalConnections)  Drop: $($Stats.DroppedClients)"

        [TimeSpan]$UpSpan    = [TimeSpan]::FromSeconds([Math]::Max(0, [Int]$Stats.UptimeSeconds))
        [String]$UpStr       = $UpSpan.ToString('hh\:mm\:ss')
        [String]$FeedState   = [String]$Stats.AudioFeedState
        [String]$UptimeLine  = "Uptime : $($UpStr)  Feed: $($FeedState)"

        [Boolean]$HasAudio   = ($OnAir -EQ $true) -AND ($FeedState -NE 'Silence')
        [String]$MeterText   = $this.FormatOutputMeter([Double]$Stats.OutputPeakDbfs, $HasAudio)
        [String]$OutputLine  = "Output : $($MeterText)"
        [TrueColor]$OutColor = ($OnAir -EQ $true) ? [ColorLibrary]::BoomboxStatusPlaying : [ColorLibrary]::BoomboxFooterHint

        [String]$SentText    = $this.FormatByteCount([Int64]$Stats.TotalBytesSent)
        [String]$TrafficLine = "Traffic: $($Stats.OutboundKbps) kbps  Sent: $($SentText)"

        [Int]$MaxQ           = [Int]$Stats.MaxClientQueuedBytes
        [Int]$CapQ           = [Math]::Max(1, [Int]$Stats.MaxClientQueueCapacityBytes)
        [Int]$CapKb          = [Int][Math]::Round($CapQ / 1024.0)
        [String]$BufferLine  = ''
        [TrueColor]$BufColor = [ColorLibrary]::BoomboxFooterHint

        If(([Int]$Stats.ListenerCount -EQ 0) -AND ($MaxQ -EQ 0)) {
            $BufferLine = "Buffer : Idle (0 / $($CapKb) KB)"
        } Else {
            [Double]$QKb = [Math]::Round(($MaxQ / 1024.0), 1)
            [Int]$Pct    = [Int][Math]::Clamp([Int][Math]::Round(($MaxQ * 100.0) / $CapQ), 0, 100)
            $BufferLine  = "Buffer : $($QKb.ToString('0.0')) / $($CapKb) KB ($($Pct)%)"
            $BufColor    = ($Pct -GE 50) ? [ColorLibrary]::BoomboxWarningTitle : [ColorLibrary]::TextColor
        }

        [Int]$IcyCount       = [Int]$Stats.IcyListenerCount
        [String]$RawIcyTitle = [String]$Stats.LastIcyTitleSent
        [String]$IcyTitle    = ($RawIcyTitle.Length -GT 0) ? $RawIcyTitle : [String]$Stats.StreamTitle

        If($IcyTitle.Length -EQ 0) {
            $IcyTitle = '(None)'
        }

        [String]$IcyLine     = "ICY    : $($IcyCount) client(s)  $($IcyTitle)"
        [TrueColor]$IcyColor = ($IcyCount -GT 0) ? [ColorLibrary]::TextColor : [ColorLibrary]::BoomboxFooterHint

        [String]$PName        = ($Stats.PlaylistName.Length -GT 0) ? [String]$Stats.PlaylistName : '(None loaded)'
        [String]$PlaylistLine = "List   : $($PName) ($($Stats.PlaylistTrackCount))"

        [List[Hashtable]]$Rows = [List[Hashtable]]::new()
        $Rows.Add(@{ Text = $StatusLine; Color = $StateColor })

        If($LastError.Length -GT 0) {
            $Rows.Add(@{ Text = "Error  : $($LastError)"; Color = [ColorLibrary]::BoomboxStatusError })
        }

        If($Stats.HasPendingConfigRestart -EQ $true) {
            $Rows.Add(@{ Text = 'Note   : Settings changed - restart broadcast'; Color = [ColorLibrary]::BoomboxWarningTitle })
        }

        $Rows.Add(@{ Text = "Station: $($StationName)"; Color = [ColorLibrary]::TextColor })
        $Rows.Add(@{ Text = "Stream : $($Stats.StreamUrl)"; Color = [ColorLibrary]::TextColor })
        $Rows.Add(@{ Text = $WebLine; Color = $WebColor })
        $Rows.Add(@{ Text = $FormatLine; Color = [ColorLibrary]::BoomboxFooterHint })
        $Rows.Add(@{ Text = $ListenLine; Color = [ColorLibrary]::TextColor })
        $Rows.Add(@{ Text = $UptimeLine; Color = [ColorLibrary]::TextColor })
        $Rows.Add(@{ Text = $OutputLine; Color = $OutColor })
        $Rows.Add(@{ Text = $TrafficLine; Color = [ColorLibrary]::TextColor })
        $Rows.Add(@{ Text = $BufferLine; Color = $BufColor })
        $Rows.Add(@{ Text = $IcyLine; Color = $IcyColor })
        $Rows.Add(@{ Text = $PlaylistLine; Color = [ColorLibrary]::BoomboxFooterHint })

        [String[]]$ClientList = $Stats.ConnectedClients
        [Int]$ClientCount     = ($null -NE $ClientList) ? $ClientList.Length : 0

        If($ClientCount -EQ 0) {
            $Rows.Add(@{ Text = 'Clients: (None)'; Color = [ColorLibrary]::BoomboxFooterHint })
        } Else {
            $Rows.Add(@{ Text = "Clients: $($ClientCount) connected"; Color = [ColorLibrary]::TextColor })

            Foreach($ClientEntry in $ClientList) {
                $Rows.Add(@{ Text = "  - $($ClientEntry)"; Color = [ColorLibrary]::TextColor })
            }
        }

        $this.SyncStatRows($Rows)
        $this.ToggleBroadcastButton.SetLabel(($OnAir -EQ $true) ? 'Go Off-Air' : 'Go On-Air')
    }
}