using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER FLOWER GARDEN
#
# SUNLIT WOODEN GARDEN FENCE BORDERED BY LUSH FOLIAGE AND DANCING HERO BLOOMS
# SWAYING AND PULSING TO SPECTRUM ENERGY AND FLOATING GOLDEN POLLEN.
#
###############################################################################

Class UIVisualizerFlowerGarden : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerFlowerGarden() : base('Flower Garden', 'Spring') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizFlowerGardenPalette)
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

        $this.NativeRenderer.RenderFlowerGarden(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
