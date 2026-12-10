using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER WINTER CABIN
#
# SNOWY NIGHT LANDSCAPE WITH FULL MOON, DISTANT WOODS, RISING CHIMNEY SMOKE,
# AND A CABIN WITH WARM LAMPLIGHT EMANATING THROUGH ITS WINDOW.
#
###############################################################################

Class UIVisualizerWinterCabin : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerWinterCabin() : base('Winter Cabin', 'Christmas') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizCabinPalette)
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

        $this.NativeRenderer.RenderWinterCabin(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
