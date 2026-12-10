using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER AUTUMN BIKE RIDE
#
# LATE-AFTERNOON SUBURBAN STREET SCENE FEATURING SILHOUETTED CHILDREN RIDING
# BICYCLES PAST SCROLLING HOMES AND DRIFTING AUTUMN LEAVES.
#
###############################################################################

Class UIVisualizerAutumnBikeRide : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerAutumnBikeRide() : base('Autumn Bike Ride', 'Fall') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizAutumnBikePalette)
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

        $this.NativeRenderer.RenderAutumnBikeRide(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
