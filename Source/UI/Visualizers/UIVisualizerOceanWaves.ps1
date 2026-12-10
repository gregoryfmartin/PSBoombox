using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER OCEAN WAVES
#
# TOP-DOWN CLOSE-UP OF TURQUOISE OCEAN WAVES AND FOAM CRESTS WASHING ASHORE
# BESIDE DRY GOLDEN SAND FEATURING A BLUE-AND-YELLOW SANDAL ON THE LEFT.
#
###############################################################################

Class UIVisualizerOceanWaves : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerOceanWaves() : base('Ocean Waves', 'Summer') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizOceanWavesPalette)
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

        $this.NativeRenderer.RenderOceanWaves(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
