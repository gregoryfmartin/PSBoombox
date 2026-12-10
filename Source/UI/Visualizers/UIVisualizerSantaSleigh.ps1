using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER SANTA SLEIGH
#
# SILHOUETTES OF SANTA'S SLEIGH AND GALLOPING REINDEER TEAM FLYING ACROSS A
# MOONLIT STARRY NIGHT SKY WITH A SHIMMERING MAGIC STARDUST TRAIL.
#
###############################################################################

Class UIVisualizerSantaSleigh : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerSantaSleigh() : base('Santa''s Sleigh', 'Christmas') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizSleighPalette)
    }

    [Void]Reset() {
        $this.NativeRenderer.Reset()
    }

    [Void]RenderFrame(
        [UIVisualizerCanvas]$Canvas,
        [Single[]]$Spectrum,
        [Single[]]$Waveform,
        [Single[]]$Metrics,
        [Double]$DeltaTime
    ) {
        If($null -EQ $Canvas) {
            Return
        }

        $this.NativeRenderer.RenderSantaSleigh(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
