using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER SPRING MEADOW
#
# SUNLIT ROLLING SPRING HILLS AND WILDFLOWER PLAIN WITH WIND-DRIVEN FLOWER
# PETALS BLOWING ACROSS THE SKY AND MEADOW.
#
###############################################################################

Class UIVisualizerSpringMeadow : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerSpringMeadow() : base('Spring Meadow', 'Spring') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizSpringMeadowPalette)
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

        $this.NativeRenderer.RenderSpringMeadow(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
