using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER CHRISTMAS TREE
#
# FESTIVE SCALABLE EVERGREEN TREE WITH TWINKLING COLORED LIGHTS, GOLD STAR
# TOPPER, AND FREQUENCY-REACTIVE SNOWFALL (TREBLE DENSITY + BASS WIND GUSTS).
#
###############################################################################

Class UIVisualizerChristmasTree : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerChristmasTree() : base('Christmas Tree', 'Christmas') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizChristmasPalette)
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

        $this.NativeRenderer.RenderChristmasTree(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
