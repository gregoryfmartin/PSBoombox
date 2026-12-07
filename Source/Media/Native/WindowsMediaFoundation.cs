using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

namespace PSBoombox {
    [StructLayout(LayoutKind.Explicit, Size = 24)]
    internal struct PropVariant {
        [FieldOffset(0)]
        public ushort vt;

        [FieldOffset(8)]
        public long hVal;

        [FieldOffset(8)]
        public ulong uhVal;
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct WAVEFORMATEX {
        public ushort wFormatTag;
        public ushort nChannels;
        public uint nSamplesPerSec;
        public uint nAvgBytesPerSec;
        public ushort nBlockAlign;
        public ushort wBitsPerSample;
        public ushort cbSize;
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct WAVEHDR {
        public IntPtr lpData;
        public uint dwBufferLength;
        public uint dwBytesRecorded;
        public IntPtr dwUser;
        public uint dwFlags;
        public uint dwLoops;
        public IntPtr lpNext;
        public IntPtr reserved;
    }

    [ComImport]
    [Guid("2cd2d921-c447-44a7-a13c-4adabfc247e3")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMFAttributes {
        [PreserveSig] int GetItem([In] ref Guid guidKey, IntPtr pValue);
        [PreserveSig] int GetItemType([In] ref Guid guidKey, out int pType);
        [PreserveSig] int CompareItem([In] ref Guid guidKey, IntPtr Value, [MarshalAs(UnmanagedType.Bool)] out bool pbResult);
        [PreserveSig] int Compare(IMFAttributes pTheirs, int MatchType, [MarshalAs(UnmanagedType.Bool)] out bool pbResult);
        [PreserveSig] int GetUINT32([In] ref Guid guidKey, out uint punValue);
        [PreserveSig] int GetUINT64([In] ref Guid guidKey, out ulong punValue);
        [PreserveSig] int GetDouble([In] ref Guid guidKey, out double pfValue);
        [PreserveSig] int GetGUID([In] ref Guid guidKey, out Guid pguidValue);
        [PreserveSig] int GetStringLength([In] ref Guid guidKey, out uint pcchLength);
        [PreserveSig] int GetString([In] ref Guid guidKey, IntPtr pwszValue, uint cchBufSize, out uint pcchLength);
        [PreserveSig] int GetAllocatedString([In] ref Guid guidKey, out IntPtr ppwszValue, out uint pcchLength);
        [PreserveSig] int GetBlobSize([In] ref Guid guidKey, out uint pcbBlobSize);
        [PreserveSig] int GetBlob([In] ref Guid guidKey, IntPtr pBuf, uint cbBufSize, out uint pcbBlobSize);
        [PreserveSig] int GetAllocatedBlob([In] ref Guid guidKey, out IntPtr ppBuf, out uint pcbSize);
        [PreserveSig] int GetUnknown([In] ref Guid guidKey, [In] ref Guid riid, out IntPtr ppv);
        [PreserveSig] int SetItem([In] ref Guid guidKey, IntPtr Value);
        [PreserveSig] int DeleteItem([In] ref Guid guidKey);
        [PreserveSig] int DeleteAllItems();
        [PreserveSig] int SetUINT32([In] ref Guid guidKey, uint unValue);
        [PreserveSig] int SetUINT64([In] ref Guid guidKey, ulong unValue);
        [PreserveSig] int SetDouble([In] ref Guid guidKey, double fValue);
        [PreserveSig] int SetGUID([In] ref Guid guidKey, [In] ref Guid guidValue);
        [PreserveSig] int SetString([In] ref Guid guidKey, [MarshalAs(UnmanagedType.LPWStr)] string wszValue);
        [PreserveSig] int SetBlob([In] ref Guid guidKey, IntPtr pBuf, uint cbBufSize);
        [PreserveSig] int SetUnknown([In] ref Guid guidKey, [MarshalAs(UnmanagedType.IUnknown)] object pUnknown);
        [PreserveSig] int LockStore();
        [PreserveSig] int UnlockStore();
        [PreserveSig] int GetCount(out uint pcItems);
        [PreserveSig] int GetItemByIndex(uint unIndex, out Guid pguidKey, IntPtr pValue);
        [PreserveSig] int CopyAllItems(IMFAttributes pDest);
    }

    [ComImport]
    [Guid("045fa593-8799-42b8-bc8d-8968c6453507")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMFMediaBuffer {
        [PreserveSig] int Lock(out IntPtr ppbBuffer, out uint pcbMaxLength, out uint pcbCurrentLength);
        [PreserveSig] int Unlock();
        [PreserveSig] int GetCurrentLength(out uint pcbCurrentLength);
        [PreserveSig] int SetCurrentLength(uint cbCurrentLength);
        [PreserveSig] int GetMaxLength(out uint pcbMaxLength);
    }

    [ComImport]
    [Guid("c40a00f2-b93a-4d80-ae8c-5a1c634f58e4")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMFSample {
        [PreserveSig] int GetItem([In] ref Guid guidKey, IntPtr pValue);
        [PreserveSig] int GetItemType([In] ref Guid guidKey, out int pType);
        [PreserveSig] int CompareItem([In] ref Guid guidKey, IntPtr Value, [MarshalAs(UnmanagedType.Bool)] out bool pbResult);
        [PreserveSig] int Compare(IMFAttributes pTheirs, int MatchType, [MarshalAs(UnmanagedType.Bool)] out bool pbResult);
        [PreserveSig] int GetUINT32([In] ref Guid guidKey, out uint punValue);
        [PreserveSig] int GetUINT64([In] ref Guid guidKey, out ulong punValue);
        [PreserveSig] int GetDouble([In] ref Guid guidKey, out double pfValue);
        [PreserveSig] int GetGUID([In] ref Guid guidKey, out Guid pguidValue);
        [PreserveSig] int GetStringLength([In] ref Guid guidKey, out uint pcchLength);
        [PreserveSig] int GetString([In] ref Guid guidKey, IntPtr pwszValue, uint cchBufSize, out uint pcchLength);
        [PreserveSig] int GetAllocatedString([In] ref Guid guidKey, out IntPtr ppwszValue, out uint pcchLength);
        [PreserveSig] int GetBlobSize([In] ref Guid guidKey, out uint pcbBlobSize);
        [PreserveSig] int GetBlob([In] ref Guid guidKey, IntPtr pBuf, uint cbBufSize, out uint pcbBlobSize);
        [PreserveSig] int GetAllocatedBlob([In] ref Guid guidKey, out IntPtr ppBuf, out uint pcbSize);
        [PreserveSig] int GetUnknown([In] ref Guid guidKey, [In] ref Guid riid, out IntPtr ppv);
        [PreserveSig] int SetItem([In] ref Guid guidKey, IntPtr Value);
        [PreserveSig] int DeleteItem([In] ref Guid guidKey);
        [PreserveSig] int DeleteAllItems();
        [PreserveSig] int SetUINT32([In] ref Guid guidKey, uint unValue);
        [PreserveSig] int SetUINT64([In] ref Guid guidKey, ulong unValue);
        [PreserveSig] int SetDouble([In] ref Guid guidKey, double fValue);
        [PreserveSig] int SetGUID([In] ref Guid guidKey, [In] ref Guid guidValue);
        [PreserveSig] int SetString([In] ref Guid guidKey, [MarshalAs(UnmanagedType.LPWStr)] string wszValue);
        [PreserveSig] int SetBlob([In] ref Guid guidKey, IntPtr pBuf, uint cbBufSize);
        [PreserveSig] int SetUnknown([In] ref Guid guidKey, [MarshalAs(UnmanagedType.IUnknown)] object pUnknown);
        [PreserveSig] int LockStore();
        [PreserveSig] int UnlockStore();
        [PreserveSig] int GetCount(out uint pcItems);
        [PreserveSig] int GetItemByIndex(uint unIndex, out Guid pguidKey, IntPtr pValue);
        [PreserveSig] int CopyAllItems(IMFAttributes pDest);
        [PreserveSig] int GetSampleFlags(out uint pdwSampleFlags);
        [PreserveSig] int SetSampleFlags(uint dwSampleFlags);
        [PreserveSig] int GetSampleTime(out long phnsSampleTime);
        [PreserveSig] int SetSampleTime(long hnsSampleTime);
        [PreserveSig] int GetSampleDuration(out long phnsSampleDuration);
        [PreserveSig] int SetSampleDuration(long hnsSampleDuration);
        [PreserveSig] int GetBufferCount(out uint pdwBufferCount);
        [PreserveSig] int GetBufferByIndex(uint dwIndex, out IMFMediaBuffer ppBuffer);
        [PreserveSig] int ConvertToContiguousBuffer(out IMFMediaBuffer ppBuffer);
        [PreserveSig] int AddBuffer(IMFMediaBuffer pBuffer);
        [PreserveSig] int RemoveBufferByIndex(uint dwIndex);
        [PreserveSig] int RemoveAllBuffers();
        [PreserveSig] int GetTotalLength(out uint pcbTotalLength);
        [PreserveSig] int CopyToBuffer(IMFMediaBuffer pBuffer);
    }

    [ComImport]
    [Guid("70ae66f2-c809-4e4f-8915-bdcb406b7993")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMFSourceReader {
        [PreserveSig] int GetStreamSelection(int dwStreamIndex, [MarshalAs(UnmanagedType.Bool)] out bool pfSelected);
        [PreserveSig] int SetStreamSelection(int dwStreamIndex, [MarshalAs(UnmanagedType.Bool)] bool fSelected);
        [PreserveSig] int GetNativeMediaType(int dwStreamIndex, int dwMediaTypeIndex, out IMFAttributes ppMediaType);
        [PreserveSig] int GetCurrentMediaType(int dwStreamIndex, out IMFAttributes ppMediaType);
        [PreserveSig] int SetCurrentMediaType(int dwStreamIndex, IntPtr pdwReserved, IMFAttributes pMediaType);
        [PreserveSig] int SetCurrentPosition([In] ref Guid guidTimeFormat, [In] ref PropVariant varPosition);
        [PreserveSig] int ReadSample(int dwStreamIndex, int dwControlFlags, out int pdwActualStreamIndex, out int pdwStreamFlags, out long pllTimestamp, out IMFSample ppSample);
        [PreserveSig] int Flush(int dwStreamIndex);
        [PreserveSig] int GetServiceForStream(int dwStreamIndex, [In] ref Guid guidService, [In] ref Guid riid, out IntPtr ppvObject);
        [PreserveSig] int GetPresentationAttribute(int dwStreamIndex, [In] ref Guid guidAttribute, out PropVariant pvarAttribute);
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct MFT_INPUT_STREAM_INFO {
        public long hnsMaxLatency;
        public uint dwFlags;
        public uint cbSize;
        public uint cbMaxLookahead;
        public uint cbAlignment;
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct MFT_OUTPUT_STREAM_INFO {
        public uint dwFlags;
        public uint cbSize;
        public uint cbAlignment;
    }

    [StructLayout(LayoutKind.Sequential)]
    internal struct MFT_OUTPUT_DATA_BUFFER {
        public uint dwStreamID;
        public IntPtr pSample;
        public uint dwStatus;
        public IntPtr pEvents;
    }

    [ComImport]
    [Guid("bf94c121-5b05-4e6f-8000-ba598961414d")]
    [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMFTransform {
        [PreserveSig] int GetStreamLimits(out uint pdwInputMinimum, out uint pdwInputMaximum, out uint pdwOutputMinimum, out uint pdwOutputMaximum);
        [PreserveSig] int GetStreamCount(out uint pcInputStreams, out uint pcOutputStreams);
        [PreserveSig] int GetStreamIDs(uint dwInputIDArraySize, IntPtr pdwInputIDs, uint dwOutputIDArraySize, IntPtr pdwOutputIDs);
        [PreserveSig] int GetInputStreamInfo(uint dwInputStreamID, out MFT_INPUT_STREAM_INFO pStreamInfo);
        [PreserveSig] int GetOutputStreamInfo(uint dwOutputStreamID, out MFT_OUTPUT_STREAM_INFO pStreamInfo);
        [PreserveSig] int GetAttributes(out IMFAttributes pAttributes);
        [PreserveSig] int GetInputStreamAttributes(uint dwInputStreamID, out IMFAttributes pAttributes);
        [PreserveSig] int GetOutputStreamAttributes(uint dwOutputStreamID, out IMFAttributes pAttributes);
        [PreserveSig] int DeleteInputStream(uint dwStreamID);
        [PreserveSig] int AddInputStreams(uint cStreams, IntPtr adwStreamIDs);
        [PreserveSig] int GetInputAvailableType(uint dwInputStreamID, uint dwTypeIndex, out IMFAttributes ppType);
        [PreserveSig] int GetOutputAvailableType(uint dwOutputStreamID, uint dwTypeIndex, out IMFAttributes ppType);
        [PreserveSig] int SetInputType(uint dwInputStreamID, IMFAttributes pType, uint dwFlags);
        [PreserveSig] int SetOutputType(uint dwOutputStreamID, IMFAttributes pType, uint dwFlags);
        [PreserveSig] int GetInputCurrentType(uint dwInputStreamID, out IMFAttributes ppType);
        [PreserveSig] int GetOutputCurrentType(uint dwOutputStreamID, out IMFAttributes ppType);
        [PreserveSig] int GetInputStatus(uint dwInputStreamID, out uint pdwFlags);
        [PreserveSig] int GetOutputStatus(out uint pdwFlags);
        [PreserveSig] int SetOutputBounds(long hnsLowerBound, long hnsUpperBound);
        [PreserveSig] int ProcessEvent(uint dwInputStreamID, IntPtr pEvent);
        [PreserveSig] int ProcessMessage(uint eMessage, IntPtr ulParam);
        [PreserveSig] int ProcessInput(uint dwInputStreamID, IMFSample pSample, uint dwFlags);
        [PreserveSig] int ProcessOutput(uint dwFlags, uint cOutputBufferCount, IntPtr pOutputSamples, out uint pdwStatus);
    }

    internal static class Win32MediaNative {
        public const uint MF_SDK_VERSION = 0x00020070;

        [DllImport("ole32.dll")]
        public static extern int CoInitializeEx(IntPtr pvReserved, uint dwCoInit);

        [DllImport("ole32.dll")]
        public static extern int PropVariantClear(ref PropVariant pvar);

        [DllImport("mfplat.dll")]
        public static extern int MFStartup(uint version, uint dwFlags);

        [DllImport("mfplat.dll")]
        public static extern int MFShutdown();

        [DllImport("mfplat.dll")]
        public static extern int MFCreateMediaType(out IMFAttributes ppMFType);

        [DllImport("mfplat.dll")]
        public static extern int MFCreateSample(out IMFSample ppIMFSample);

        [DllImport("mfplat.dll")]
        public static extern int MFCreateMemoryBuffer(uint cbMaxLength, out IMFMediaBuffer ppBuffer);

        [DllImport("mfreadwrite.dll", CharSet = CharSet.Unicode)]
        public static extern int MFCreateSourceReaderFromURL([MarshalAs(UnmanagedType.LPWStr)] string pwszURL, IntPtr pAttributes, out IMFSourceReader ppSourceReader);

        [DllImport("winmm.dll")]
        public static extern uint waveOutOpen(out IntPtr phwo, uint uDeviceID, ref WAVEFORMATEX pwfx, IntPtr dwCallback, IntPtr dwInstance, uint fdwOpen);

        [DllImport("winmm.dll")]
        public static extern uint waveOutPrepareHeader(IntPtr hwo, IntPtr pwh, uint cbwh);

        [DllImport("winmm.dll")]
        public static extern uint waveOutWrite(IntPtr hwo, IntPtr pwh, uint cbwh);

        [DllImport("winmm.dll")]
        public static extern uint waveOutPause(IntPtr hwo);

        [DllImport("winmm.dll")]
        public static extern uint waveOutRestart(IntPtr hwo);

        [DllImport("winmm.dll")]
        public static extern uint waveOutReset(IntPtr hwo);

        [DllImport("winmm.dll")]
        public static extern uint waveOutUnprepareHeader(IntPtr hwo, IntPtr pwh, uint cbwh);

        [DllImport("winmm.dll")]
        public static extern uint waveOutClose(IntPtr hwo);
    }

    internal sealed class MediaFoundationThreadScope : IDisposable {
        private bool _mfStarted;
        private bool _disposed;

        public bool IsInitialized { get { return _mfStarted; } }

        public MediaFoundationThreadScope() {
            if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) {
                return;
            }
            Win32MediaNative.CoInitializeEx(IntPtr.Zero, 0);
            int mfHr = Win32MediaNative.MFStartup(Win32MediaNative.MF_SDK_VERSION, 0);
            _mfStarted = (mfHr >= 0);
        }

        public void Dispose() {
            if (_disposed) {
                return;
            }
            _disposed = true;
            if (_mfStarted) {
                Win32MediaNative.MFShutdown();
                _mfStarted = false;
            }
        }
    }

    internal sealed class WindowsMediaFoundationDecoder : IAudioDecoder {
        private static readonly Guid MF_MT_MAJOR_TYPE = new Guid("48eba18e-f8c9-4687-bf11-0a74c9f96a8f");
        private static readonly Guid MF_MT_SUBTYPE = new Guid("f7e34c9a-42e8-4714-b74b-cb29d72c35e5");
        private static readonly Guid MFMediaType_Audio = new Guid("73647561-0000-0010-8000-00aa00389b71");
        private static readonly Guid MFAudioFormat_Float = new Guid("00000003-0000-0010-8000-00aa00389b71");
        private static readonly Guid MFAudioFormat_PCM = new Guid("00000001-0000-0010-8000-00aa00389b71");
        private static readonly Guid MF_MT_AUDIO_NUM_CHANNELS = new Guid("37e48bf5-645e-4c5b-89de-ada9e29b696a");
        private static readonly Guid MF_MT_AUDIO_SAMPLES_PER_SECOND = new Guid("5faeeae7-0290-4c31-9e8a-c534f68d9dba");
        private static readonly Guid MF_MT_AUDIO_BITS_PER_SAMPLE = new Guid("f2deb57f-40fa-4764-aa33-ed4f2d1ff669");
        private static readonly Guid MF_PD_DURATION = new Guid("6c990d33-bb8e-477a-8598-0d5d96fcd88a");

        private const int MF_SOURCE_READER_ALL_STREAMS = unchecked((int)0xFFFFFFFE);
        private const int MF_SOURCE_READER_FIRST_AUDIO_STREAM = unchecked((int)0xFFFFFFFD);
        private const int MF_SOURCE_READER_MEDIASOURCE = unchecked((int)0xFFFFFFFF);
        private const int MF_SOURCE_READERF_ENDOFSTREAM = 0x00000002;
        private const int MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED = 0x00000020;

        private IMFSourceReader _reader;
        private int _sourceChannels = 2;
        private int _sourceSampleRate = 44100;
        private int _outputChannels = 2;
        private int _outputSampleRate = 44100;
        private int _requestedTargetSampleRate;
        private int _requestedTargetChannels;
        private bool _sourceIsFloat = true;
        private int _sourceBitsPerSample = 32;
        private int _durationMs;
        private bool _endOfStream;
        private float[] _pendingFloat = new float[0];
        private int _pendingFloatOffset;
        private int _pendingFloatCount;

        public int SampleRate { get { return _outputSampleRate; } }
        public int Channels { get { return _outputChannels; } }
        public int DurationMs { get { return _durationMs; } }
        public bool EndOfStream { get { return _endOfStream; } }

        public bool Open(string pathOrUrl, int targetSampleRate, int targetChannels, out string errorMsg) {
            errorMsg = string.Empty;
            Close();

            bool isRemoteUrl = !string.IsNullOrEmpty(pathOrUrl) &&
                (pathOrUrl.StartsWith("http://", StringComparison.OrdinalIgnoreCase) ||
                 pathOrUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase));

            if (string.IsNullOrEmpty(pathOrUrl) || (!isRemoteUrl && !File.Exists(pathOrUrl))) {
                errorMsg = "Audio file not found.";
                return false;
            }

            _requestedTargetSampleRate = Math.Max(0, targetSampleRate);
            _requestedTargetChannels = Math.Max(0, targetChannels);

            IMFSourceReader reader = null;
            try {
                int hr = Win32MediaNative.MFCreateSourceReaderFromURL(pathOrUrl, IntPtr.Zero, out reader);
                if (hr < 0 || reader == null) {
                    errorMsg = string.Format("MFCreateSourceReaderFromURL failed (0x{0:X8}).", hr);
                    return false;
                }

                reader.SetStreamSelection(MF_SOURCE_READER_ALL_STREAMS, false);
                hr = reader.SetStreamSelection(MF_SOURCE_READER_FIRST_AUDIO_STREAM, true);
                if (hr < 0) {
                    errorMsg = string.Format("No audio stream found (0x{0:X8}).", hr);
                    return false;
                }

                if (!ConfigureReaderOutputType(
                    reader,
                    (uint)_requestedTargetSampleRate,
                    (uint)_requestedTargetChannels,
                    _requestedTargetSampleRate > 0,
                    out _sourceChannels,
                    out _sourceSampleRate,
                    out _sourceIsFloat,
                    out _sourceBitsPerSample,
                    out errorMsg
                )) {
                    return false;
                }

                _outputChannels = (_requestedTargetChannels > 0)
                    ? Math.Clamp(_requestedTargetChannels, 1, 2)
                    : ((_sourceChannels == 1) ? 1 : 2);
                _outputSampleRate = (_requestedTargetSampleRate > 0) ? _requestedTargetSampleRate : _sourceSampleRate;

                int durationMs = 0;
                PropVariant durVar = new PropVariant();
                Guid durationKey = MF_PD_DURATION;
                int durHr = reader.GetPresentationAttribute(MF_SOURCE_READER_MEDIASOURCE, ref durationKey, out durVar);
                if (durHr >= 0) {
                    if (durVar.vt == 21) {
                        durationMs = (int)(durVar.uhVal / 10000UL);
                    } else if (durVar.vt == 20 && durVar.hVal > 0) {
                        durationMs = (int)(durVar.hVal / 10000L);
                    }
                }
                Win32MediaNative.PropVariantClear(ref durVar);

                _reader = reader;
                reader = null;
                _durationMs = durationMs;
                _pendingFloatOffset = 0;
                _pendingFloatCount = 0;
                _endOfStream = false;
                return true;
            } catch (Exception ex) {
                errorMsg = ex.Message;
                Close();
                return false;
            } finally {
                if (reader != null) Marshal.ReleaseComObject(reader);
            }
        }

        public bool TryReconfigureSampleRate(int sampleRate, out string errorMsg) {
            errorMsg = string.Empty;
            if (_reader == null || sampleRate <= 0) {
                errorMsg = "Decoder is not open.";
                return false;
            }

            if (!ConfigureReaderOutputType(
                _reader,
                (uint)sampleRate,
                (uint)_requestedTargetChannels,
                false,
                out _sourceChannels,
                out _sourceSampleRate,
                out _sourceIsFloat,
                out _sourceBitsPerSample,
                out errorMsg
            )) {
                return false;
            }

            _outputChannels = (_requestedTargetChannels > 0)
                ? Math.Clamp(_requestedTargetChannels, 1, 2)
                : ((_sourceChannels == 1) ? 1 : 2);
            _outputSampleRate = _sourceSampleRate;
            _pendingFloatOffset = 0;
            _pendingFloatCount = 0;
            return true;
        }

        private static bool ConfigureReaderOutputType(
            IMFSourceReader reader,
            uint requestedSampleRate,
            uint requestedChannels,
            bool allowFallbackToNativeRate,
            out int sourceChannels,
            out int sampleRate,
            out bool isFloat,
            out int bitsPerSample,
            out string errorMsg
        ) {
            sourceChannels = 2;
            sampleRate = 44100;
            isFloat = true;
            bitsPerSample = 32;
            errorMsg = string.Empty;

            bool configured = false;
            int lastHr = 0;

            Guid[] subTypes = new Guid[] { MFAudioFormat_Float, MFAudioFormat_PCM };
            for (int attempt = 0; attempt < subTypes.Length; attempt++) {
                IMFAttributes targetType = null;
                try {
                    int hr = Win32MediaNative.MFCreateMediaType(out targetType);
                    if (hr < 0 || targetType == null) {
                        errorMsg = string.Format("MFCreateMediaType failed (0x{0:X8}).", hr);
                        return false;
                    }

                    Guid majorType = MFMediaType_Audio;
                    Guid subType = subTypes[attempt];
                    targetType.SetGUID(MF_MT_MAJOR_TYPE, ref majorType);
                    targetType.SetGUID(MF_MT_SUBTYPE, ref subType);
                    if (requestedSampleRate > 0) {
                        targetType.SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, requestedSampleRate);
                    }
                    if (requestedChannels > 0) {
                        targetType.SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, requestedChannels);
                    }

                    lastHr = reader.SetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO_STREAM, IntPtr.Zero, targetType);
                    if (lastHr >= 0) {
                        configured = true;
                        break;
                    }
                } finally {
                    if (targetType != null) Marshal.ReleaseComObject(targetType);
                }
            }

            if (!configured && allowFallbackToNativeRate && requestedSampleRate > 0) {
                return ConfigureReaderOutputType(
                    reader,
                    0u,
                    requestedChannels,
                    false,
                    out sourceChannels,
                    out sampleRate,
                    out isFloat,
                    out bitsPerSample,
                    out errorMsg
                );
            }

            if (!configured) {
                errorMsg = string.Format("SetCurrentMediaType(Float/PCM) failed (0x{0:X8}).", lastHr);
                return false;
            }

            IMFAttributes actualType = null;
            try {
                int hr = reader.GetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO_STREAM, out actualType);
                if (hr < 0 || actualType == null) {
                    errorMsg = string.Format("GetCurrentMediaType failed (0x{0:X8}).", hr);
                    return false;
                }

                Guid actualSubType = MFAudioFormat_Float;
                if (actualType.GetGUID(MF_MT_SUBTYPE, out actualSubType) >= 0) {
                    isFloat = (actualSubType == MFAudioFormat_Float);
                }

                uint ch = 2;
                uint sr = 44100;
                uint bps = isFloat ? 32u : 16u;
                actualType.GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, out ch);
                actualType.GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, out sr);
                actualType.GetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, out bps);

                sourceChannels = Math.Max(1, (int)ch);
                sampleRate = Math.Max(8000, (int)sr);
                bitsPerSample = (bps == 8 || bps == 16 || bps == 24 || bps == 32) ? (int)bps : (isFloat ? 32 : 16);
                return true;
            } finally {
                if (actualType != null) Marshal.ReleaseComObject(actualType);
            }
        }

        public bool Seek(int targetMs) {
            if (_reader == null) {
                return false;
            }

            int clampedMs = (_durationMs > 0) ? Math.Clamp(targetMs, 0, _durationMs) : Math.Max(0, targetMs);
            _reader.Flush(MF_SOURCE_READER_FIRST_AUDIO_STREAM);
            Guid guidNull = Guid.Empty;
            PropVariant posVar = new PropVariant {
                vt = 20,
                hVal = (long)clampedMs * 10000L
            };
            int hr = _reader.SetCurrentPosition(ref guidNull, ref posVar);
            if (hr < 0) {
                return false;
            }

            _pendingFloatOffset = 0;
            _pendingFloatCount = 0;
            _endOfStream = false;
            return true;
        }

        public int ReadFloatFrames(float[] destination, int frameCount) {
            if (destination == null || frameCount <= 0) {
                return 0;
            }

            int neededSamples = frameCount * _outputChannels;
            if (destination.Length < neededSamples) {
                neededSamples = (destination.Length / _outputChannels) * _outputChannels;
            }

            int gatheredSamples = 0;

            while (gatheredSamples < neededSamples) {
                int availablePending = _pendingFloatCount - _pendingFloatOffset;
                if (availablePending > 0) {
                    int toCopy = Math.Min(availablePending, neededSamples - gatheredSamples);
                    Array.Copy(_pendingFloat, _pendingFloatOffset, destination, gatheredSamples, toCopy);
                    _pendingFloatOffset += toCopy;
                    gatheredSamples += toCopy;
                    continue;
                }

                if (_endOfStream || _reader == null) {
                    break;
                }

                int actualStreamIdx;
                int streamFlags;
                long timestamp;
                IMFSample sample;
                int hr = _reader.ReadSample(
                    MF_SOURCE_READER_FIRST_AUDIO_STREAM,
                    0,
                    out actualStreamIdx,
                    out streamFlags,
                    out timestamp,
                    out sample
                );

                if (hr < 0) {
                    _endOfStream = true;
                    break;
                }

                if ((streamFlags & MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED) != 0 && _reader != null) {
                    IMFAttributes changedType = null;
                    try {
                        if (_reader.GetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO_STREAM, out changedType) >= 0 && changedType != null) {
                            Guid actualSubType = MFAudioFormat_Float;
                            if (changedType.GetGUID(MF_MT_SUBTYPE, out actualSubType) >= 0) {
                                _sourceIsFloat = (actualSubType == MFAudioFormat_Float);
                            }
                            uint ch = (uint)_sourceChannels;
                            uint sr = (uint)_sourceSampleRate;
                            uint bps = (uint)_sourceBitsPerSample;
                            changedType.GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, out ch);
                            changedType.GetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, out sr);
                            changedType.GetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, out bps);
                            _sourceChannels = Math.Max(1, (int)ch);
                            _sourceSampleRate = Math.Max(8000, (int)sr);
                            _sourceBitsPerSample = (bps == 8 || bps == 16 || bps == 24 || bps == 32) ? (int)bps : (_sourceIsFloat ? 32 : 16);
                        }
                    } finally {
                        if (changedType != null) Marshal.ReleaseComObject(changedType);
                    }
                }

                if ((streamFlags & MF_SOURCE_READERF_ENDOFSTREAM) != 0) {
                    _endOfStream = true;
                }

                if (sample == null) {
                    if (_endOfStream) {
                        break;
                    }
                    continue;
                }

                IMFMediaBuffer mediaBuf = null;
                try {
                    hr = sample.ConvertToContiguousBuffer(out mediaBuf);
                    if (hr >= 0 && mediaBuf != null) {
                        IntPtr dataPtr;
                        uint maxLen;
                        uint curLen;
                        int bytesPerSample = _sourceIsFloat ? 4 : Math.Max(1, _sourceBitsPerSample / 8);
                        if (mediaBuf.Lock(out dataPtr, out maxLen, out curLen) >= 0 && curLen >= (uint)bytesPerSample) {
                            try {
                                float[] rawFloats = DecodeLockedBufferToFloats(dataPtr, curLen, _sourceIsFloat, _sourceBitsPerSample);
                                int srcFrames = rawFloats.Length / _sourceChannels;
                                if (srcFrames > 0) {
                                    float[] normalized = NormalizeChannels(rawFloats, srcFrames, _sourceChannels, _outputChannels);
                                    if (_sourceSampleRate != _outputSampleRate) {
                                        normalized = ResampleLinear(normalized, srcFrames, _outputChannels, _sourceSampleRate, _outputSampleRate);
                                    }

                                    if (_pendingFloat.Length < normalized.Length) {
                                        _pendingFloat = new float[normalized.Length];
                                    }
                                    Array.Copy(normalized, 0, _pendingFloat, 0, normalized.Length);
                                    _pendingFloatOffset = 0;
                                    _pendingFloatCount = normalized.Length;
                                }
                            } finally {
                                mediaBuf.Unlock();
                            }
                        }
                    }
                } finally {
                    if (mediaBuf != null) Marshal.ReleaseComObject(mediaBuf);
                    Marshal.ReleaseComObject(sample);
                }
            }

            return gatheredSamples / _outputChannels;
        }

        private static float[] NormalizeChannels(float[] rawFloats, int frames, int sourceChannels, int outputChannels) {
            int normalizedCount = frames * outputChannels;
            float[] result = new float[normalizedCount];

            if (sourceChannels == outputChannels) {
                Array.Copy(rawFloats, 0, result, 0, normalizedCount);
            } else if (sourceChannels == 1 && outputChannels == 2) {
                for (int f = 0; f < frames; f++) {
                    float mono = rawFloats[f];
                    result[f * 2] = mono;
                    result[(f * 2) + 1] = mono;
                }
            } else if (outputChannels == 1) {
                for (int f = 0; f < frames; f++) {
                    float left;
                    float right;
                    DownmixFrameToStereo(rawFloats, f * sourceChannels, sourceChannels, out left, out right);
                    result[f] = (left + right) * 0.5f;
                }
            } else {
                for (int f = 0; f < frames; f++) {
                    float left;
                    float right;
                    DownmixFrameToStereo(rawFloats, f * sourceChannels, sourceChannels, out left, out right);
                    result[f * 2] = left;
                    result[(f * 2) + 1] = right;
                }
            }

            return result;
        }

        private static float[] ResampleLinear(float[] src, int srcFrames, int channels, int srcRate, int dstRate) {
            int dstFrames = Math.Max(1, (int)Math.Round(srcFrames * ((double)dstRate / srcRate)));
            float[] dst = new float[dstFrames * channels];
            for (int f = 0; f < dstFrames; f++) {
                double srcPos = ((double)f * srcRate) / dstRate;
                int i0 = Math.Min(srcFrames - 1, (int)Math.Floor(srcPos));
                int i1 = Math.Min(srcFrames - 1, i0 + 1);
                float frac = (float)(srcPos - i0);
                for (int c = 0; c < channels; c++) {
                    float s0 = src[(i0 * channels) + c];
                    float s1 = src[(i1 * channels) + c];
                    dst[(f * channels) + c] = s0 + ((s1 - s0) * frac);
                }
            }
            return dst;
        }

        private static float[] DecodeLockedBufferToFloats(IntPtr dataPtr, uint curLen, bool isFloat, int bitsPerSample) {
            if (isFloat) {
                int floatCount = (int)(curLen / 4);
                float[] rawFloats = new float[floatCount];
                Marshal.Copy(dataPtr, rawFloats, 0, floatCount);
                return rawFloats;
            }

            byte[] rawBytes = new byte[curLen];
            Marshal.Copy(dataPtr, rawBytes, 0, (int)curLen);
            int bytesPerSample = Math.Max(1, bitsPerSample / 8);
            int sampleCount = (int)(curLen / bytesPerSample);
            float[] floats = new float[sampleCount];

            if (bitsPerSample == 16) {
                for (int i = 0; i < sampleCount; i++) {
                    int b = i * 2;
                    short s = (short)(rawBytes[b] | (rawBytes[b + 1] << 8));
                    floats[i] = s / 32768.0f;
                }
            } else if (bitsPerSample == 24) {
                for (int i = 0; i < sampleCount; i++) {
                    int b = i * 3;
                    int s = rawBytes[b] | (rawBytes[b + 1] << 8) | (((sbyte)rawBytes[b + 2]) << 16);
                    floats[i] = s / 8388608.0f;
                }
            } else if (bitsPerSample == 32) {
                for (int i = 0; i < sampleCount; i++) {
                    int b = i * 4;
                    int s = rawBytes[b] | (rawBytes[b + 1] << 8) | (rawBytes[b + 2] << 16) | (rawBytes[b + 3] << 24);
                    floats[i] = (float)(s / 2147483648.0);
                }
            } else {
                for (int i = 0; i < sampleCount; i++) {
                    floats[i] = (rawBytes[i] - 128) / 128.0f;
                }
            }

            return floats;
        }

        private static void DownmixFrameToStereo(float[] rawFloats, int srcBase, int sourceChannels, out float left, out float right) {
            const float InvSqrt2 = 0.70710678f;

            if (sourceChannels == 2) {
                left = rawFloats[srcBase];
                right = rawFloats[srcBase + 1];
            } else if (sourceChannels == 3) {
                // FL, FR, FC
                float fc = rawFloats[srcBase + 2] * InvSqrt2;
                left = (rawFloats[srcBase] + fc) * InvSqrt2;
                right = (rawFloats[srcBase + 1] + fc) * InvSqrt2;
            } else if (sourceChannels == 4) {
                // FL, FR, BL, BR
                left = (rawFloats[srcBase] + (rawFloats[srcBase + 2] * InvSqrt2)) * InvSqrt2;
                right = (rawFloats[srcBase + 1] + (rawFloats[srcBase + 3] * InvSqrt2)) * InvSqrt2;
            } else if (sourceChannels == 5) {
                // FL, FR, FC, BL, BR
                float fc = rawFloats[srcBase + 2] * InvSqrt2;
                left = (rawFloats[srcBase] + fc + (rawFloats[srcBase + 3] * InvSqrt2)) * 0.58f;
                right = (rawFloats[srcBase + 1] + fc + (rawFloats[srcBase + 4] * InvSqrt2)) * 0.58f;
            } else {
                // 5.1 (FL, FR, FC, LFE, BL, BR) + OPTIONAL 7.1 (SL, SR)
                float fc = rawFloats[srcBase + 2] * InvSqrt2;
                float lSur = rawFloats[srcBase + 4] * InvSqrt2;
                float rSur = (sourceChannels >= 6) ? (rawFloats[srcBase + 5] * InvSqrt2) : 0.0f;
                if (sourceChannels >= 8) {
                    lSur += rawFloats[srcBase + 6] * 0.5f;
                    rSur += rawFloats[srcBase + 7] * 0.5f;
                }
                left = (rawFloats[srcBase] + fc + lSur) * 0.58f;
                right = (rawFloats[srcBase + 1] + fc + rSur) * 0.58f;
            }
        }

        public void Close() {
            if (_reader != null) {
                Marshal.ReleaseComObject(_reader);
                _reader = null;
            }
            _pendingFloatOffset = 0;
            _pendingFloatCount = 0;
            _endOfStream = false;
            _durationMs = 0;
        }

        public void Dispose() {
            Close();
        }
    }

    internal sealed class WinMMWaveOutOutput : IAudioOutput {
        private const uint WAVE_MAPPER = unchecked((uint)-1);
        private const uint CALLBACK_EVENT = 0x00050000;
        private const uint WHDR_DONE = 0x00000001;
        private const int BufferCount = 6;

        private sealed class WaveBufferSlot {
            public byte[] PcmData;
            public GCHandle PcmPin;
            public IntPtr HdrPtr;
            public bool Prepared;
            public bool InFlight;
            public int FramesInBuffer;
        }

        private readonly AutoResetEvent _waveEvent = new AutoResetEvent(false);
        private IntPtr _hWaveOut = IntPtr.Zero;
        private WaveBufferSlot[] _slots;
        private int _sampleRate = 44100;
        private int _channels = 2;
        private int _framesPerBuffer = 735;
        private bool _disposed;

        public WaitHandle WaitEvent { get { return _waveEvent; } }
        public bool IsOpen { get { return _hWaveOut != IntPtr.Zero; } }
        public bool IsBlockingWrite { get { return false; } }
        public int SampleRate { get { return _sampleRate; } }
        public int Channels { get { return _channels; } }
        public int FramesPerBuffer { get { return _framesPerBuffer; } }

        public bool HasFreeSlot {
            get {
                if (_slots == null || _hWaveOut == IntPtr.Zero) {
                    return false;
                }
                for (int i = 0; i < _slots.Length; i++) {
                    if (!_slots[i].InFlight) {
                        return true;
                    }
                }
                return false;
            }
        }

        public bool HasInFlightBuffers {
            get {
                if (_slots == null || _hWaveOut == IntPtr.Zero) {
                    return false;
                }
                for (int i = 0; i < _slots.Length; i++) {
                    if (_slots[i].InFlight) {
                        return true;
                    }
                }
                return false;
            }
        }

        public bool Open(int sampleRate, int channels, int framesPerBuffer, out string errorMsg) {
            errorMsg = string.Empty;
            Close();

            _sampleRate = Math.Max(8000, sampleRate);
            _channels = Math.Clamp(channels, 1, 2);
            _framesPerBuffer = Math.Max(256, framesPerBuffer);

            WAVEFORMATEX wfx = new WAVEFORMATEX {
                wFormatTag = 1,
                nChannels = (ushort)_channels,
                nSamplesPerSec = (uint)_sampleRate,
                wBitsPerSample = 16,
                nBlockAlign = (ushort)(_channels * 2),
                nAvgBytesPerSec = (uint)(_sampleRate * _channels * 2),
                cbSize = 0
            };

            IntPtr hWave = IntPtr.Zero;
            uint mmRes = Win32MediaNative.waveOutOpen(
                out hWave,
                WAVE_MAPPER,
                ref wfx,
                _waveEvent.SafeWaitHandle.DangerousGetHandle(),
                IntPtr.Zero,
                CALLBACK_EVENT
            );

            if (mmRes != 0 || hWave == IntPtr.Zero) {
                errorMsg = string.Format("waveOutOpen failed (error {0}).", mmRes);
                return false;
            }

            _hWaveOut = hWave;
            AllocateWaveSlots();
            return true;
        }

        private void AllocateWaveSlots() {
            int bytesPerSlot = _framesPerBuffer * _channels * 2;
            int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
            _slots = new WaveBufferSlot[BufferCount];

            for (int i = 0; i < BufferCount; i++) {
                byte[] pcm = new byte[bytesPerSlot];
                GCHandle pin = GCHandle.Alloc(pcm, GCHandleType.Pinned);
                IntPtr hdrPtr = Marshal.AllocHGlobal(hdrSize);
                WAVEHDR hdr = new WAVEHDR {
                    lpData = pin.AddrOfPinnedObject(),
                    dwBufferLength = (uint)bytesPerSlot,
                    dwFlags = WHDR_DONE
                };
                Marshal.StructureToPtr(hdr, hdrPtr, false);

                _slots[i] = new WaveBufferSlot {
                    PcmData = pcm,
                    PcmPin = pin,
                    HdrPtr = hdrPtr,
                    Prepared = false,
                    InFlight = false,
                    FramesInBuffer = 0
                };
            }
        }

        private void ReleaseWaveSlots() {
            if (_slots == null) {
                return;
            }

            int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
            for (int i = 0; i < _slots.Length; i++) {
                WaveBufferSlot slot = _slots[i];
                if (slot == null) {
                    continue;
                }
                if (slot.Prepared && _hWaveOut != IntPtr.Zero) {
                    Win32MediaNative.waveOutUnprepareHeader(_hWaveOut, slot.HdrPtr, (uint)hdrSize);
                    slot.Prepared = false;
                }
                if (slot.HdrPtr != IntPtr.Zero) {
                    Marshal.FreeHGlobal(slot.HdrPtr);
                    slot.HdrPtr = IntPtr.Zero;
                }
                if (slot.PcmPin.IsAllocated) {
                    slot.PcmPin.Free();
                }
            }
            _slots = null;
        }

        public bool Pause() {
            if (_hWaveOut == IntPtr.Zero) {
                return false;
            }
            return Win32MediaNative.waveOutPause(_hWaveOut) == 0;
        }

        public bool Resume() {
            if (_hWaveOut == IntPtr.Zero) {
                return false;
            }
            return Win32MediaNative.waveOutRestart(_hWaveOut) == 0;
        }

        public void Reset() {
            if (_hWaveOut == IntPtr.Zero) {
                return;
            }
            Win32MediaNative.waveOutReset(_hWaveOut);
            int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
            if (_slots != null) {
                for (int i = 0; i < _slots.Length; i++) {
                    WaveBufferSlot slot = _slots[i];
                    if (slot.Prepared) {
                        Win32MediaNative.waveOutUnprepareHeader(_hWaveOut, slot.HdrPtr, (uint)hdrSize);
                        slot.Prepared = false;
                    }
                    slot.InFlight = false;
                    slot.FramesInBuffer = 0;
                }
            }
        }

        public int ReclaimCompletedFrames(out int completedBlocks) {
            completedBlocks = 0;
            if (_slots == null || _hWaveOut == IntPtr.Zero) {
                return 0;
            }

            int flagsOffset = (int)Marshal.OffsetOf(typeof(WAVEHDR), "dwFlags");
            int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
            int completedFrames = 0;

            for (int i = 0; i < _slots.Length; i++) {
                WaveBufferSlot slot = _slots[i];
                if (!slot.InFlight) {
                    continue;
                }
                uint flags = (uint)Marshal.ReadInt32(slot.HdrPtr, flagsOffset);
                if ((flags & WHDR_DONE) == 0) {
                    continue;
                }
                if (slot.Prepared) {
                    Win32MediaNative.waveOutUnprepareHeader(_hWaveOut, slot.HdrPtr, (uint)hdrSize);
                    slot.Prepared = false;
                }
                slot.InFlight = false;
                completedFrames += slot.FramesInBuffer;
                slot.FramesInBuffer = 0;
                completedBlocks++;
            }

            return completedFrames;
        }

        public bool WriteBlock(float[] interleavedFloats, int frameCount) {
            if (_slots == null || _hWaveOut == IntPtr.Zero || interleavedFloats == null || frameCount <= 0) {
                return false;
            }

            WaveBufferSlot freeSlot = null;
            for (int i = 0; i < _slots.Length; i++) {
                if (!_slots[i].InFlight) {
                    freeSlot = _slots[i];
                    break;
                }
            }
            if (freeSlot == null) {
                return false;
            }

            int clampedFrames = Math.Min(frameCount, _framesPerBuffer);
            int sampleTotal = clampedFrames * _channels;
            byte[] pcm = freeSlot.PcmData;
            for (int s = 0; s < sampleTotal; s++) {
                float clamped = Math.Clamp(interleavedFloats[s], -1.0f, 1.0f);
                short pcmVal = (short)Math.Round(clamped * 32767.0f);
                int byteIdx = s * 2;
                pcm[byteIdx] = (byte)(pcmVal & 0xFF);
                pcm[byteIdx + 1] = (byte)((pcmVal >> 8) & 0xFF);
            }

            int byteLen = clampedFrames * _channels * 2;
            int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
            WAVEHDR hdr = new WAVEHDR {
                lpData = freeSlot.PcmPin.AddrOfPinnedObject(),
                dwBufferLength = (uint)byteLen,
                dwFlags = 0
            };
            Marshal.StructureToPtr(hdr, freeSlot.HdrPtr, false);

            uint prep = Win32MediaNative.waveOutPrepareHeader(_hWaveOut, freeSlot.HdrPtr, (uint)hdrSize);
            if (prep != 0) {
                return false;
            }

            freeSlot.Prepared = true;
            freeSlot.InFlight = true;
            freeSlot.FramesInBuffer = clampedFrames;

            uint wr = Win32MediaNative.waveOutWrite(_hWaveOut, freeSlot.HdrPtr, (uint)hdrSize);
            if (wr != 0) {
                Win32MediaNative.waveOutUnprepareHeader(_hWaveOut, freeSlot.HdrPtr, (uint)hdrSize);
                freeSlot.Prepared = false;
                freeSlot.InFlight = false;
                freeSlot.FramesInBuffer = 0;
                return false;
            }

            return true;
        }

        public void Drain() {
            // NON-BLOCKING RING DRAINS VIA RECLAIMCOMPLETEDFRAMES
        }

        public void Close() {
            if (_hWaveOut != IntPtr.Zero) {
                Win32MediaNative.waveOutReset(_hWaveOut);
                ReleaseWaveSlots();
                Win32MediaNative.waveOutClose(_hWaveOut);
                _hWaveOut = IntPtr.Zero;
            } else {
                ReleaseWaveSlots();
            }
        }

        public void Dispose() {
            if (_disposed) {
                return;
            }
            _disposed = true;
            Close();
            _waveEvent.Dispose();
        }
    }

    internal sealed class MediaFoundationAacEncoder : IRadioAudioEncoder {
        private static readonly Guid CLSID_AACMFTEncoder = new Guid("93AF0C51-2275-45d2-A35B-F2BA21CAED00");
        private static readonly Guid MF_MT_MAJOR_TYPE = new Guid("48eba18e-f8c9-4687-bf11-0a74c9f96a8f");
        private static readonly Guid MF_MT_SUBTYPE = new Guid("f7e34c9a-42e8-4714-b74b-cb29d72c35e5");
        private static readonly Guid MFMediaType_Audio = new Guid("73647561-0000-0010-8000-00aa00389b71");
        private static readonly Guid MFAudioFormat_PCM = new Guid("00000001-0000-0010-8000-00aa00389b71");
        private static readonly Guid MFAudioFormat_AAC = new Guid("00001610-0000-0010-8000-00aa00389b71");
        private static readonly Guid MF_MT_AUDIO_NUM_CHANNELS = new Guid("37e48bf5-645e-4c5b-89de-ada9e29b696a");
        private static readonly Guid MF_MT_AUDIO_SAMPLES_PER_SECOND = new Guid("5faeeae7-0290-4c31-9e8a-c534f68d9dba");
        private static readonly Guid MF_MT_AUDIO_AVG_BYTES_PER_SECOND = new Guid("1aab75c8-cfef-451c-ab95-ac034b8e1731");
        private static readonly Guid MF_MT_AUDIO_BLOCK_ALIGNMENT = new Guid("322de230-9eeb-43bd-ab7a-ff412251541d");
        private static readonly Guid MF_MT_AUDIO_BITS_PER_SAMPLE = new Guid("f2deb57f-40fa-4764-aa33-ed4f2d1ff669");
        private static readonly Guid MF_MT_AAC_PAYLOAD_TYPE = new Guid("bfbabe79-7434-4d1c-94f0-72a3b9e17188");
        private static readonly Guid MF_MT_AAC_AUDIO_PROFILE_LEVEL_INDICATION = new Guid("7632f0e6-95ff-4361-af16-0d54f991c5fb");

        private const uint MFT_MESSAGE_NOTIFY_BEGIN_STREAMING = 0x10000000;
        private const uint MFT_MESSAGE_NOTIFY_START_OF_STREAM = 0x10000003;
        private const uint MFT_MESSAGE_COMMAND_FLUSH = 0x00000000;
        private const uint MFT_OUTPUT_STREAM_PROVIDES_SAMPLES = 0x00000100;
        private const int MF_E_TRANSFORM_NEED_MORE_INPUT = unchecked((int)0xC00D6D72);
        private const int MF_E_TRANSFORM_STREAM_CHANGE = unchecked((int)0xC00D6D61);

        private IMFTransform _transform;
        private bool _providesOutputSamples;
        private uint _outputBufferSize = 8192;
        private long _sampleTimeHns;
        private readonly long _frameDurationHns = 232199L; // 1024 SAMPLES @ 44100 HZ
        private bool _disposed;

        public bool Initialize(int bitrateKbps, out string errorMsg) {
            errorMsg = string.Empty;
            Dispose();
            _disposed = false;

            try {
                Type comType = Type.GetTypeFromCLSID(CLSID_AACMFTEncoder);
                if (comType == null) {
                    errorMsg = "Windows AAC Encoder MFT CLSID not found.";
                    return false;
                }

                object instance = Activator.CreateInstance(comType);
                IMFTransform transform = instance as IMFTransform;
                if (transform == null) {
                    if (instance != null && Marshal.IsComObject(instance)) {
                        Marshal.ReleaseComObject(instance);
                    }
                    errorMsg = "Failed to query IMFTransform on Windows AAC Encoder MFT.";
                    return false;
                }

                if (!ConfigureOutputType(transform, bitrateKbps, out errorMsg)) {
                    Marshal.ReleaseComObject(transform);
                    return false;
                }

                if (!ConfigureInputType(transform, out errorMsg)) {
                    Marshal.ReleaseComObject(transform);
                    return false;
                }

                MFT_OUTPUT_STREAM_INFO outInfo;
                int hr = transform.GetOutputStreamInfo(0, out outInfo);
                if (hr >= 0) {
                    _providesOutputSamples = (outInfo.dwFlags & MFT_OUTPUT_STREAM_PROVIDES_SAMPLES) != 0;
                    if (outInfo.cbSize > 0) {
                        _outputBufferSize = Math.Max(4096u, outInfo.cbSize);
                    }
                }

                transform.ProcessMessage(MFT_MESSAGE_NOTIFY_BEGIN_STREAMING, IntPtr.Zero);
                transform.ProcessMessage(MFT_MESSAGE_NOTIFY_START_OF_STREAM, IntPtr.Zero);

                _transform = transform;
                _sampleTimeHns = 0;
                return true;
            } catch (Exception ex) {
                errorMsg = "AAC Encoder initialization failed: " + ex.Message;
                return false;
            }
        }

        private static bool ConfigureOutputType(IMFTransform transform, int bitrateKbps, out string errorMsg) {
            errorMsg = string.Empty;
            int lastHr = unchecked((int)0x80004005);
            uint avgBytesPerSec = (uint)((Math.Clamp(bitrateKbps, 96, 192) * 1000) / 8);

            // TRY ADTS PAYLOAD TYPE FIRST (1), THEN FALL BACK TO RAW (0) + MANUAL ADTS HEADER
            uint[] payloadTypes = new uint[] { 1u, 0u };
            for (int i = 0; i < payloadTypes.Length; i++) {
                IMFAttributes outType = null;
                try {
                    int hr = Win32MediaNative.MFCreateMediaType(out outType);
                    if (hr < 0 || outType == null) {
                        errorMsg = string.Format("MFCreateMediaType (AAC out) failed (0x{0:X8}).", hr);
                        return false;
                    }

                    Guid major = MFMediaType_Audio;
                    Guid sub = MFAudioFormat_AAC;
                    outType.SetGUID(MF_MT_MAJOR_TYPE, ref major);
                    outType.SetGUID(MF_MT_SUBTYPE, ref sub);
                    outType.SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16u);
                    outType.SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, 44100u);
                    outType.SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, 2u);
                    outType.SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, avgBytesPerSec);
                    outType.SetUINT32(MF_MT_AAC_PAYLOAD_TYPE, payloadTypes[i]);
                    outType.SetUINT32(MF_MT_AAC_AUDIO_PROFILE_LEVEL_INDICATION, 0x29u);

                    lastHr = transform.SetOutputType(0, outType, 0);
                    if (lastHr >= 0) {
                        return true;
                    }
                } finally {
                    if (outType != null) Marshal.ReleaseComObject(outType);
                }
            }

            errorMsg = string.Format("AAC SetOutputType failed (0x{0:X8}).", lastHr);
            return false;
        }

        private static bool ConfigureInputType(IMFTransform transform, out string errorMsg) {
            errorMsg = string.Empty;
            IMFAttributes inType = null;
            try {
                int hr = Win32MediaNative.MFCreateMediaType(out inType);
                if (hr < 0 || inType == null) {
                    errorMsg = string.Format("MFCreateMediaType (PCM in) failed (0x{0:X8}).", hr);
                    return false;
                }

                Guid major = MFMediaType_Audio;
                Guid sub = MFAudioFormat_PCM;
                inType.SetGUID(MF_MT_MAJOR_TYPE, ref major);
                inType.SetGUID(MF_MT_SUBTYPE, ref sub);
                inType.SetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, 16u);
                inType.SetUINT32(MF_MT_AUDIO_SAMPLES_PER_SECOND, 44100u);
                inType.SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, 2u);
                inType.SetUINT32(MF_MT_AUDIO_BLOCK_ALIGNMENT, 4u);
                inType.SetUINT32(MF_MT_AUDIO_AVG_BYTES_PER_SECOND, 176400u);

                hr = transform.SetInputType(0, inType, 0);
                if (hr < 0) {
                    errorMsg = string.Format("AAC SetInputType failed (0x{0:X8}).", hr);
                    return false;
                }
                return true;
            } finally {
                if (inType != null) Marshal.ReleaseComObject(inType);
            }
        }

        private static byte[] EnsureAdtsFraming(byte[] payload) {
            if (payload == null || payload.Length == 0) {
                return null;
            }
            if (payload.Length >= 7 && payload[0] == 0xFF && (payload[1] & 0xF0) == 0xF0) {
                return payload;
            }

            // PREPEND 7-BYTE ADTS HEADER (MPEG-4, AAC-LC, 44100 HZ [IDX 4], STEREO [CH 2])
            int frameLen = payload.Length + 7;
            byte[] adts = new byte[frameLen];
            int profile = 1; // AAC LC (PROFILE OBJECT TYPE 2 - 1)
            int freqIdx = 4; // 44100 HZ
            int chanCfg = 2; // STEREO

            adts[0] = 0xFF;
            adts[1] = 0xF1; // MPEG-4, NO CRC
            adts[2] = (byte)(((profile & 0x03) << 6) | ((freqIdx & 0x0F) << 2) | ((chanCfg >> 2) & 0x01));
            adts[3] = (byte)(((chanCfg & 0x03) << 6) | ((frameLen >> 11) & 0x03));
            adts[4] = (byte)((frameLen >> 3) & 0xFF);
            adts[5] = (byte)(((frameLen & 0x07) << 5) | 0x1F);
            adts[6] = 0xFC;
            Buffer.BlockCopy(payload, 0, adts, 7, payload.Length);
            return adts;
        }

        public List<byte[]> EncodePcmFrame(byte[] pcmBytes, int byteCount) {
            List<byte[]> outputs = new List<byte[]>();
            if (_disposed || _transform == null || pcmBytes == null || byteCount <= 0) {
                return outputs;
            }

            IMFSample inSample = null;
            IMFMediaBuffer inBuffer = null;
            try {
                if (Win32MediaNative.MFCreateSample(out inSample) < 0 || inSample == null) {
                    return outputs;
                }
                if (Win32MediaNative.MFCreateMemoryBuffer((uint)byteCount, out inBuffer) < 0 || inBuffer == null) {
                    return outputs;
                }

                IntPtr ptr;
                uint maxLen;
                uint curLen;
                if (inBuffer.Lock(out ptr, out maxLen, out curLen) >= 0) {
                    try {
                        Marshal.Copy(pcmBytes, 0, ptr, byteCount);
                    } finally {
                        inBuffer.Unlock();
                    }
                    inBuffer.SetCurrentLength((uint)byteCount);
                }

                inSample.AddBuffer(inBuffer);
                inSample.SetSampleTime(_sampleTimeHns);
                inSample.SetSampleDuration(_frameDurationHns);
                _sampleTimeHns += _frameDurationHns;

                int hrIn = _transform.ProcessInput(0, inSample, 0);
                if (hrIn < 0) {
                    return outputs;
                }

                DrainOutputPackets(outputs);
            } finally {
                if (inBuffer != null) Marshal.ReleaseComObject(inBuffer);
                if (inSample != null) Marshal.ReleaseComObject(inSample);
            }

            return outputs;
        }

        private void DrainOutputPackets(List<byte[]> outputs) {
            int outStructSize = Marshal.SizeOf(typeof(MFT_OUTPUT_DATA_BUFFER));
            IntPtr outBufPtr = Marshal.AllocHGlobal(outStructSize);
            try {
                for (int guard = 0; guard < 16; guard++) {
                    IMFSample allocatedSample = null;
                    IMFMediaBuffer allocatedBuf = null;
                    IntPtr pAllocatedIface = IntPtr.Zero;
                    MFT_OUTPUT_DATA_BUFFER outData = new MFT_OUTPUT_DATA_BUFFER {
                        dwStreamID = 0,
                        dwStatus = 0,
                        pEvents = IntPtr.Zero,
                        pSample = IntPtr.Zero
                    };

                    try {
                        if (!_providesOutputSamples) {
                            if (Win32MediaNative.MFCreateSample(out allocatedSample) < 0 || allocatedSample == null) {
                                break;
                            }
                            if (Win32MediaNative.MFCreateMemoryBuffer(_outputBufferSize, out allocatedBuf) < 0 || allocatedBuf == null) {
                                break;
                            }
                            allocatedSample.AddBuffer(allocatedBuf);
                            pAllocatedIface = Marshal.GetComInterfaceForObject(allocatedSample, typeof(IMFSample));
                            outData.pSample = pAllocatedIface;
                        }

                        Marshal.StructureToPtr(outData, outBufPtr, false);

                        uint status = 0;
                        int hrOut = _transform.ProcessOutput(0, 1, outBufPtr, out status);
                        outData = (MFT_OUTPUT_DATA_BUFFER)Marshal.PtrToStructure(outBufPtr, typeof(MFT_OUTPUT_DATA_BUFFER));

                        if (outData.pEvents != IntPtr.Zero) {
                            Marshal.Release(outData.pEvents);
                            outData.pEvents = IntPtr.Zero;
                        }

                        if (hrOut == MF_E_TRANSFORM_NEED_MORE_INPUT || hrOut == MF_E_TRANSFORM_STREAM_CHANGE) {
                            if (_providesOutputSamples && outData.pSample != IntPtr.Zero) {
                                Marshal.Release(outData.pSample);
                            }
                            break;
                        }
                        if (hrOut < 0) {
                            if (_providesOutputSamples && outData.pSample != IntPtr.Zero) {
                                Marshal.Release(outData.pSample);
                            }
                            break;
                        }

                        IMFSample readSample = allocatedSample;
                        IMFSample mftProvided = null;
                        if (_providesOutputSamples && outData.pSample != IntPtr.Zero) {
                            mftProvided = Marshal.GetObjectForIUnknown(outData.pSample) as IMFSample;
                            readSample = mftProvided;
                        }

                        if (readSample != null) {
                            IMFMediaBuffer outMediaBuf = null;
                            try {
                                if (readSample.ConvertToContiguousBuffer(out outMediaBuf) >= 0 && outMediaBuf != null) {
                                    IntPtr outPtr;
                                    uint outMax;
                                    uint outLen;
                                    if (outMediaBuf.Lock(out outPtr, out outMax, out outLen) >= 0 && outLen > 0) {
                                        try {
                                            byte[] raw = new byte[outLen];
                                            Marshal.Copy(outPtr, raw, 0, (int)outLen);
                                            byte[] framed = EnsureAdtsFraming(raw);
                                            if (framed != null && framed.Length > 0) {
                                                outputs.Add(framed);
                                            }
                                        } finally {
                                            outMediaBuf.Unlock();
                                        }
                                    }
                                }
                            } finally {
                                if (outMediaBuf != null) Marshal.ReleaseComObject(outMediaBuf);
                                if (mftProvided != null) Marshal.ReleaseComObject(mftProvided);
                            }
                        }

                        if (_providesOutputSamples && outData.pSample != IntPtr.Zero) {
                            Marshal.Release(outData.pSample);
                        }
                    } finally {
                        if (pAllocatedIface != IntPtr.Zero) Marshal.Release(pAllocatedIface);
                        if (allocatedBuf != null) Marshal.ReleaseComObject(allocatedBuf);
                        if (allocatedSample != null) Marshal.ReleaseComObject(allocatedSample);
                    }
                }
            } finally {
                Marshal.FreeHGlobal(outBufPtr);
            }
        }

        public void Dispose() {
            _disposed = true;
            if (_transform != null) {
                try {
                    _transform.ProcessMessage(MFT_MESSAGE_COMMAND_FLUSH, IntPtr.Zero);
                } catch {
                    // IGNORE FLUSH ERRORS ON TEARDOWN
                }
                Marshal.ReleaseComObject(_transform);
                _transform = null;
            }
        }
    }
}
