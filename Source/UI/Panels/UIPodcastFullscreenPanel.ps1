using namespace System
using namespace System.Collections.Generic
using namespace System.IO
using namespace System.Text

Set-StrictMode -Version Latest





###############################################################################
#
# UI PODCAST FULLSCREEN PANEL
#
# FULLSCREEN PODCAST NOW-PLAYING VIEW RENDERING ALBUM ARTWORK ON THE LEFT (VIA
# OPTION B KGP / SIXEL / HALF-BLOCK CANVAS), EPISODE METADATA & PROGRESS BAR ON
# THE RIGHT, AND SCROLLABLE SHOW NOTES.
#
###############################################################################

Class UIPodcastFullscreenPanel {
    Static [String]$ScrollUpGlyph        = "`u{25B2}"
    Static [String]$ScrollDownGlyph      = "`u{25BC}"
    Static [String]$AsciiScrollUpGlyph   = '^'
    Static [String]$AsciiScrollDownGlyph = 'v'

    [Int]$LayoutWidth
    [Int]$LayoutHeight
    [Int]$ArtTopRow
    [Int]$ArtLeftCol
    [Int]$ArtCellCols
    [Int]$ArtCellRows
    [Int]$MetaLeftCol
    [Int]$MetaWidth
    [Int]$NotesTopRow
    [Int]$NotesVisibleRows
    [Int]$NotesScrollOffset
    [Boolean]$Dirty
    [Boolean]$NotesDirty
    [String]$LastShownNotesGuid
    [List[String]]$WrappedNotes
    [UITrackProgressBar]$ProgressBar
    [UIVisualizerCanvas]$Canvas
    [UITerminalArtworkRenderer]$ArtworkRenderer
    [MMPodcastEpisode]$CurrentEpisode
    [String]$CachedArtworkPath

    UIPodcastFullscreenPanel(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight,
        [UIVisualizerCanvas]$Canvas,
        [UITerminalArtworkRenderer]$ArtworkRenderer
    ) {
        $this.Canvas             = $Canvas
        $this.ArtworkRenderer    = $ArtworkRenderer
        $this.NotesScrollOffset  = 0
        $this.LastShownNotesGuid = ''
        $this.WrappedNotes       = [List[String]]::new()
        $this.CurrentEpisode     = $null
        $this.CachedArtworkPath  = ''
        $this.Dirty              = $true
        $this.NotesDirty         = $true

        $this.ProgressBar = [UITrackProgressBar]::new([ATCoordinates]::new(1, 1), 20)

        $this.Resize($LayoutWidth, $LayoutHeight)
    }

    [Void]Resize(
        [Int]$LayoutWidth,
        [Int]$LayoutHeight
    ) {
        $this.LayoutWidth  = [Math]::Max(80, $LayoutWidth)
        $this.LayoutHeight = [Math]::Max(24, $LayoutHeight)

        # COMPUTE SQUARE-ASPECT ARTWORK AREA ON LEFT SIDE (~2 COLS = 1 ROW)
        [Int]$AvailRows       = [Math]::Max(8, ($this.LayoutHeight - 5))
        [Int]$MaxArtColsByW   = [Int][Math]::Floor($this.LayoutWidth * 0.42)
        [Int]$TargetArtRows   = [Math]::Min($AvailRows, [Int][Math]::Floor($MaxArtColsByW / 2))
        $this.ArtCellRows     = [Math]::Max(8, $TargetArtRows)
        $this.ArtCellCols     = [Math]::Min($MaxArtColsByW, ($this.ArtCellRows * 2))
        $this.ArtTopRow       = 3
        $this.ArtLeftCol      = 3

        $this.MetaLeftCol      = $this.ArtLeftCol + $this.ArtCellCols + 3
        $this.MetaWidth        = [Math]::Max(24, ($this.LayoutWidth - $this.MetaLeftCol - 2))
        $this.NotesTopRow      = 11
        $this.NotesVisibleRows = [Math]::Max(4, ($this.LayoutHeight - $this.NotesTopRow - 2))

        [Int]$BarWidth = [Math]::Max(12, ($this.MetaWidth - 16))
        $this.ProgressBar.SetLayout([ATCoordinates]::new(9, $this.MetaLeftCol), $BarWidth)

        If($null -NE $this.CurrentEpisode) {
            $this.RebuildWrappedNotes($this.CurrentEpisode.Description)
        }

        If($null -NE $this.ArtworkRenderer) {
            $this.ArtworkRenderer.Invalidate()
        }

        $this.Dirty      = $true
        $this.NotesDirty = $true
    }

    [Void]SetEpisode(
        [MMPodcastEpisode]$Episode,
        [String]$ArtworkPath
    ) {
        [String]$NewGuid = ($null -NE $Episode) ? $Episode.Guid : ''
        [String]$NewArt  = ($null -NE $ArtworkPath) ? $ArtworkPath : ''

        If($NewGuid -NE $this.LastShownNotesGuid) {
            $this.LastShownNotesGuid = $NewGuid
            $this.NotesScrollOffset  = 0
            $this.RebuildWrappedNotes(($null -NE $Episode) ? $Episode.Description : '')

            If($null -NE $this.ArtworkRenderer) {
                $this.ArtworkRenderer.Invalidate()
            }

            $this.Dirty = $true
        }

        If($NewArt -NE $this.CachedArtworkPath) {
            $this.CachedArtworkPath = $NewArt

            If($null -NE $this.ArtworkRenderer) {
                $this.ArtworkRenderer.Invalidate()
            }

            $this.Dirty = $true
        }

        $this.CurrentEpisode = $Episode
    }

    [Void]RebuildWrappedNotes(
        [String]$RawDescription
    ) {
        $this.WrappedNotes.Clear()

        [String]$Clean = [String]::IsNullOrWhiteSpace($RawDescription) ? 'No episode show notes provided.' : $RawDescription.Trim()
        [Int]$WrapW    = [Math]::Max(18, ($this.MetaWidth - 2))

        Foreach($Paragraph in $Clean.Split("`n")) {
            [String]$TrimPara = $Paragraph.Trim()

            If($TrimPara.Length -EQ 0) {
                $this.WrappedNotes.Add('')

                Continue
            }

            [String[]]$Words  = $TrimPara.Split(' ', [StringSplitOptions]::RemoveEmptyEntries)
            [StringBuilder]$LineSb = [StringBuilder]::new()

            Foreach($Word in $Words) {
                If($LineSb.Length -EQ 0) {
                    If($Word.Length -GT $WrapW) {
                        $this.WrappedNotes.Add($Word.Substring(0, $WrapW))
                    } Else {
                        $null = $LineSb.Append($Word)
                    }
                } Elseif(($LineSb.Length + 1 + $Word.Length) -LE $WrapW) {
                    $null = $LineSb.Append(' ').Append($Word)
                } Else {
                    $this.WrappedNotes.Add($LineSb.ToString())
                    $LineSb.Clear()

                    If($Word.Length -GT $WrapW) {
                        $this.WrappedNotes.Add($Word.Substring(0, $WrapW))
                    } Else {
                        $null = $LineSb.Append($Word)
                    }
                }
            }

            If($LineSb.Length -GT 0) {
                $this.WrappedNotes.Add($LineSb.ToString())
            }
        }

        [Int]$MaxOff = [Math]::Max(0, ($this.WrappedNotes.Count - $this.NotesVisibleRows))
        $this.NotesScrollOffset = [Math]::Clamp($this.NotesScrollOffset, 0, $MaxOff)
        $this.NotesDirty        = $true
    }

    [Void]ScrollNotes(
        [Int]$Delta
    ) {
        [Int]$MaxOff    = [Math]::Max(0, ($this.WrappedNotes.Count - $this.NotesVisibleRows))
        [Int]$NewOffset = [Math]::Clamp(($this.NotesScrollOffset + $Delta), 0, $MaxOff)

        If($NewOffset -NE $this.NotesScrollOffset) {
            $this.NotesScrollOffset = $NewOffset
            $this.NotesDirty        = $true
        }
    }

    [Void]JumpNotesTo(
        [Int]$TargetOffset
    ) {
        [Int]$MaxOff    = [Math]::Max(0, ($this.WrappedNotes.Count - $this.NotesVisibleRows))
        [Int]$NewOffset = [Math]::Clamp($TargetOffset, 0, $MaxOff)

        If($NewOffset -NE $this.NotesScrollOffset) {
            $this.NotesScrollOffset = $NewOffset
            $this.NotesDirty        = $true
        }
    }

    [Void]SyncFromPlayer(
        [MMMediaPlayer]$Player
    ) {
        If($null -EQ $Player) {
            Return
        }

        $this.ProgressBar.SetProgress($Player.PositionMs, $Player.DurationMs)
    }

    [Void]Draw(
        [MMMediaPlayer]$Player,
        [MMPodcastFeed]$Feed
    ) {
        If($this.Dirty -EQ $true) {
            $this.ProgressBar.Dirty = $true
            $this.NotesDirty        = $true
        }

        [ATStringComposite]$Out = [ATStringComposite]::new()
        [String]$ArtSeq        = ''

        If($this.Dirty -EQ $true) {
            # DRAW TOP HEADER BAR
            [String]$TopTitle = ($null -NE $Feed) ? "Now Playing Podcast: $($Feed.Title)" : 'Now Playing Podcast'
            [String]$ClippedH = Format-PaddedText $TopTitle ($this.LayoutWidth - 4)

            $Out.CompositeActual.Add(
                [ATString]@{
                    Prefix = [ATStringPrefix]@{
                        ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::BoomboxPodcastMetaLabel)
                        Coordinates     = [ATCoordinates]::new(1, 3)
                    }
                    UserData   = "$($ClippedH)"
                    UseATReset = $true
                }
            )

            # DRAW METADATA BLOCK ON RIGHT
            [String]$ShowVal  = ($null -NE $Feed) ? $Feed.Title : ''
            [String]$AuthVal  = ($null -NE $Feed) ? $Feed.Author : ''
            [String]$EpVal    = ($null -NE $this.CurrentEpisode) ? $this.CurrentEpisode.Title : '(No episode)'
            [String]$DateVal  = ($null -NE $this.CurrentEpisode) ? $this.CurrentEpisode.GetPublishedDisplayDate() : ''

            If($DateVal.Length -EQ 0) {
                $DateVal = 'Unknown'
            }

            [Boolean]$IsDownloaded = (($null -NE $this.CurrentEpisode) -AND ($this.CurrentEpisode.IsDownloaded() -EQ $true))
            [String]$SrcVal        = ($IsDownloaded -EQ $true) ? 'Downloaded (Local)' : 'Streaming (HTTP)'
            [TrueColor]$SrcColor   = ($IsDownloaded -EQ $true) ? [ColorLibrary]::BoomboxPodcastDownloaded : [ColorLibrary]::BoomboxPodcastStreaming
            [String]$SrcPrefix     = 'Source  : '
            [Int]$SrcValWidth      = [Math]::Max(1, ($this.MetaWidth - $SrcPrefix.Length))
            [String]$SrcValTxt     = Format-PaddedText $SrcVal $SrcValWidth

            [String]$Row3Txt  = Format-PaddedText "Show    : $($ShowVal)" $this.MetaWidth
            [String]$Row4Txt  = Format-PaddedText "Episode : $($EpVal)" $this.MetaWidth
            [String]$Row5Txt  = Format-PaddedText "Author  : $($AuthVal)" $this.MetaWidth
            [String]$Row6Txt  = Format-PaddedText "Date    : $($DateVal)" $this.MetaWidth
            [String]$Row10Txt = Format-PaddedText 'Show Notes:' ($this.MetaWidth - 2)

            $Out.CompositeActual.Add([ATString]@{ Prefix = [ATStringPrefix]@{ ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::BoomboxPodcastMetaLabel); Coordinates = [ATCoordinates]::new(3, $this.MetaLeftCol) }; UserData = "$($Row3Txt)"; UseATReset = $true })
            $Out.CompositeActual.Add([ATString]@{ Prefix = [ATStringPrefix]@{ ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::BoomboxPodcastMetaValue); Coordinates = [ATCoordinates]::new(4, $this.MetaLeftCol) }; UserData = "$($Row4Txt)"; UseATReset = $true })
            $Out.CompositeActual.Add([ATString]@{ Prefix = [ATStringPrefix]@{ ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::BoomboxFooterHint); Coordinates = [ATCoordinates]::new(5, $this.MetaLeftCol) }; UserData = "$($Row5Txt)"; UseATReset = $true })
            $Out.CompositeActual.Add([ATString]@{ Prefix = [ATStringPrefix]@{ ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::BoomboxFooterHint); Coordinates = [ATCoordinates]::new(6, $this.MetaLeftCol) }; UserData = "$($Row6Txt)"; UseATReset = $true })
            $Out.CompositeActual.Add([ATString]@{ Prefix = [ATStringPrefix]@{ ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::BoomboxFooterHint); Coordinates = [ATCoordinates]::new(7, $this.MetaLeftCol) }; UserData = "$($SrcPrefix)"; UseATReset = $true })
            $Out.CompositeActual.Add([ATString]@{ Prefix = [ATStringPrefix]@{ ForegroundColor = [ATForegroundColor24]::new($SrcColor); Coordinates = [ATCoordinates]::new(7, ($this.MetaLeftCol + $SrcPrefix.Length)) }; UserData = "$($SrcValTxt)"; UseATReset = $true })
            $Out.CompositeActual.Add([ATString]@{ Prefix = [ATStringPrefix]@{ ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::BoomboxPodcastMetaLabel); Coordinates = [ATCoordinates]::new(10, $this.MetaLeftCol) }; UserData = "$($Row10Txt)"; UseATReset = $true })

            # PREPARE ARTWORK SEQUENCE OR FALLBACK PLACEHOLDER
            [String]$ArtSeq     = ''
            [Boolean]$ArtReady  = $false

            If(($null -NE $this.ArtworkRenderer) -AND ($this.CachedArtworkPath.Length -GT 0) -AND ([File]::Exists($this.CachedArtworkPath) -EQ $true)) {
                $ArtSeq = $this.ArtworkRenderer.BuildPositionedSequence(
                    $this.CachedArtworkPath,
                    $this.ArtTopRow,
                    $this.ArtLeftCol,
                    $this.ArtCellCols,
                    $this.ArtCellRows
                )

                $ArtReady = ($ArtSeq.Length -GT 0) -OR ($this.ArtworkRenderer.HasRenderedGraphics -EQ $true)
            }

            If($ArtReady -EQ $false) {
                [String]$BlankBox = (' ' * $this.ArtCellCols)
                [String]$NoArtMsg = (Format-TruncatedText '[ No Artwork ]' $this.ArtCellCols)

                For([Int]$R = 0; $R -LT $this.ArtCellRows; $R++) {
                    [String]$RowFill = ($R -EQ [Int][Math]::Floor($this.ArtCellRows / 2)) ? $NoArtMsg.PadLeft([Int][Math]::Floor(($this.ArtCellCols + $NoArtMsg.Length) / 2), ' ').PadRight($this.ArtCellCols, ' ') : $BlankBox
                    $Out.CompositeActual.Add(
                        [ATString]@{
                            Prefix = [ATStringPrefix]@{
                                ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::TextInactiveColor)
                                Coordinates     = [ATCoordinates]::new(($this.ArtTopRow + $R), $this.ArtLeftCol)
                            }
                            UserData   = "$($RowFill)"
                            UseATReset = $true
                        }
                    )
                }
            }
        }

        If($this.NotesDirty -EQ $true) {
            [Int]$NotesW    = [Math]::Max(18, ($this.MetaWidth - 2))
            [Int]$IndCol    = $this.MetaLeftCol + $NotesW
            [Int]$MaxOff    = [Math]::Max(0, ($this.WrappedNotes.Count - $this.NotesVisibleRows))
            [Boolean]$CanUp = ($this.NotesScrollOffset -GT 0)
            [Boolean]$CanDn = ($this.NotesScrollOffset -LT $MaxOff)

            For([Int]$R = 0; $R -LT $this.NotesVisibleRows; $R++) {
                [Int]$LineIdx  = $this.NotesScrollOffset + $R
                [String]$LineT = ($LineIdx -LT $this.WrappedNotes.Count) ? $this.WrappedNotes[$LineIdx] : ''
                [String]$PadL  = Format-PaddedText $LineT $NotesW

                $Out.CompositeActual.Add(
                    [ATString]@{
                        Prefix = [ATStringPrefix]@{
                            ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::TextActiveColor)
                            Coordinates     = [ATCoordinates]::new(($this.NotesTopRow + $R), $this.MetaLeftCol)
                        }
                        UserData   = "$($PadL)"
                        UseATReset = $true
                    }
                )

                [String]$IndGlyph = ' '
                [String]$UpGlyph  = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? [UIPodcastFullscreenPanel]::AsciiScrollUpGlyph : [UIPodcastFullscreenPanel]::ScrollUpGlyph
                [String]$DnGlyph  = ([ATControlSequences]::UseAsciiGlyphFallback -EQ $true) ? [UIPodcastFullscreenPanel]::AsciiScrollDownGlyph : [UIPodcastFullscreenPanel]::ScrollDownGlyph

                If(($R -EQ 0) -AND ($CanUp -EQ $true)) {
                    $IndGlyph = $UpGlyph
                } Elseif(($R -EQ ($this.NotesVisibleRows - 1)) -AND ($CanDn -EQ $true)) {
                    $IndGlyph = $DnGlyph
                }

                $Out.CompositeActual.Add(
                    [ATString]@{
                        Prefix = [ATStringPrefix]@{
                            ForegroundColor = [ATForegroundColor24]::new([ColorLibrary]::UIListScrollIndicator)
                            Coordinates     = [ATCoordinates]::new(($this.NotesTopRow + $R), $IndCol)
                        }
                        UserData   = "$($IndGlyph)"
                        UseATReset = $true
                    }
                )
            }

            $this.NotesDirty = $false
        }

        If($Out.CompositeActual.Count -GT 0) {
            Write-Host "$($Out.ToAnsiControlSequenceString())" -NoNewline
        }

        If(($this.Dirty -EQ $true) -AND ($ArtSeq.Length -GT 0)) {
            If(([Console]::IsOutputRedirected -EQ $true) -OR ($null -EQ $this.Canvas) -OR ($null -EQ $this.Canvas.NativeCanvas) -OR ($this.Canvas.NativeCanvas.WriteConsoleUtf16($ArtSeq) -EQ $false)) {
                Write-Host $ArtSeq -NoNewline
            }
        }

        If($this.ProgressBar.Dirty -EQ $true) {
            Write-Host "$($this.ProgressBar.ToAnsiControlSequenceString())" -NoNewline
            $this.ProgressBar.Dirty = $false
        }

        $this.Dirty = $false
    }
}
