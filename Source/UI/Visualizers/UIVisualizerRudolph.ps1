using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# UI VISUALIZER RUDOLPH
#
# CLOSE-UP PORTRAIT OF RUDOLPH THE RED-NOSED REINDEER WITH ANTLERS, EARS,
# BLINKING EYES, COLLAR, AND A BRIGHT TWINKLING GLOWING RED NOSE.
#
###############################################################################

Class UIVisualizerRudolph : UIVisualizerBase {
    [Object]$NativeRenderer
    [Int[]]$PackedPalette

    UIVisualizerRudolph() : base('Rudolph', 'Christmas') {
        $this.NativeRenderer = [MMEqualizerEngineNative]::CreateVisualizerRenderer()

        $this.RefreshPalette()
    }

    [Void]RefreshPalette() {
        $this.PackedPalette = [UIVisualizerCanvas]::PackPalette([ColorLibrary]::BoomboxVizRudolphPalette)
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

        $this.NativeRenderer.RenderRudolph(
            $Canvas.NativeCanvas,
            $Spectrum,
            $Metrics,
            $DeltaTime,
            $this.PackedPalette
        )
    }
}
