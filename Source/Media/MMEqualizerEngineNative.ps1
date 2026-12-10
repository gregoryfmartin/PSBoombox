using namespace System
using namespace System.IO

Set-StrictMode -Version Latest





###############################################################################
#
# MM EQUALIZER ENGINE NATIVE
#
# SCOPED C# NATIVE SUBSYSTEM LOADER COMPILING ALL MODULAR SOURCE FILES UNDER
# SOURCE/MEDIA/NATIVE/ IN A SINGLE ADD-TYPE PASS:
#   1. CROSS-PLATFORM AUDIO DECODING, 10-BAND BIQUAD EQ DSP, 1024-PT FFT
#      ANALYZER, RING-BUFFERED AUDIO OUTPUT (WINMM, COREAUDIO, PULSEAUDIO),
#      AND HTTP/AAC-ADTS RADIO BROADCASTING.
#   2. 60 FPS DOUBLE-BUFFERED ANSI VISUALIZER CANVAS & RENDERING KERNELS.
#   3. TERMINAL GRAPHICS CAPABILITY PROBING, PURE-C# MULTI-FORMAT AUDIO
#      METADATA READERS, AND ASYNC HTTP DOWNLOAD JOBS.
#
###############################################################################

If($null -EQ ('PSBoombox.NativeAudioEngine' -AS [Type])) {
    [String]$NativeSourceDir = Join-Path -Path $PSScriptRoot -ChildPath 'Native'
    [FileInfo[]]$CsFiles     = @(Get-ChildItem -Path $NativeSourceDir -Filter '*.cs' -File | Sort-Object -Property Name)
    [String[]]$CsPaths       = [String[]]::new($CsFiles.Length)

    For([Int]$Idx = 0; $Idx -LT $CsFiles.Length; $Idx++) {
        $CsPaths[$Idx] = $CsFiles[$Idx].FullName
    }

    If($CsPaths.Length -GT 0) {
        Add-Type -Path $CsPaths
    }
}





###############################################################################
#
# MM EQUALIZER ENGINE BRIDGE
#
# POWERSHELL FACTORY AND TEST HELPER WRAPPER FOR PSBOOMBOX NATIVE CLASSES
# (AUDIO ENGINE, RADIO ENGINE, DSP, ANALYZER, VISUALIZER CANVAS & RENDERER,
# TERMINAL GRAPHICS, HTTP DOWNLOADS, AND AUDIO METADATA).
#
###############################################################################

Class MMEqualizerEngineNative {
    Static [Object]CreateEngine() {
        [Type]$EngineType = 'PSBoombox.NativeAudioEngine' -AS [Type]

        Return $EngineType::new()
    }

    Static [Object]CreateRadioEngine() {
        [Type]$RadioType = 'PSBoombox.NativeRadioEngine' -AS [Type]

        Return $RadioType::new()
    }

    Static [String]GetPreferredLanIPv4() {
        [Type]$RadioType = 'PSBoombox.NativeRadioEngine' -AS [Type]

        Return $RadioType::GetPreferredLanIPv4()
    }

    Static [Boolean]IsFfmpegAvailable() {
        [Type]$FfmpegType = 'PSBoombox.FfmpegPipeAudio' -AS [Type]

        Return [Boolean]($FfmpegType::IsFfmpegAvailable())
    }

    Static [Object]ExtractAdtsFramesForTest(
        [Byte[]]$RawStream
    ) {
        [Type]$EncoderType = 'PSBoombox.FfmpegAacAdtsEncoder' -AS [Type]

        Return $EncoderType::ExtractAdtsFramesForTest($RawStream)
    }

    Static [Object]CreateVisualizerCanvas(
        [Int]$Width,
        [Int]$Height,
        [Int]$TopRow,
        [Int]$LeftCol
    ) {
        [Type]$CanvasType = 'PSBoombox.NativeVisualizerCanvas' -AS [Type]

        Return $CanvasType::new($Width, $Height, $TopRow, $LeftCol)
    }

    Static [Object]CreateVisualizerRenderer() {
        [Type]$RendererType = 'PSBoombox.NativeVisualizerRenderer' -AS [Type]

        Return $RendererType::new()
    }

    Static [Void]SetVisualizerUse256Color(
        [Boolean]$Enabled
    ) {
        [Type]$CanvasType = 'PSBoombox.NativeVisualizerCanvas' -AS [Type]

        $CanvasType::Use256ColorFallback = $Enabled
    }

    Static [Void]SetVisualizerUseAscii(
        [Boolean]$Enabled
    ) {
        [Type]$RendererType = 'PSBoombox.NativeVisualizerRenderer' -AS [Type]

        $RendererType::UseAsciiFallback = $Enabled
    }

    Static [Int]RgbToXterm256(
        [Int]$R,
        [Int]$G,
        [Int]$B
    ) {
        [Type]$CanvasType = 'PSBoombox.NativeVisualizerCanvas' -AS [Type]

        Return [Int]($CanvasType::RgbToXterm256($R, $G, $B))
    }

    Static [Single[]]ProcessBufferForTest(
        [Single[]]$Samples,
        [Int]$SampleRate,
        [Int]$Channels,
        [Boolean]$Enabled,
        [Double]$PreampDb,
        [Double[]]$BandGainsDb
    ) {
        [Type]$DspType = 'PSBoombox.EqualizerDsp' -AS [Type]

        Return $DspType::ProcessBufferForTest(
            $Samples,
            $SampleRate,
            $Channels,
            $Enabled,
            $PreampDb,
            $BandGainsDb
        )
    }

    Static [Single[]]AnalyzeBufferForTest(
        [Single[]]$Samples,
        [Int]$SampleRate,
        [Int]$Channels,
        [Int]$BarCount,
        [Boolean]$EqEnabled,
        [Double]$PreampDb,
        [Double[]]$BandGainsDb
    ) {
        [Type]$AnalyzerType = 'PSBoombox.AudioAnalyzer' -AS [Type]

        Return $AnalyzerType::AnalyzeBufferForTest(
            $Samples,
            $SampleRate,
            $Channels,
            $BarCount,
            $EqEnabled,
            $PreampDb,
            $BandGainsDb
        )
    }

    Static [Object]StartHttpDownload(
        [System.Net.Http.HttpClient]$Client,
        [String]$Url,
        [String]$DestinationPath,
        [System.Threading.CancellationTokenSource]$CancellationSource
    ) {
        [Type]$JobType = 'PSBoombox.NativeHttpDownloadJob' -AS [Type]

        Return $JobType::new($Client, $Url, $DestinationPath, $CancellationSource)
    }

    Static [Object]ProbeTerminalGraphics() {
        [Type]$GraphicsType = 'PSBoombox.NativeTerminalGraphics' -AS [Type]

        Return $GraphicsType::ProbeCapabilities()
    }

    Static [Boolean]DetectUse256ColorFallback() {
        [Type]$GraphicsType = 'PSBoombox.NativeTerminalGraphics' -AS [Type]

        Return [Boolean]($GraphicsType::DetectUse256ColorFallback())
    }

    Static [Boolean]DetectUseAsciiGlyphFallback() {
        [Type]$GraphicsType = 'PSBoombox.NativeTerminalGraphics' -AS [Type]

        Return [Boolean]($GraphicsType::DetectUseAsciiGlyphFallback())
    }

    Static [Boolean]DetectUseAsciiGlyphFallbackForEnvironment(
        [Boolean]$IsWindowsOs,
        [String]$Term,
        [String]$LcAll,
        [String]$LcCtype,
        [String]$Lang
    ) {
        [Type]$GraphicsType = 'PSBoombox.NativeTerminalGraphics' -AS [Type]

        Return [Boolean]($GraphicsType::DetectUseAsciiGlyphFallbackForEnvironment($IsWindowsOs, $Term, $LcAll, $LcCtype, $Lang))
    }

    Static [Object]ParseTerminalGraphicsProbeForTest(
        [String]$RawResponse
    ) {
        [Type]$GraphicsType = 'PSBoombox.NativeTerminalGraphics' -AS [Type]

        Return $GraphicsType::ParseProbeResponse($RawResponse)
    }

    Static [Object]ReadAudioMetadata(
        [String]$FilePath
    ) {
        [Type]$MetadataType = 'PSBoombox.NativeAudioMetadata' -AS [Type]

        Return $MetadataType::Read($FilePath)
    }
}
