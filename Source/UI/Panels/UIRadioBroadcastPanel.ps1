using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI RADIO BROADCAST PANEL
#
# UPPER-LEFT RADIO MODE PANEL DISPLAYING ON-AIR STATUS, STREAM URL, CODEC
# BITRATE, LISTENER TELEMETRY, STREAM HEALTH, AND BROADCAST ACTION BUTTONS.
#
###############################################################################

Class UIRadioBroadcastPanel : UIPanel {
    [UILabel]$StatusLabel
    [UILabel]$StreamUrlLabel
    [UILabel]$FormatLabel
    [UILabel]$ListenersLabel
    [UILabel]$PlaylistInfoLabel
    [UIButton]$ToggleBroadcastButton
    [UIButton]$LoadPlaylistButton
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
        $this.OnToggleBroadcast = $null
        $this.OnLoadPlaylist    = $null

        $this.UpdateDimensions()
        $this.SetupTitle('Broadcast Info', [ColorLibrary]::TextActiveColor)

        [UIRadioBroadcastPanel]$SelfPanel = $this
        [Int]$InnerWidth                  = [Math]::Max(20, ($this.Width - 3))
        [Int]$ContentCol                  = $LeftCol + 2
        [Int]$ActionRow                   = [Math]::Max(($TopRow + 2), ($BottomRow - 1))

        $this.StatusLabel       = [UILabel]::new('Status : OFF-AIR   Health: Off-Air', [ATCoordinates]::new(($TopRow + 1), $ContentCol), [ColorLibrary]::BoomboxStatusStopped, $InnerWidth)
        $this.StreamUrlLabel    = [UILabel]::new('Stream : http://127.0.0.1:8000/stream', [ATCoordinates]::new(($TopRow + 2), $ContentCol), [ColorLibrary]::TextColor, $InnerWidth)
        $this.FormatLabel       = [UILabel]::new('Format : AAC-ADTS 44.1kHz 128k', [ATCoordinates]::new(($TopRow + 3), $ContentCol), [ColorLibrary]::BoomboxFooterHint, $InnerWidth)
        $this.ListenersLabel    = [UILabel]::new('Listen : 0 / 5   Up: 00:00:00   Drop: 0', [ATCoordinates]::new(($TopRow + 4), $ContentCol), [ColorLibrary]::TextColor, $InnerWidth)
        $this.PlaylistInfoLabel = [UILabel]::new('List   : (None loaded)', [ATCoordinates]::new(($TopRow + 5), $ContentCol), [ColorLibrary]::BoomboxFooterHint, $InnerWidth)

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

        $this.UiElementListing[0]  = $this.StatusLabel
        $this.UiElementListing[1]  = $this.StreamUrlLabel
        $this.UiElementListing[2]  = $this.FormatLabel
        $this.UiElementListing[3]  = $this.ListenersLabel
        $this.UiElementListing[4]  = $this.PlaylistInfoLabel
        $this.UiElementListing[10] = $this.ToggleBroadcastButton
        $this.UiElementListing[11] = $this.LoadPlaylistButton
    }

    [Void]Resize(
        [Int]$TopRow,
        [Int]$BottomRow,
        [Int]$LeftCol,
        [Int]$RightCol
    ) {
        $this.SetBounds([ATCoordinates]::new($TopRow, $LeftCol), [ATCoordinates]::new($BottomRow, $RightCol))

        [Int]$InnerWidth = [Math]::Max(20, ($this.Width - 3))
        [Int]$ContentCol = $LeftCol + 2
        [Int]$ActionRow  = [Math]::Max(($TopRow + 2), ($BottomRow - 1))

        $this.StatusLabel.SetLayout([ATCoordinates]::new(($TopRow + 1), $ContentCol), $InnerWidth)
        $this.StreamUrlLabel.SetLayout([ATCoordinates]::new(($TopRow + 2), $ContentCol), $InnerWidth)
        $this.FormatLabel.SetLayout([ATCoordinates]::new(($TopRow + 3), $ContentCol), $InnerWidth)
        $this.ListenersLabel.SetLayout([ATCoordinates]::new(($TopRow + 4), $ContentCol), $InnerWidth)
        $this.PlaylistInfoLabel.SetLayout([ATCoordinates]::new(($TopRow + 5), $ContentCol), $InnerWidth)
        $this.ToggleBroadcastButton.SetCoordinates([ATCoordinates]::new($ActionRow, $ContentCol))
        $this.LoadPlaylistButton.SetCoordinates([ATCoordinates]::new($ActionRow, ($ContentCol + 16)))

        $this.SetAllElementsDirty()
    }

    [Boolean]HandleZoneNavigationKey(
        [ConsoleKeyInfo]$KeyInfo,
        [Context]$Context
    ) {
        If(($KeyInfo.Key -EQ [ConsoleKey]::LeftArrow) -OR ($KeyInfo.Key -EQ [ConsoleKey]::RightArrow)) {
            [Int]$NextKey = ($this.ActiveIndex -EQ 10) ? 11 : 10
            $this.FocusElementByKey($NextKey, $Context)

            Return $true
        }

        Return $false
    }

    [Void]SyncFromRadio(
        [MMRadioService]$RadioService
    ) {
        If($null -EQ $RadioService) {
            Return
        }

        [Hashtable]$Stats = $RadioService.GetBroadcastStats()
        [Boolean]$OnAir   = ($Stats.IsOnAir -EQ $true)
        [String]$Health   = [String]$Stats.Health

        [String]$StateText     = ($OnAir -EQ $true) ? "● ON-AIR   Health: $($Health)" : "OFF-AIR   Health: $($Health)"
        [TrueColor]$StateColor = [ColorLibrary]::BoomboxStatusStopped

        If($OnAir -EQ $true) {
            $StateColor = ($Health -EQ 'Degraded') ? [ColorLibrary]::BoomboxStatusPaused : [ColorLibrary]::BoomboxStatusPlaying
        } Elseif($Health -EQ 'Error') {
            $StateColor = [ColorLibrary]::BoomboxStatusError
        }

        [String]$StatusLine = "Status : $($StateText)"

        If($this.StatusLabel.UserData.TrimEnd() -NE (Format-TruncatedText $StatusLine $this.StatusLabel.MaxWidth)) {
            $this.StatusLabel.SetText($StatusLine)
        }

        If([Object]::ReferenceEquals($this.StatusLabel.ActiveColor, $StateColor) -EQ $false) {
            $this.StatusLabel.SetActiveColor($StateColor)
        }

        [String]$UrlLine = "Stream : $($Stats.StreamUrl)"

        If($this.StreamUrlLabel.UserData.TrimEnd() -NE (Format-TruncatedText $UrlLine $this.StreamUrlLabel.MaxWidth)) {
            $this.StreamUrlLabel.SetText($UrlLine)
        }

        [String]$WebTag     = ($Stats.WebEnabled -EQ $true) ? 'Web: /' : 'Web: Off'
        [String]$FormatLine = "Format : AAC-ADTS 44.1kHz $($Stats.BitrateKbps)k  $($WebTag)"

        If($this.FormatLabel.UserData.TrimEnd() -NE (Format-TruncatedText $FormatLine $this.FormatLabel.MaxWidth)) {
            $this.FormatLabel.SetText($FormatLine)
        }

        [TimeSpan]$UpSpan    = [TimeSpan]::FromSeconds([Math]::Max(0, [Int]$Stats.UptimeSeconds))
        [String]$UpStr       = $UpSpan.ToString('hh\:mm\:ss')
        [String]$ListenLine  = "Listen : $($Stats.ListenerCount) / $($Stats.MaxListeners)   Up: $($UpStr)   Drop: $($Stats.DroppedClients)"

        If($this.ListenersLabel.UserData.TrimEnd() -NE (Format-TruncatedText $ListenLine $this.ListenersLabel.MaxWidth)) {
            $this.ListenersLabel.SetText($ListenLine)
        }

        [String]$InfoLine      = ''
        [TrueColor]$InfoColor  = [ColorLibrary]::BoomboxFooterHint

        If($Stats.HasPendingConfigRestart -EQ $true) {
            $InfoLine  = 'Note   : Settings changed - restart broadcast to apply'
            $InfoColor = [ColorLibrary]::BoomboxWarningTitle
        } Else {
            [String]$PName = ($Stats.PlaylistName.Length -GT 0) ? $Stats.PlaylistName : '(None loaded)'
            $InfoLine      = "List   : $($PName) ($($Stats.PlaylistTrackCount))"
            $InfoColor     = [ColorLibrary]::BoomboxFooterHint
        }

        If($this.PlaylistInfoLabel.UserData.TrimEnd() -NE (Format-TruncatedText $InfoLine $this.PlaylistInfoLabel.MaxWidth)) {
            $this.PlaylistInfoLabel.SetText($InfoLine)
        }

        If([Object]::ReferenceEquals($this.PlaylistInfoLabel.ActiveColor, $InfoColor) -EQ $false) {
            $this.PlaylistInfoLabel.SetActiveColor($InfoColor)
        }

        $this.ToggleBroadcastButton.SetLabel(($OnAir -EQ $true) ? 'Go Off-Air' : 'Go On-Air')
    }
}