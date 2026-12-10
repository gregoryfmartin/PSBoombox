using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER FIREPLACE
#
# CLOSE-UP STONE CABIN FIREPLACE WITH WOODEN MANTEL, FESTIVE GARLAND AND
# STOCKINGS, LOGS, EMBERS, AUDIO-REACTIVE FLAMES, AND RISING CRACKLING SPARKS.
#
###############################################################################

Class UIVisualizerFireplace : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerFireplace() : base('Cozy Fireplace', 'Christmas') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizFireplacePalette)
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

        $this.NativeRenderer.RenderFireplace(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
