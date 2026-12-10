using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER BEACH VOLLEYBALL
#
# EARLY-SUNSET COASTAL BEACH SCENE WITH SILHOUETTED PLAYERS JUMPING AND
# VOLLEYING OVER A CENTER NET UNDER A GLOWING HORIZON.
#
###############################################################################

Class UIVisualizerBeachVolleyball : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerBeachVolleyball() : base('Beach Volleyball', 'Summer') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizVolleyballPalette)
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

        $this.NativeRenderer.RenderBeachVolleyball(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
