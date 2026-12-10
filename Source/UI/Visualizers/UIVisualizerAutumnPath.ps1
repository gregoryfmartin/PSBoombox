using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER AUTUMN PATH
#
# PERSPECTIVE FOREST TRAIL BORDERED BY LAYERED AUTUMN TREES WITH CRIMSON,
# AMBER, AND GOLD CANOPIES SHOWERING LEAVES TO THE GROUND.
#
###############################################################################

Class UIVisualizerAutumnPath : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerAutumnPath() : base('Autumn Path', 'Fall') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizAutumnPathPalette)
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

        $this.NativeRenderer.RenderAutumnPath(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
