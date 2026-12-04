using namespace System

Set-StrictMode -Version Latest





###############################################################################
#
# MM EQUALIZER ENGINE NATIVE
#
# SCOPED C# NATIVE SUBSYSTEM PROVIDING:
#   1. WINDOWS MEDIA FOUNDATION DECODING, REAL-TIME 10-BAND ISO BIQUAD EQ +
#      PREAMP + SOFT LIMITER, 1024-PT FFT POST-EQ AUDIO ANALYZER, AND
#      60 HZ RING-BUFFERED WINMM WAVEOUT STREAMING.
#   2. 60 FPS DOUBLE-BUFFERED 24-BIT TRUECOLOR ANSI VISUALIZER CANVAS AND
#      PER-CELL RENDERING KERNELS.
#
###############################################################################

If($null -EQ ('PSBoombox.NativeAudioEngine' -AS [Type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;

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

    internal static class NativeImports {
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

        [DllImport("kernel32.dll", SetLastError = true)]
        public static extern IntPtr GetStdHandle(int nStdHandle);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool WriteConsoleW(
            IntPtr hConsoleOutput,
            [In] char[] lpBuffer,
            uint nNumberOfCharsToWrite,
            out uint lpNumberOfCharsWritten,
            IntPtr lpReserved
        );
    }

    public sealed class EqualizerDsp {
        public const int BandCount = 10;
        private const double BandQ = 1.4142135623730951;

        public static readonly double[] CenterFrequencies = new double[] {
            31.25, 62.5, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0
        };

        private readonly object _lock = new object();
        private bool _enabled;
        private double _preampDb;
        private readonly double[] _bandGainsDb = new double[BandCount];

        private int _sampleRate = 44100;
        private int _channels = 2;
        private readonly bool[] _bandActive = new bool[BandCount];
        private readonly double[] _b0 = new double[BandCount];
        private readonly double[] _b1 = new double[BandCount];
        private readonly double[] _b2 = new double[BandCount];
        private readonly double[] _a1 = new double[BandCount];
        private readonly double[] _a2 = new double[BandCount];
        private double[,] _z1 = new double[BandCount, 2];
        private double[,] _z2 = new double[BandCount, 2];

        public void ConfigureFormat(int sampleRate, int channels) {
            lock (_lock) {
                _sampleRate = Math.Max(8000, sampleRate);
                _channels = Math.Clamp(channels, 1, 2);
                _z1 = new double[BandCount, _channels];
                _z2 = new double[BandCount, _channels];
                RecomputeCoefficientsLocked();
            }
        }

        public void ResetStates() {
            lock (_lock) {
                Array.Clear(_z1, 0, _z1.Length);
                Array.Clear(_z2, 0, _z2.Length);
            }
        }

        public void SetParameters(bool enabled, double preampDb, double[] bandGainsDb) {
            lock (_lock) {
                _enabled = enabled;
                _preampDb = Math.Clamp(preampDb, -12.0, 12.0);
                for (int i = 0; i < BandCount; i++) {
                    double val = (bandGainsDb != null && i < bandGainsDb.Length) ? bandGainsDb[i] : 0.0;
                    _bandGainsDb[i] = Math.Clamp(val, -12.0, 12.0);
                }
                RecomputeCoefficientsLocked();
            }
        }

        private void RecomputeCoefficientsLocked() {
            double fs = _sampleRate;
            for (int i = 0; i < BandCount; i++) {
                double gainDb = _bandGainsDb[i];
                double fc = CenterFrequencies[i];
                if (Math.Abs(gainDb) < 0.001 || fc >= fs * 0.48) {
                    _bandActive[i] = false;
                    _b0[i] = 1.0;
                    _b1[i] = 0.0;
                    _b2[i] = 0.0;
                    _a1[i] = 0.0;
                    _a2[i] = 0.0;
                    continue;
                }

                // RBJ AUDIO EQ COOKBOOK PEAKING FILTER
                double a = Math.Pow(10.0, gainDb / 40.0);
                double w0 = (2.0 * Math.PI * fc) / fs;
                double cosW0 = Math.Cos(w0);
                double alpha = Math.Sin(w0) / (2.0 * BandQ);

                double b0 = 1.0 + alpha * a;
                double b1 = -2.0 * cosW0;
                double b2 = 1.0 - alpha * a;
                double a0 = 1.0 + alpha / a;
                double a1 = -2.0 * cosW0;
                double a2 = 1.0 - alpha / a;

                _b0[i] = b0 / a0;
                _b1[i] = b1 / a0;
                _b2[i] = b2 / a0;
                _a1[i] = a1 / a0;
                _a2[i] = a2 / a0;
                _bandActive[i] = true;
            }
        }

        public void ProcessInterleavedFloat(float[] samples, int frameCount, int channels, double volumeLinear, bool muted) {
            float dummyLeft;
            float dummyRight;
            ProcessInterleavedFloat(samples, frameCount, channels, volumeLinear, muted, null, out dummyLeft, out dummyRight);
        }

        public void ProcessInterleavedFloat(
            float[] samples,
            int frameCount,
            int channels,
            double volumeLinear,
            bool muted,
            float[] postEqMonoOut,
            out float leftRms,
            out float rightRms
        ) {
            leftRms = 0.0f;
            rightRms = 0.0f;
            if (samples == null || frameCount <= 0) {
                return;
            }

            bool enabled;
            double preampLinear;
            bool[] activeCopy = new bool[BandCount];
            double[] b0 = new double[BandCount];
            double[] b1 = new double[BandCount];
            double[] b2 = new double[BandCount];
            double[] a1 = new double[BandCount];
            double[] a2 = new double[BandCount];

            lock (_lock) {
                enabled = _enabled;
                preampLinear = enabled ? Math.Pow(10.0, _preampDb / 20.0) : 1.0;
                Array.Copy(_bandActive, activeCopy, BandCount);
                Array.Copy(_b0, b0, BandCount);
                Array.Copy(_b1, b1, BandCount);
                Array.Copy(_b2, b2, BandCount);
                Array.Copy(_a1, a1, BandCount);
                Array.Copy(_a2, a2, BandCount);
            }

            double gainVol = muted ? 0.0 : Math.Clamp(volumeLinear, 0.0, 1.0);
            int chCount = Math.Clamp(channels, 1, 2);
            double leftSq = 0.0;
            double rightSq = 0.0;

            for (int f = 0; f < frameCount; f++) {
                int baseIdx = f * chCount;
                double monoSum = 0.0;
                double ch0Pre = 0.0;
                double ch1Pre = 0.0;

                for (int c = 0; c < chCount; c++) {
                    double x = samples[baseIdx + c];
                    if (enabled) {
                        x *= preampLinear;
                        for (int b = 0; b < BandCount; b++) {
                            if (!activeCopy[b]) {
                                continue;
                            }
                            double z1 = _z1[b, c];
                            double z2 = _z2[b, c];
                            double y = (b0[b] * x) + z1;
                            _z1[b, c] = (b1[b] * x) - (a1[b] * y) + z2;
                            _z2[b, c] = (b2[b] * x) - (a2[b] * y);
                            x = y;
                        }
                    }

                    double postEq = SoftClip(x);
                    monoSum += postEq;
                    if (c == 0) {
                        ch0Pre = postEq;
                    } else {
                        ch1Pre = postEq;
                    }

                    double finalOut = SoftClip(postEq * gainVol);
                    samples[baseIdx + c] = (float)finalOut;
                }

                if (postEqMonoOut != null && f < postEqMonoOut.Length) {
                    postEqMonoOut[f] = muted ? 0.0f : (float)(monoSum / chCount);
                }

                if (!muted) {
                    leftSq += ch0Pre * ch0Pre;
                    double rSample = (chCount == 1) ? ch0Pre : ch1Pre;
                    rightSq += rSample * rSample;
                }
            }

            if (!muted) {
                leftRms = (float)Math.Clamp(Math.Sqrt(leftSq / frameCount) * 2.2, 0.0, 1.0);
                rightRms = (float)Math.Clamp(Math.Sqrt(rightSq / frameCount) * 2.2, 0.0, 1.0);
            }
        }

        private static double SoftClip(double x) {
            if (x > 0.9) {
                return 0.9 + (0.1 * Math.Tanh((x - 0.9) / 0.1));
            }
            if (x < -0.9) {
                return -0.9 - (0.1 * Math.Tanh(((-x) - 0.9) / 0.1));
            }
            return x;
        }

        public static float[] ProcessBufferForTest(
            float[] inputSamples,
            int sampleRate,
            int channels,
            bool enabled,
            double preampDb,
            double[] bandGainsDb
        ) {
            float[] copy = new float[inputSamples.Length];
            Array.Copy(inputSamples, copy, inputSamples.Length);
            EqualizerDsp dsp = new EqualizerDsp();
            dsp.ConfigureFormat(sampleRate, channels);
            dsp.SetParameters(enabled, preampDb, bandGainsDb);
            int frameCount = copy.Length / Math.Max(1, channels);
            dsp.ProcessInterleavedFloat(copy, frameCount, channels, 1.0, false);
            return copy;
        }
    }

    public sealed class AudioAnalyzer {
        public const int FftSize = 1024;
        private readonly object _lock = new object();
        private readonly float[] _ring = new float[FftSize];
        private readonly double[] _hann = new double[FftSize];
        private readonly double[] _fftRe = new double[FftSize];
        private readonly double[] _fftIm = new double[FftSize];
        private readonly double[] _binMags = new double[FftSize / 2];
        private int _writePos;
        private int _sampleRate = 44100;
        private float _leftRms;
        private float _rightRms;
        private float _bassSmooth;
        private float _midSmooth;
        private float _trebleSmooth;
        private float[] _smoothedBars = new float[0];
        private long _ringVersion;
        private long _fftVersion = -1;

        public AudioAnalyzer() {
            for (int i = 0; i < FftSize; i++) {
                _hann[i] = 0.5 * (1.0 - Math.Cos((2.0 * Math.PI * i) / (FftSize - 1)));
            }
        }

        public void Configure(int sampleRate) {
            lock (_lock) {
                _sampleRate = Math.Max(8000, sampleRate);
            }
        }

        public void Reset() {
            lock (_lock) {
                Array.Clear(_ring, 0, _ring.Length);
                _writePos = 0;
                _leftRms = 0.0f;
                _rightRms = 0.0f;
                _bassSmooth = 0.0f;
                _midSmooth = 0.0f;
                _trebleSmooth = 0.0f;
                _ringVersion = 0;
                _fftVersion = -1;
                if (_smoothedBars.Length > 0) {
                    Array.Clear(_smoothedBars, 0, _smoothedBars.Length);
                }
            }
        }

        public void PushBlock(float[] monoSamples, int count, float leftRms, float rightRms) {
            if (monoSamples == null || count <= 0) {
                return;
            }
            lock (_lock) {
                int len = Math.Min(count, monoSamples.Length);
                for (int i = 0; i < len; i++) {
                    _ring[_writePos] = monoSamples[i];
                    _writePos = (_writePos + 1) % FftSize;
                }
                _leftRms = leftRms;
                _rightRms = rightRms;
                _ringVersion++;
            }
        }

        private void ComputeFftBinsLocked() {
            if (_fftVersion == _ringVersion) {
                return;
            }
            for (int i = 0; i < FftSize; i++) {
                int srcIdx = (_writePos + i) % FftSize;
                _fftRe[i] = _ring[srcIdx] * _hann[i];
                _fftIm[i] = 0.0;
            }
            RunRadix2Fft(_fftRe, _fftIm);

            int half = FftSize / 2;
            double scale = 4.0 / FftSize;
            for (int k = 0; k < half; k++) {
                double re = _fftRe[k];
                double im = _fftIm[k];
                _binMags[k] = Math.Sqrt((re * re) + (im * im)) * scale;
            }
            _fftVersion = _ringVersion;
        }

        private static void RunRadix2Fft(double[] re, double[] im) {
            int n = FftSize;
            int j = 0;
            for (int i = 0; i < n; i++) {
                if (i < j) {
                    double tr = re[i];
                    re[i] = re[j];
                    re[j] = tr;
                    double ti = im[i];
                    im[i] = im[j];
                    im[j] = ti;
                }
                int m = n >> 1;
                while (m >= 1 && j >= m) {
                    j -= m;
                    m >>= 1;
                }
                j += m;
            }

            for (int step = 2; step <= n; step <<= 1) {
                int halfStep = step >> 1;
                double angle = -2.0 * Math.PI / step;
                double wStepRe = Math.Cos(angle);
                double wStepIm = Math.Sin(angle);

                for (int start = 0; start < n; start += step) {
                    double wRe = 1.0;
                    double wIm = 0.0;
                    for (int k = 0; k < halfStep; k++) {
                        int evenIdx = start + k;
                        int oddIdx = evenIdx + halfStep;
                        double tRe = (wRe * re[oddIdx]) - (wIm * im[oddIdx]);
                        double tIm = (wRe * im[oddIdx]) + (wIm * re[oddIdx]);

                        re[oddIdx] = re[evenIdx] - tRe;
                        im[oddIdx] = im[evenIdx] - tIm;
                        re[evenIdx] += tRe;
                        im[evenIdx] += tIm;

                        double nextWRe = (wRe * wStepRe) - (wIm * wStepIm);
                        wIm = (wRe * wStepIm) + (wIm * wStepRe);
                        wRe = nextWRe;
                    }
                }
            }
        }

        private float[] MapBarsLocked(int barCount) {
            float[] bars = new float[barCount];
            double minFreq = 30.0;
            double maxFreq = Math.Min(16000.0, _sampleRate * 0.48);
            if (maxFreq <= minFreq) {
                maxFreq = minFreq + 100.0;
            }

            double binHz = (double)_sampleRate / FftSize;
            int maxBin = (FftSize / 2) - 1;

            for (int b = 0; b < barCount; b++) {
                double fLow = minFreq * Math.Pow(maxFreq / minFreq, (double)b / barCount);
                double fHigh = minFreq * Math.Pow(maxFreq / minFreq, (double)(b + 1) / barCount);
                int kLow = Math.Clamp((int)Math.Floor(fLow / binHz), 1, maxBin);
                int kHigh = Math.Clamp((int)Math.Ceiling(fHigh / binHz), kLow, maxBin);

                double peak = 0.0;
                for (int k = kLow; k <= kHigh; k++) {
                    if (_binMags[k] > peak) {
                        peak = _binMags[k];
                    }
                }

                double db = 20.0 * Math.Log10(peak + 1e-6);
                float norm = (float)Math.Clamp((db + 54.0) / 54.0, 0.0, 1.0);
                bars[b] = norm;
            }

            return bars;
        }

        public float[] GetSpectrumSnapshot(int barCount) {
            if (barCount <= 0) {
                return new float[0];
            }

            lock (_lock) {
                ComputeFftBinsLocked();
                float[] target = MapBarsLocked(barCount);

                if (_smoothedBars.Length != barCount) {
                    _smoothedBars = new float[barCount];
                }

                for (int i = 0; i < barCount; i++) {
                    float cur = _smoothedBars[i];
                    float nxt = target[i];
                    _smoothedBars[i] = (nxt >= cur)
                        ? (cur + ((nxt - cur) * 0.55f))
                        : (cur + ((nxt - cur) * 0.18f));
                }

                float[] copy = new float[barCount];
                Array.Copy(_smoothedBars, copy, barCount);
                return copy;
            }
        }

        public float[] GetWaveformSnapshot(int sampleCount) {
            if (sampleCount <= 0) {
                return new float[0];
            }

            lock (_lock) {
                float[] outWave = new float[sampleCount];
                int span = Math.Min(512, FftSize);
                int startPos = (_writePos - span + FftSize) % FftSize;

                for (int i = 0; i < sampleCount; i++) {
                    double t = (sampleCount == 1) ? 0.0 : ((double)i / (sampleCount - 1)) * (span - 1);
                    int idx0 = (int)Math.Floor(t);
                    int idx1 = Math.Min(span - 1, idx0 + 1);
                    double frac = t - idx0;

                    float s0 = _ring[(startPos + idx0) % FftSize];
                    float s1 = _ring[(startPos + idx1) % FftSize];
                    outWave[i] = Math.Clamp((float)(s0 + ((s1 - s0) * frac)), -1.0f, 1.0f);
                }

                return outWave;
            }
        }

        public float[] GetAudioMetrics() {
            lock (_lock) {
                ComputeFftBinsLocked();
                double binHz = (double)_sampleRate / FftSize;
                int maxBin = (FftSize / 2) - 1;

                double bassSum = 0.0;
                int bassCnt = 0;
                double midSum = 0.0;
                int midCnt = 0;
                double trebleSum = 0.0;
                int trebleCnt = 0;

                for (int k = 1; k <= maxBin; k++) {
                    double freq = k * binHz;
                    double mag = _binMags[k];
                    if (freq < 250.0) {
                        bassSum += mag * mag;
                        bassCnt++;
                    } else if (freq <= 4000.0) {
                        midSum += mag * mag;
                        midCnt++;
                    } else {
                        trebleSum += mag * mag;
                        trebleCnt++;
                    }
                }

                float bassTarget = (float)Math.Clamp((20.0 * Math.Log10(Math.Sqrt(bassSum / Math.Max(1, bassCnt)) + 1e-6) + 54.0) / 54.0, 0.0, 1.0);
                float midTarget = (float)Math.Clamp((20.0 * Math.Log10(Math.Sqrt(midSum / Math.Max(1, midCnt)) + 1e-6) + 54.0) / 54.0, 0.0, 1.0);
                float trebleTarget = (float)Math.Clamp((20.0 * Math.Log10(Math.Sqrt(trebleSum / Math.Max(1, trebleCnt)) + 1e-6) + 54.0) / 54.0, 0.0, 1.0);

                _bassSmooth = (bassTarget >= _bassSmooth) ? (_bassSmooth + ((bassTarget - _bassSmooth) * 0.52f)) : (_bassSmooth + ((bassTarget - _bassSmooth) * 0.16f));
                _midSmooth = (midTarget >= _midSmooth) ? (_midSmooth + ((midTarget - _midSmooth) * 0.52f)) : (_midSmooth + ((midTarget - _midSmooth) * 0.16f));
                _trebleSmooth = (trebleTarget >= _trebleSmooth) ? (_trebleSmooth + ((trebleTarget - _trebleSmooth) * 0.52f)) : (_trebleSmooth + ((trebleTarget - _trebleSmooth) * 0.16f));

                return new float[] { _leftRms, _rightRms, _bassSmooth, _midSmooth, _trebleSmooth };
            }
        }

        public static float[] AnalyzeBufferForTest(
            float[] inputSamples,
            int sampleRate,
            int channels,
            int barCount,
            bool eqEnabled,
            double preampDb,
            double[] bandGainsDb
        ) {
            if (inputSamples == null || inputSamples.Length == 0 || barCount <= 0) {
                return new float[Math.Max(0, barCount)];
            }

            float[] copy = new float[inputSamples.Length];
            Array.Copy(inputSamples, copy, inputSamples.Length);
            int ch = Math.Max(1, channels);
            int frames = copy.Length / ch;
            float[] mono = new float[frames];
            float dummyL;
            float dummyR;

            EqualizerDsp dsp = new EqualizerDsp();
            dsp.ConfigureFormat(sampleRate, ch);
            dsp.SetParameters(eqEnabled, preampDb, bandGainsDb);
            dsp.ProcessInterleavedFloat(copy, frames, ch, 1.0, false, mono, out dummyL, out dummyR);

            AudioAnalyzer analyzer = new AudioAnalyzer();
            analyzer.Configure(sampleRate);
            analyzer.PushBlock(mono, frames, dummyL, dummyR);
            lock (analyzer._lock) {
                analyzer.ComputeFftBinsLocked();
                return analyzer.MapBarsLocked(barCount);
            }
        }
    }

    public sealed class NativeAudioEngine : IDisposable {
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
        private const uint MF_SDK_VERSION = 0x00020070;
        private const uint WAVE_MAPPER = unchecked((uint)-1);
        private const uint CALLBACK_EVENT = 0x00050000;
        private const uint WHDR_DONE = 0x00000001;
        private const int BufferCount = 6;

        private enum CommandType {
            Load,
            Pause,
            Resume,
            Seek,
            Stop,
            Dispose
        }

        private sealed class EngineCommand {
            public CommandType Type;
            public string FilePath;
            public int SeekMs;
            public bool Result;
            public string ErrorMessage;
            public readonly ManualResetEventSlim Done = new ManualResetEventSlim(false);
        }

        private sealed class WaveBufferSlot {
            public byte[] PcmData;
            public GCHandle PcmPin;
            public IntPtr HdrPtr;
            public bool Prepared;
            public bool InFlight;
            public int FramesInBuffer;
            public float[] PostEqMono;
            public int PostEqFrames;
            public float LeftRms;
            public float RightRms;
            public bool AnalysisPushed;
            public long Sequence;
        }

        private readonly EqualizerDsp _dsp = new EqualizerDsp();
        private readonly AudioAnalyzer _analyzer = new AudioAnalyzer();
        private readonly object _cmdLock = new object();
        private readonly Queue<EngineCommand> _cmdQueue = new Queue<EngineCommand>();
        private readonly AutoResetEvent _wakeEvent = new AutoResetEvent(false);
        private readonly AutoResetEvent _waveEvent = new AutoResetEvent(false);
        private readonly Thread _workerThread;

        private volatile bool _disposed;
        private volatile int _durationMs;
        private volatile int _positionMs;
        private volatile bool _isLoaded;
        private volatile bool _isPlaying;
        private volatile bool _isPaused;
        private volatile bool _hasTrackEnded;
        private string _lastError = string.Empty;

        private int _volumePercent = 70;
        private bool _isMuted;

        // WORKER-THREAD ONLY STATE
        private bool _mfStarted;
        private IMFSourceReader _reader;
        private IntPtr _hWaveOut = IntPtr.Zero;
        private WaveBufferSlot[] _slots;
        private int _sourceChannels = 2;
        private int _outputChannels = 2;
        private int _sampleRate = 44100;
        private bool _sourceIsFloat = true;
        private int _sourceBitsPerSample = 32;
        private int _framesPerBuffer = 735;
        private bool _endOfStream;
        private long _seekBaseMs;
        private long _completedFrames;
        private long _nextSlotSequence;
        private bool _needsFlushOnResume;
        private float[] _pendingFloat = new float[0];
        private int _pendingFloatOffset;
        private int _pendingFloatCount;
        private float[] _dspWorkBuffer = new float[4096];

        public NativeAudioEngine() {
            _workerThread = new Thread(WorkerLoop);
            _workerThread.IsBackground = true;
            _workerThread.Name = "PSBoomboxAudioWorker";
            _workerThread.Start();
        }

        public int DurationMs { get { return _durationMs; } }
        public int PositionMs { get { return _positionMs; } }
        public bool IsLoaded { get { return _isLoaded; } }
        public bool IsPlaying { get { return _isPlaying; } }
        public bool IsPaused { get { return _isPaused; } }
        public bool HasTrackEnded { get { return _hasTrackEnded; } }
        public string LastError { get { return _lastError ?? string.Empty; } }

        public void SetVolume(int percent, bool muted) {
            Volatile.Write(ref _volumePercent, Math.Clamp(percent, 0, 100));
            _isMuted = muted;
        }

        public void SetEqualizerState(bool enabled, double preampDb, double[] bandGainsDb) {
            _dsp.SetParameters(enabled, preampDb, bandGainsDb);
        }

        public float[] GetSpectrumSnapshot(int barCount) {
            return _analyzer.GetSpectrumSnapshot(barCount);
        }

        public float[] GetWaveformSnapshot(int sampleCount) {
            return _analyzer.GetWaveformSnapshot(sampleCount);
        }

        public float[] GetAudioMetrics() {
            return _analyzer.GetAudioMetrics();
        }

        public bool LoadAndPlay(string filePath) {
            if (_disposed) {
                _lastError = "Audio engine has been disposed.";
                return false;
            }
            EngineCommand cmd = new EngineCommand { Type = CommandType.Load, FilePath = filePath };
            EnqueueAndWait(cmd, 8000);
            if (!cmd.Result) {
                _lastError = cmd.ErrorMessage ?? "Unable to load track.";
            }
            return cmd.Result;
        }

        public bool Pause() {
            if (_disposed) {
                return false;
            }
            EngineCommand cmd = new EngineCommand { Type = CommandType.Pause };
            EnqueueAndWait(cmd, 3000);
            return cmd.Result;
        }

        public bool Resume() {
            if (_disposed) {
                return false;
            }
            EngineCommand cmd = new EngineCommand { Type = CommandType.Resume };
            EnqueueAndWait(cmd, 3000);
            return cmd.Result;
        }

        public bool Seek(int targetMs) {
            if (_disposed) {
                return false;
            }
            EngineCommand cmd = new EngineCommand { Type = CommandType.Seek, SeekMs = targetMs };
            EnqueueAndWait(cmd, 4000);
            return cmd.Result;
        }

        public void Stop() {
            if (_disposed) {
                return;
            }
            EngineCommand cmd = new EngineCommand { Type = CommandType.Stop };
            EnqueueAndWait(cmd, 3000);
        }

        public void Dispose() {
            if (_disposed) {
                return;
            }
            _disposed = true;
            EngineCommand cmd = new EngineCommand { Type = CommandType.Dispose };
            lock (_cmdLock) {
                _cmdQueue.Enqueue(cmd);
            }
            _wakeEvent.Set();
            if (!_workerThread.Join(3000)) {
                try {
                    cmd.Done.Wait(500);
                } catch {
                    // IGNORE WAIT ERRORS ON SHUTDOWN
                }
            }
            _wakeEvent.Dispose();
            _waveEvent.Dispose();
        }

        private void EnqueueAndWait(EngineCommand cmd, int timeoutMs) {
            lock (_cmdLock) {
                _cmdQueue.Enqueue(cmd);
            }
            _wakeEvent.Set();
            if (!cmd.Done.Wait(timeoutMs)) {
                cmd.Result = false;
                cmd.ErrorMessage = "Audio worker command timed out.";
            }
        }

        private void WorkerLoop() {
            NativeImports.CoInitializeEx(IntPtr.Zero, 0);
            int mfHr = NativeImports.MFStartup(MF_SDK_VERSION, 0);
            _mfStarted = (mfHr >= 0);

            WaitHandle[] waitHandles = new WaitHandle[] { _wakeEvent, _waveEvent };
            bool exitLoop = false;

            while (!exitLoop) {
                EngineCommand cmd = null;
                lock (_cmdLock) {
                    if (_cmdQueue.Count > 0) {
                        cmd = _cmdQueue.Dequeue();
                    }
                }

                if (cmd != null) {
                    switch (cmd.Type) {
                        case CommandType.Load:
                            cmd.Result = ExecuteLoad(cmd.FilePath, out cmd.ErrorMessage);
                            cmd.Done.Set();
                            break;
                        case CommandType.Pause:
                            cmd.Result = ExecutePause();
                            cmd.Done.Set();
                            break;
                        case CommandType.Resume:
                            cmd.Result = ExecuteResume();
                            cmd.Done.Set();
                            break;
                        case CommandType.Seek:
                            cmd.Result = ExecuteSeek(cmd.SeekMs);
                            cmd.Done.Set();
                            break;
                        case CommandType.Stop:
                            ExecuteStop();
                            cmd.Result = true;
                            cmd.Done.Set();
                            break;
                        case CommandType.Dispose:
                            ExecuteStop();
                            cmd.Result = true;
                            cmd.Done.Set();
                            exitLoop = true;
                            break;
                    }
                    continue;
                }

                if (_isPlaying && !_isPaused && _hWaveOut != IntPtr.Zero) {
                    PumpAudioBuffers();
                }

                if (!exitLoop) {
                    int waitMs = (_isPlaying && !_isPaused) ? 8 : 100;
                    WaitHandle.WaitAny(waitHandles, waitMs);
                }
            }

            if (_mfStarted) {
                NativeImports.MFShutdown();
                _mfStarted = false;
            }
        }

        private bool ConfigureReaderOutputType(
            IMFSourceReader reader,
            uint requestedSampleRate,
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
                    int hr = NativeImports.MFCreateMediaType(out targetType);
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

                    lastHr = reader.SetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO_STREAM, IntPtr.Zero, targetType);
                    if (lastHr >= 0) {
                        configured = true;
                        break;
                    }
                } finally {
                    if (targetType != null) Marshal.ReleaseComObject(targetType);
                }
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

        private bool ExecuteLoad(string filePath, out string errorMsg) {
            errorMsg = string.Empty;
            ExecuteStop();

            if (!_mfStarted) {
                errorMsg = "Windows Media Foundation failed to initialize.";
                return false;
            }

            bool isRemoteUrl = !string.IsNullOrEmpty(filePath) &&
                (filePath.StartsWith("http://", StringComparison.OrdinalIgnoreCase) ||
                 filePath.StartsWith("https://", StringComparison.OrdinalIgnoreCase));

            if (string.IsNullOrEmpty(filePath) || (!isRemoteUrl && !File.Exists(filePath))) {
                errorMsg = "Audio file not found.";
                return false;
            }

            IMFSourceReader reader = null;

            try {
                int hr = NativeImports.MFCreateSourceReaderFromURL(filePath, IntPtr.Zero, out reader);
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

                if (!ConfigureReaderOutputType(reader, 0, out _sourceChannels, out _sampleRate, out _sourceIsFloat, out _sourceBitsPerSample, out errorMsg)) {
                    return false;
                }

                _outputChannels = (_sourceChannels == 1) ? 1 : 2;
                _framesPerBuffer = Math.Max(256, _sampleRate / 60);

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
                NativeImports.PropVariantClear(ref durVar);

                WAVEFORMATEX wfx = new WAVEFORMATEX {
                    wFormatTag = 1,
                    nChannels = (ushort)_outputChannels,
                    nSamplesPerSec = (uint)_sampleRate,
                    wBitsPerSample = 16,
                    nBlockAlign = (ushort)(_outputChannels * 2),
                    nAvgBytesPerSec = (uint)(_sampleRate * _outputChannels * 2),
                    cbSize = 0
                };

                IntPtr hWave = IntPtr.Zero;
                uint mmRes = NativeImports.waveOutOpen(
                    out hWave,
                    WAVE_MAPPER,
                    ref wfx,
                    _waveEvent.SafeWaitHandle.DangerousGetHandle(),
                    IntPtr.Zero,
                    CALLBACK_EVENT
                );

                if ((mmRes != 0 || hWave == IntPtr.Zero) && _sampleRate != 48000) {
                    string resampleErr;
                    if (ConfigureReaderOutputType(reader, 48000, out _sourceChannels, out _sampleRate, out _sourceIsFloat, out _sourceBitsPerSample, out resampleErr)) {
                        _outputChannels = (_sourceChannels == 1) ? 1 : 2;
                        _framesPerBuffer = Math.Max(256, _sampleRate / 60);
                        wfx.nChannels = (ushort)_outputChannels;
                        wfx.nSamplesPerSec = (uint)_sampleRate;
                        wfx.nBlockAlign = (ushort)(_outputChannels * 2);
                        wfx.nAvgBytesPerSec = (uint)(_sampleRate * _outputChannels * 2);
                        mmRes = NativeImports.waveOutOpen(
                            out hWave,
                            WAVE_MAPPER,
                            ref wfx,
                            _waveEvent.SafeWaitHandle.DangerousGetHandle(),
                            IntPtr.Zero,
                            CALLBACK_EVENT
                        );
                    }
                }

                if (mmRes != 0 || hWave == IntPtr.Zero) {
                    errorMsg = string.Format("waveOutOpen failed (error {0}).", mmRes);
                    return false;
                }

                _reader = reader;
                reader = null;
                _hWaveOut = hWave;

                AllocateWaveSlots();
                _dsp.ConfigureFormat(_sampleRate, _outputChannels);
                _dsp.ResetStates();
                _analyzer.Configure(_sampleRate);
                _analyzer.Reset();

                _pendingFloatOffset = 0;
                _pendingFloatCount = 0;
                _endOfStream = false;
                _seekBaseMs = 0;
                _completedFrames = 0;
                _nextSlotSequence = 0;
                _needsFlushOnResume = false;
                _hasTrackEnded = false;

                _durationMs = durationMs;
                _positionMs = 0;
                _isLoaded = true;
                _isPaused = false;
                _isPlaying = true;
                _lastError = string.Empty;

                PumpAudioBuffers();
                return true;
            } catch (Exception ex) {
                errorMsg = ex.Message;
                ExecuteStop();
                return false;
            } finally {
                if (reader != null) Marshal.ReleaseComObject(reader);
            }
        }

        private void AllocateWaveSlots() {
            int bytesPerSlot = _framesPerBuffer * _outputChannels * 2;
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
                    NativeImports.waveOutUnprepareHeader(_hWaveOut, slot.HdrPtr, (uint)hdrSize);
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

        private void ExecuteStop() {
            _isPlaying = false;
            _isPaused = false;
            _isLoaded = false;

            if (_hWaveOut != IntPtr.Zero) {
                NativeImports.waveOutReset(_hWaveOut);
                ReleaseWaveSlots();
                NativeImports.waveOutClose(_hWaveOut);
                _hWaveOut = IntPtr.Zero;
            } else {
                ReleaseWaveSlots();
            }

            if (_reader != null) {
                Marshal.ReleaseComObject(_reader);
                _reader = null;
            }

            _pendingFloatOffset = 0;
            _pendingFloatCount = 0;
            _endOfStream = false;
            _seekBaseMs = 0;
            _completedFrames = 0;
            _nextSlotSequence = 0;
            _needsFlushOnResume = false;
            _positionMs = 0;
            _hasTrackEnded = false;
            _analyzer.Reset();
        }

        private bool ExecutePause() {
            if (!_isPlaying || _isPaused || _hWaveOut == IntPtr.Zero) {
                return false;
            }
            uint res = NativeImports.waveOutPause(_hWaveOut);
            if (res != 0) {
                return false;
            }
            _isPaused = true;
            _isPlaying = false;
            return true;
        }

        private bool ExecuteResume() {
            if (!_isPaused || _hWaveOut == IntPtr.Zero) {
                return false;
            }
            uint res = NativeImports.waveOutRestart(_hWaveOut);
            if (res != 0) {
                return false;
            }
            _isPaused = false;
            _isPlaying = true;
            _needsFlushOnResume = false;
            PumpAudioBuffers();
            return true;
        }

        private bool ExecuteSeek(int targetMs) {
            if (_reader == null || _hWaveOut == IntPtr.Zero) {
                return false;
            }

            int clampedMs = (_durationMs > 0) ? Math.Clamp(targetMs, 0, _durationMs) : Math.Max(0, targetMs);
            bool wasPaused = _isPaused;

            NativeImports.waveOutReset(_hWaveOut);
            int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
            if (_slots != null) {
                for (int i = 0; i < _slots.Length; i++) {
                    WaveBufferSlot slot = _slots[i];
                    if (slot.Prepared) {
                        NativeImports.waveOutUnprepareHeader(_hWaveOut, slot.HdrPtr, (uint)hdrSize);
                        slot.Prepared = false;
                    }
                    slot.InFlight = false;
                    slot.FramesInBuffer = 0;
                }
            }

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

            _dsp.ResetStates();
            _analyzer.Reset();
            _pendingFloatOffset = 0;
            _pendingFloatCount = 0;
            _endOfStream = false;
            _hasTrackEnded = false;
            _seekBaseMs = clampedMs;
            _completedFrames = 0;
            _nextSlotSequence = 0;
            _positionMs = clampedMs;

            if (wasPaused) {
                NativeImports.waveOutPause(_hWaveOut);
                _needsFlushOnResume = true;
            } else {
                _needsFlushOnResume = false;
                PumpAudioBuffers();
            }

            return true;
        }

        private void PumpAudioBuffers() {
            if (_slots == null || _hWaveOut == IntPtr.Zero || _needsFlushOnResume) {
                return;
            }

            int flagsOffset = (int)Marshal.OffsetOf(typeof(WAVEHDR), "dwFlags");
            int hdrSize = Marshal.SizeOf(typeof(WAVEHDR));
            bool anyInFlight = false;
            bool hadActiveBefore = false;
            int completedCountThisPass = 0;

            for (int c = 0; c < _slots.Length; c++) {
                if (_slots[c].InFlight) {
                    hadActiveBefore = true;
                    break;
                }
            }

            for (int i = 0; i < _slots.Length; i++) {
                WaveBufferSlot slot = _slots[i];
                if (slot.InFlight) {
                    uint flags = (uint)Marshal.ReadInt32(slot.HdrPtr, flagsOffset);
                    if ((flags & WHDR_DONE) == 0) {
                        anyInFlight = true;
                        continue;
                    }

                    if (slot.Prepared) {
                        NativeImports.waveOutUnprepareHeader(_hWaveOut, slot.HdrPtr, (uint)hdrSize);
                        slot.Prepared = false;
                    }
                    slot.InFlight = false;
                    completedCountThisPass++;
                    _completedFrames += slot.FramesInBuffer;
                    int calcPos = (int)(_seekBaseMs + ((_completedFrames * 1000L) / _sampleRate));
                    _positionMs = (_durationMs > 0) ? Math.Clamp(calcPos, 0, _durationMs) : Math.Max(0, calcPos);
                }

                if (!_endOfStream) {
                    int framesFilled = FillSlotFromDecoder(slot);
                    if (framesFilled > 0) {
                        int byteLen = framesFilled * _outputChannels * 2;
                        WAVEHDR hdr = new WAVEHDR {
                            lpData = slot.PcmPin.AddrOfPinnedObject(),
                            dwBufferLength = (uint)byteLen,
                            dwFlags = 0
                        };
                        Marshal.StructureToPtr(hdr, slot.HdrPtr, false);

                        uint prep = NativeImports.waveOutPrepareHeader(_hWaveOut, slot.HdrPtr, (uint)hdrSize);
                        if (prep == 0) {
                            slot.Prepared = true;
                            slot.InFlight = true;
                            slot.FramesInBuffer = framesFilled;
                            uint wr = NativeImports.waveOutWrite(_hWaveOut, slot.HdrPtr, (uint)hdrSize);
                            if (wr == 0) {
                                slot.Sequence = ++_nextSlotSequence;
                                anyInFlight = true;
                                if (!hadActiveBefore) {
                                    _analyzer.PushBlock(slot.PostEqMono, slot.PostEqFrames, slot.LeftRms, slot.RightRms);
                                    slot.AnalysisPushed = true;
                                    hadActiveBefore = true;
                                }
                            } else {
                                NativeImports.waveOutUnprepareHeader(_hWaveOut, slot.HdrPtr, (uint)hdrSize);
                                slot.Prepared = false;
                                slot.InFlight = false;
                            }
                        }
                    }
                }
            }

            while (completedCountThisPass > 0) {
                WaveBufferSlot oldestUnpushed = null;
                for (int i = 0; i < _slots.Length; i++) {
                    WaveBufferSlot s = _slots[i];
                    if (s.InFlight && !s.AnalysisPushed) {
                        if (oldestUnpushed == null || s.Sequence < oldestUnpushed.Sequence) {
                            oldestUnpushed = s;
                        }
                    }
                }
                if (oldestUnpushed == null) {
                    break;
                }
                _analyzer.PushBlock(oldestUnpushed.PostEqMono, oldestUnpushed.PostEqFrames, oldestUnpushed.LeftRms, oldestUnpushed.RightRms);
                oldestUnpushed.AnalysisPushed = true;
                completedCountThisPass--;
            }

            if (_endOfStream && !anyInFlight) {
                if (_durationMs > 0) {
                    _positionMs = _durationMs;
                }
                _isPlaying = false;
                _hasTrackEnded = true;
            }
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

            if (sourceChannels == 3) {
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

        private int FillSlotFromDecoder(WaveBufferSlot slot) {
            int neededSamples = _framesPerBuffer * _outputChannels;
            if (_dspWorkBuffer.Length < neededSamples) {
                _dspWorkBuffer = new float[neededSamples];
            }

            int gatheredSamples = 0;

            while (gatheredSamples < neededSamples) {
                int availablePending = _pendingFloatCount - _pendingFloatOffset;
                if (availablePending > 0) {
                    int toCopy = Math.Min(availablePending, neededSamples - gatheredSamples);
                    Array.Copy(_pendingFloat, _pendingFloatOffset, _dspWorkBuffer, gatheredSamples, toCopy);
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
                            uint bps = (uint)_sourceBitsPerSample;
                            changedType.GetUINT32(MF_MT_AUDIO_NUM_CHANNELS, out ch);
                            changedType.GetUINT32(MF_MT_AUDIO_BITS_PER_SAMPLE, out bps);
                            _sourceChannels = Math.Max(1, (int)ch);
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
                                int sampleCount = rawFloats.Length;
                                int frames = sampleCount / _sourceChannels;
                                int normalizedCount = frames * _outputChannels;
                                if (_pendingFloat.Length < normalizedCount) {
                                    _pendingFloat = new float[normalizedCount];
                                }

                                if (_sourceChannels == _outputChannels) {
                                    Array.Copy(rawFloats, 0, _pendingFloat, 0, normalizedCount);
                                } else if (_sourceChannels == 1 && _outputChannels == 2) {
                                    for (int f = 0; f < frames; f++) {
                                        float mono = rawFloats[f];
                                        _pendingFloat[f * 2] = mono;
                                        _pendingFloat[(f * 2) + 1] = mono;
                                    }
                                } else if (_outputChannels == 1) {
                                    for (int f = 0; f < frames; f++) {
                                        float left;
                                        float right;
                                        DownmixFrameToStereo(rawFloats, f * _sourceChannels, _sourceChannels, out left, out right);
                                        _pendingFloat[f] = (left + right) * 0.5f;
                                    }
                                } else {
                                    for (int f = 0; f < frames; f++) {
                                        float left;
                                        float right;
                                        DownmixFrameToStereo(rawFloats, f * _sourceChannels, _sourceChannels, out left, out right);
                                        _pendingFloat[f * 2] = left;
                                        _pendingFloat[(f * 2) + 1] = right;
                                    }
                                }

                                _pendingFloatOffset = 0;
                                _pendingFloatCount = normalizedCount;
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

            int framesRead = gatheredSamples / _outputChannels;
            if (framesRead <= 0) {
                return 0;
            }

            double vol = Volatile.Read(ref _volumePercent) / 100.0;
            if (slot.PostEqMono == null || slot.PostEqMono.Length < framesRead) {
                slot.PostEqMono = new float[framesRead];
            }
            float leftRms;
            float rightRms;
            _dsp.ProcessInterleavedFloat(_dspWorkBuffer, framesRead, _outputChannels, vol, _isMuted, slot.PostEqMono, out leftRms, out rightRms);
            slot.PostEqFrames = framesRead;
            slot.LeftRms = leftRms;
            slot.RightRms = rightRms;
            slot.AnalysisPushed = false;

            int sampleTotal = framesRead * _outputChannels;
            byte[] pcm = slot.PcmData;
            for (int s = 0; s < sampleTotal; s++) {
                float clamped = Math.Clamp(_dspWorkBuffer[s], -1.0f, 1.0f);
                short pcmVal = (short)Math.Round(clamped * 32767.0f);
                int byteIdx = s * 2;
                pcm[byteIdx] = (byte)(pcmVal & 0xFF);
                pcm[byteIdx + 1] = (byte)((pcmVal >> 8) & 0xFF);
            }

            return framesRead;
        }
    }

    public sealed class NativeVisualizerCanvas {
        private const int STD_OUTPUT_HANDLE = -11;
        private static readonly IntPtr InvalidHandle = new IntPtr(-1);

        public int Width { get; private set; }
        public int Height { get; private set; }
        public int TopRow { get; private set; }
        public int LeftCol { get; private set; }
        public int CellCount { get; private set; }
        public bool ForceFullRedraw;
        public int DefaultBgRgb = -1;

        internal char[] CurrChar;
        internal int[] CurrFg;
        internal int[] CurrBg;

        private char[] _prevChar;
        private int[] _prevFg;
        private int[] _prevBg;
        private readonly char[] _consoleChunk = new char[16384];
        private readonly StringBuilder _sb = new StringBuilder(16384);
        private readonly Dictionary<int, string> _fgCache = new Dictionary<int, string>();
        private readonly Dictionary<int, string> _bgCache = new Dictionary<int, string>();

        public NativeVisualizerCanvas(int width, int height, int topRow, int leftCol) {
            Initialize(width, height, topRow, leftCol);
        }

        public void SetDefaultBackground(int bgRgb) {
            if (DefaultBgRgb != bgRgb) {
                DefaultBgRgb = bgRgb;
                ForceFullRedraw = true;
            }
        }

        public void Initialize(int width, int height, int topRow, int leftCol) {
            Width = Math.Max(20, width);
            Height = Math.Max(6, height);
            TopRow = Math.Max(1, topRow);
            LeftCol = Math.Max(1, leftCol);
            CellCount = Width * Height;

            CurrChar = new char[CellCount];
            CurrFg = new int[CellCount];
            CurrBg = new int[CellCount];
            _prevChar = new char[CellCount];
            _prevFg = new int[CellCount];
            _prevBg = new int[CellCount];

            Array.Fill(_prevChar, ' ');
            Array.Fill(_prevFg, -1);
            Array.Fill(_prevBg, -1);

            ForceFullRedraw = true;
            ClearFrame();
        }

        public void ClearFrame() {
            Array.Fill(CurrChar, ' ');
            Array.Fill(CurrFg, -1);
            Array.Fill(CurrBg, -1);
        }

        public void InvalidateAll() {
            ForceFullRedraw = true;
            ClearFrame();
        }

        public void SetCell(int row, int col, char glyph, int fgRgb, int bgRgb) {
            if (row < 0 || row >= Height || col < 0 || col >= Width) {
                return;
            }
            int idx = (row * Width) + col;
            CurrChar[idx] = glyph;
            CurrFg[idx] = fgRgb;
            CurrBg[idx] = bgRgb;
        }

        private string GetFgAnsi(int rgb) {
            string cached;
            if (!_fgCache.TryGetValue(rgb, out cached)) {
                int r = (rgb >> 16) & 0xFF;
                int g = (rgb >> 8) & 0xFF;
                int b = rgb & 0xFF;
                cached = "\u001b[38;2;" + r + ";" + g + ";" + b + "m";
                _fgCache[rgb] = cached;
            }
            return cached;
        }

        private string GetBgAnsi(int rgb) {
            string cached;
            if (!_bgCache.TryGetValue(rgb, out cached)) {
                int r = (rgb >> 16) & 0xFF;
                int g = (rgb >> 8) & 0xFF;
                int b = rgb & 0xFF;
                cached = "\u001b[48;2;" + r + ";" + g + ";" + b + "m";
                _bgCache[rgb] = cached;
            }
            return cached;
        }

        public string BuildDiffAnsi(bool wrapSync, string trailingAnsi) {
            _sb.Clear();
            if (wrapSync) {
                _sb.Append("\u001b[?2026h");
            }

            int activeFg = -1;
            int activeBg = -1;
            bool hasModifier = false;
            bool emittedAnything = false;
            bool force = ForceFullRedraw;
            int defaultBg = DefaultBgRgb;
            int w = Width;
            int h = Height;

            for (int r = 0; r < h; r++) {
                int rowBase = r * w;
                int lastEmitted = -2;
                int absRow = TopRow + r;

                for (int c = 0; c < w; c++) {
                    int idx = rowBase + c;
                    char ch = CurrChar[idx];
                    int fg = CurrFg[idx];
                    int rawBg = CurrBg[idx];
                    int bg = (rawBg != -1) ? rawBg : defaultBg;

                    if (!force && ch == _prevChar[idx] && fg == _prevFg[idx] && bg == _prevBg[idx]) {
                        continue;
                    }

                    emittedAnything = true;

                    if (c != lastEmitted + 1) {
                        _sb.Append("\u001b[").Append(absRow).Append(';').Append(LeftCol + c).Append('H');
                    }

                    bool needFgReset = (fg == -1 && activeFg != -1 && ch != ' ');
                    bool needBgReset = (bg == -1 && activeBg != -1);

                    if (hasModifier && (needBgReset || needFgReset)) {
                        _sb.Append("\u001b[0m");
                        activeFg = -1;
                        activeBg = -1;
                        hasModifier = false;
                    }

                    if (fg != -1 && fg != activeFg) {
                        _sb.Append(GetFgAnsi(fg));
                        activeFg = fg;
                        hasModifier = true;
                    }

                    if (bg != -1 && bg != activeBg) {
                        _sb.Append(GetBgAnsi(bg));
                        activeBg = bg;
                        hasModifier = true;
                    }

                    _sb.Append(ch);
                    lastEmitted = c;

                    _prevChar[idx] = ch;
                    _prevFg[idx] = fg;
                    _prevBg[idx] = bg;
                }
            }

            if (hasModifier) {
                _sb.Append("\u001b[0m");
            }

            ForceFullRedraw = false;

            if (!string.IsNullOrEmpty(trailingAnsi)) {
                _sb.Append(trailingAnsi);
                emittedAnything = true;
            }

            if (!emittedAnything) {
                return string.Empty;
            }

            if (wrapSync) {
                _sb.Append("\u001b[?2026l");
            }

            return _sb.ToString();
        }

        public bool WriteConsoleUtf16(string text) {
            if (string.IsNullOrEmpty(text)) {
                return true;
            }

            IntPtr hOut = NativeImports.GetStdHandle(STD_OUTPUT_HANDLE);
            if (hOut == IntPtr.Zero || hOut == InvalidHandle) {
                return false;
            }

            int offset = 0;
            int total = text.Length;

            while (offset < total) {
                int chunkLen = Math.Min(_consoleChunk.Length, total - offset);
                text.CopyTo(offset, _consoleChunk, 0, chunkLen);
                uint written;
                if (!NativeImports.WriteConsoleW(hOut, _consoleChunk, (uint)chunkLen, out written, IntPtr.Zero) || written == 0) {
                    return false;
                }
                offset += (int)written;
            }

            return true;
        }
    }

    public sealed class NativeVisualizerRenderer {
        private static readonly char[] SubBlocks = new char[] {
            '\u2581', '\u2582', '\u2583', '\u2584', '\u2585', '\u2586', '\u2587', '\u2588'
        };

        private static readonly char[] DensityGlyphs = new char[] {
            ' ', '\u00B7', '\u2591', '\u2592', '\u2593', '\u2588'
        };

        private static readonly int[] LeftBits = new int[] { 0x01, 0x02, 0x04, 0x40 };
        private static readonly int[] RightBits = new int[] { 0x08, 0x10, 0x20, 0x80 };

        private double[] _peakLevels = Array.Empty<double>();
        private double[] _peakHoldTimers = Array.Empty<double>();
        private int[] _maskBuffer = Array.Empty<int>();
        private int[] _colColors = Array.Empty<int>();

        private double _phase;
        private int _radialW;
        private int _radialH;
        private double[] _cellRadiusNorm = Array.Empty<double>();
        private double[] _cellAngles = Array.Empty<double>();

        private int _wfRows;
        private int _wfCols;
        private int _wfHeadRow;
        private float[] _wfHistory = Array.Empty<float>();

        public void Reset() {
            if (_peakLevels.Length > 0) {
                Array.Clear(_peakLevels, 0, _peakLevels.Length);
            }
            if (_peakHoldTimers.Length > 0) {
                Array.Clear(_peakHoldTimers, 0, _peakHoldTimers.Length);
            }
            if (_maskBuffer.Length > 0) {
                Array.Clear(_maskBuffer, 0, _maskBuffer.Length);
            }
            _phase = 0.0;
            if (_wfHistory.Length > 0) {
                Array.Clear(_wfHistory, 0, _wfHistory.Length);
            }
            _wfHeadRow = 0;
        }

        private static int PickPalette(int[] palette, double normalizedValue) {
            if (palette == null || palette.Length == 0) {
                return 0xFFFFFF;
            }
            double clamped = Math.Clamp(normalizedValue, 0.0, 1.0);
            int lastIdx = palette.Length - 1;
            int targetIdx = Math.Clamp((int)Math.Round(clamped * lastIdx), 0, lastIdx);
            return palette[targetIdx];
        }

        public void RenderSpectrum(NativeVisualizerCanvas canvas, float[] spectrum, double deltaTime, int[] palette, int peakColor) {
            if (canvas == null || spectrum == null || spectrum.Length == 0) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            int barWidth = (w >= 60) ? 2 : 1;
            int pitch = barWidth + 1;
            int maxBars = Math.Max(8, (int)Math.Floor((w + 1) / (double)pitch));
            int barCount = Math.Min(maxBars, Math.Max(8, spectrum.Length));
            int totalSpan = (barCount * pitch) - 1;
            int startCol = Math.Max(0, (int)Math.Floor((w - totalSpan) / 2.0));
            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);

            if (_peakLevels.Length != barCount) {
                _peakLevels = new double[barCount];
                _peakHoldTimers = new double[barCount];
            }

            canvas.ClearFrame();
            int safePeakColor = (peakColor >= 0) ? peakColor : 0xFFFFFF;
            double barDenom = Math.Max(1, barCount - 1);
            int specLast = spectrum.Length - 1;

            for (int b = 0; b < barCount; b++) {
                int specIdx = Math.Clamp((int)Math.Floor((b / barDenom) * specLast), 0, specLast);
                double val = Math.Clamp((double)spectrum[specIdx], 0.0, 1.0);
                double units = val * h;

                if (val >= _peakLevels[b]) {
                    _peakLevels[b] = val;
                    _peakHoldTimers[b] = 0.35;
                } else if (_peakHoldTimers[b] > 0.0) {
                    _peakHoldTimers[b] = Math.Max(0.0, _peakHoldTimers[b] - dt);
                } else {
                    _peakLevels[b] = Math.Max(val, _peakLevels[b] - (1.35 * dt));
                }

                int fullRows = (int)Math.Floor(units);
                double frac = units - fullRows;
                int subIdx = (int)Math.Floor(frac * 8.0) - 1;
                int colBase = startCol + (b * pitch);

                for (int r = 0; r < fullRows; r++) {
                    int rowIdx = (h - 1) - r;
                    double heightT = (r + 0.5) / Math.Max(1, h);
                    int clr = PickPalette(palette, heightT);

                    for (int dx = 0; dx < barWidth; dx++) {
                        canvas.SetCell(rowIdx, colBase + dx, '\u2588', clr, -1);
                    }
                }

                if (fullRows < h && subIdx >= 0) {
                    int topRow = (h - 1) - fullRows;
                    double heightT = (fullRows + 0.5) / Math.Max(1, h);
                    int clr = PickPalette(palette, heightT);
                    char tipGlyph = SubBlocks[Math.Clamp(subIdx, 0, 7)];

                    for (int dx = 0; dx < barWidth; dx++) {
                        canvas.SetCell(topRow, colBase + dx, tipGlyph, clr, -1);
                    }
                }

                if (_peakLevels[b] > 0.03) {
                    int peakRow = Math.Clamp((h - 1) - (int)Math.Round(_peakLevels[b] * (h - 1)), 0, h - 1);

                    for (int dx = 0; dx < barWidth; dx++) {
                        canvas.SetCell(peakRow, colBase + dx, '\u2581', safePeakColor, -1);
                    }
                }
            }
        }

        public void RenderMirror(NativeVisualizerCanvas canvas, float[] spectrum, int[] palette, int axisColor) {
            if (canvas == null || spectrum == null || spectrum.Length == 0) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            int barWidth = (w >= 60) ? 2 : 1;
            int pitch = barWidth + 1;
            int maxBars = Math.Max(8, (int)Math.Floor((w + 1) / (double)pitch));
            int barCount = Math.Min(maxBars, Math.Max(8, spectrum.Length));
            int totalSpan = (barCount * pitch) - 1;
            int startCol = Math.Max(0, (int)Math.Floor((w - totalSpan) / 2.0));
            int midRow = (int)Math.Floor(h / 2.0);
            double halfH = Math.Max(1.0, h / 2.0);

            canvas.ClearFrame();
            int safeAxis = (axisColor >= 0) ? axisColor : 0x2F4F4F;

            for (int c = 0; c < w; c++) {
                canvas.SetCell(midRow, c, '\u2500', safeAxis, -1);
            }

            double barDenom = Math.Max(1, barCount - 1);
            int specLast = spectrum.Length - 1;

            for (int b = 0; b < barCount; b++) {
                int specIdx = Math.Clamp((int)Math.Floor((b / barDenom) * specLast), 0, specLast);
                double val = Math.Clamp((double)spectrum[specIdx], 0.0, 1.0);
                double span = val * halfH;
                int fullSteps = (int)Math.Floor(span);
                bool half = (span - fullSteps) >= 0.45;
                int colBase = startCol + (b * pitch);

                for (int offset = 0; offset < fullSteps; offset++) {
                    double normDist = (offset + 0.5) / halfH;
                    int clr = PickPalette(palette, normDist);
                    int upRow = midRow - offset;
                    int downRow = midRow + offset;

                    for (int dx = 0; dx < barWidth; dx++) {
                        if (upRow >= 0) {
                            canvas.SetCell(upRow, colBase + dx, '\u2588', clr, -1);
                        }
                        if (downRow < h) {
                            canvas.SetCell(downRow, colBase + dx, '\u2588', clr, -1);
                        }
                    }
                }

                if (half) {
                    double normDist = (fullSteps + 0.5) / halfH;
                    int clr = PickPalette(palette, normDist);
                    int upTip = midRow - fullSteps;
                    int downTip = midRow + fullSteps;

                    for (int dx = 0; dx < barWidth; dx++) {
                        if (upTip >= 0) {
                            canvas.SetCell(upTip, colBase + dx, '\u2584', clr, -1);
                        }
                        if (downTip < h) {
                            canvas.SetCell(downTip, colBase + dx, '\u2580', clr, -1);
                        }
                    }
                }
            }
        }

        public void RenderOscilloscope(NativeVisualizerCanvas canvas, float[] waveform, float[] metrics, int[] palette, int axisColor) {
            if (canvas == null || waveform == null || waveform.Length == 0) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            int cellCount = w * h;
            int pixelW = w * 2;
            int pixelH = h * 4;
            double bass = (metrics != null && metrics.Length >= 3) ? metrics[2] : 0.0;

            if (_maskBuffer.Length != cellCount) {
                _maskBuffer = new int[cellCount];
            } else {
                Array.Clear(_maskBuffer, 0, cellCount);
            }

            if (_colColors.Length != w) {
                _colColors = new int[w];
            }

            int baseClr = PickPalette(palette, bass);
            Array.Fill(_colColors, baseClr);

            int prevPy = (int)Math.Floor((pixelH - 1) / 2.0);
            double pxDenom = Math.Max(1, pixelW - 1);
            int waveLast = waveform.Length - 1;

            for (int px = 0; px < pixelW; px++) {
                int waveIdx = Math.Clamp((int)Math.Floor((px / pxDenom) * waveLast), 0, waveLast);
                double sample = Math.Clamp((double)waveform[waveIdx], -1.0, 1.0);
                int py = Math.Clamp((int)Math.Round((1.0 - ((sample + 1.0) * 0.5)) * (pixelH - 1)), 0, pixelH - 1);
                int cellCol = px >> 1;
                int subX = px & 1;

                if (Math.Abs(sample) > 0.25) {
                    _colColors[cellCol] = PickPalette(palette, Math.Min(1.0, (Math.Abs(sample) * 0.7) + (bass * 0.4)));
                }

                if (px == 0) {
                    prevPy = py;
                }

                int yStart = Math.Min(prevPy, py);
                int yEnd = Math.Max(prevPy, py);

                for (int y = yStart; y <= yEnd; y++) {
                    int cellRow = y >> 2;
                    int subY = y & 3;
                    int bit = (subX == 0) ? LeftBits[subY] : RightBits[subY];
                    _maskBuffer[(cellRow * w) + cellCol] |= bit;
                }

                prevPy = py;
            }

            canvas.ClearFrame();
            int midRow = (int)Math.Floor(h / 2.0);
            int safeAxis = (axisColor >= 0) ? axisColor : 0x2F4F4F;

            for (int r = 0; r < h; r++) {
                int rowBase = r * w;
                for (int c = 0; c < w; c++) {
                    int mask = _maskBuffer[rowBase + c];
                    if (mask != 0) {
                        canvas.SetCell(r, c, (char)(0x2800 + mask), _colColors[c], -1);
                    } else if (r == midRow) {
                        canvas.SetCell(r, c, '\u2500', safeAxis, -1);
                    }
                }
            }
        }

        private void EnsureRadialGeometry(int w, int h) {
            if (_radialW == w && _radialH == h) {
                return;
            }

            _radialW = w;
            _radialH = h;
            int total = w * h;
            _cellRadiusNorm = new double[total];
            _cellAngles = new double[total];

            double cx = (w - 1) / 2.0;
            double cy = (h - 1) / 2.0;
            double maxRadius = Math.Max(4.0, Math.Min(cx, cy * 2.0));

            for (int r = 0; r < h; r++) {
                double dy = (r - cy) * 2.0;
                int rBase = r * w;
                for (int c = 0; c < w; c++) {
                    double dx = c - cx;
                    double dist = Math.Sqrt((dx * dx) + (dy * dy));
                    int idx = rBase + c;
                    _cellRadiusNorm[idx] = Math.Min(1.25, dist / maxRadius);
                    _cellAngles[idx] = Math.Atan2(dy, dx);
                }
            }
        }

        public void RenderRadialPulse(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            EnsureRadialGeometry(w, h);

            double bass = (metrics != null && metrics.Length >= 3) ? metrics[2] : 0.0;
            double mid = (metrics != null && metrics.Length >= 4) ? metrics[3] : 0.0;
            double treble = (metrics != null && metrics.Length >= 5) ? metrics[4] : 0.0;
            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);

            _phase += dt * (2.2 + (bass * 6.5));
            int specLen = (spectrum != null) ? spectrum.Length : 0;
            int specLast = Math.Max(0, specLen - 1);

            canvas.ClearFrame();

            int total = w * h;
            double ringFreq = 10.0 + (bass * 6.0);
            double rayPhase = _phase * 0.45;
            double glyphScale = DensityGlyphs.Length - 0.01;

            for (int idx = 0; idx < total; idx++) {
                double rNorm = _cellRadiusNorm[idx];
                if (rNorm > 1.05) {
                    continue;
                }

                double angle = _cellAngles[idx];
                double ring = 0.5 + (0.5 * Math.Sin((rNorm * ringFreq) - _phase));
                double ray = 0.5 + (0.5 * Math.Cos((angle * 8.0) + rayPhase));
                double specE = 0.0;

                if (specLen > 0) {
                    int binIdx = Math.Clamp((int)Math.Floor(rNorm * specLast), 0, specLast);
                    specE = spectrum[binIdx];
                }

                double falloff = Math.Max(0.0, 1.0 - (rNorm * 0.72));
                double energyMix = (rNorm < 0.35)
                    ? (0.4 + (bass * 0.9))
                    : ((rNorm < 0.72) ? (0.25 + (mid * 0.85)) : (0.15 + (treble * 0.9)));
                double intensity = ((ring * 0.55) + (ray * 0.25) + (specE * 0.45)) * energyMix * falloff;
                double clamped = Math.Clamp(intensity, 0.0, 1.0);
                int glyphIdx = (int)Math.Floor(clamped * glyphScale);

                if (glyphIdx <= 0) {
                    continue;
                }

                canvas.CurrChar[idx] = DensityGlyphs[glyphIdx];
                canvas.CurrFg[idx] = PickPalette(palette, clamped);
            }
        }

        public void RenderWaterfall(NativeVisualizerCanvas canvas, float[] spectrum, int[] palette) {
            if (canvas == null || spectrum == null || spectrum.Length == 0) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            int pixelH = h * 2;

            if (_wfRows != pixelH || _wfCols != w) {
                _wfRows = pixelH;
                _wfCols = w;
                _wfHeadRow = 0;
                _wfHistory = new float[pixelH * w];
            }

            int writeBase = _wfHeadRow * w;
            int specLast = spectrum.Length - 1;
            double wDenom = Math.Max(1, w - 1);

            for (int c = 0; c < w; c++) {
                int specIdx = Math.Clamp((int)Math.Floor((c / wDenom) * specLast), 0, specLast);
                _wfHistory[writeBase + c] = Math.Clamp(spectrum[specIdx], 0.0f, 1.0f);
            }

            _wfHeadRow = (_wfHeadRow + 1) % pixelH;
            canvas.ClearFrame();

            for (int r = 0; r < h; r++) {
                int topPhys = (_wfHeadRow + (r * 2)) % pixelH;
                int botPhys = (_wfHeadRow + (r * 2) + 1) % pixelH;
                int topBase = topPhys * w;
                int botBase = botPhys * w;

                for (int c = 0; c < w; c++) {
                    double topV = _wfHistory[topBase + c];
                    double botV = _wfHistory[botBase + c];

                    if (topV < 0.04 && botV < 0.04) {
                        continue;
                    }

                    canvas.SetCell(r, c, '\u2580', PickPalette(palette, topV), PickPalette(palette, botV));
                }
            }
        }
    }

    public sealed class NativeHttpDownloadJob {
        private readonly CancellationTokenSource _cts;
        private long _bytesReceived;
        private long _totalBytes;
        private volatile bool _isCompleted;
        private volatile bool _isSucceeded;
        private volatile bool _isCanceled;
        private string _errorMessage;
        private readonly string _destPath;
        private readonly string _partPath;

        public NativeHttpDownloadJob(HttpClient client, string url, string destPath, CancellationTokenSource cts) {
            _destPath = destPath ?? string.Empty;
            _partPath = _destPath + ".part";
            _cts = cts ?? new CancellationTokenSource();
            _bytesReceived = 0;
            _totalBytes = -1;
            _isCompleted = false;
            _isSucceeded = false;
            _isCanceled = false;
            _errorMessage = string.Empty;

            Task.Run(async () => await ExecuteAsync(client, url));
        }

        public long BytesReceived { get { return Interlocked.Read(ref _bytesReceived); } }
        public long TotalBytes { get { return Interlocked.Read(ref _totalBytes); } }
        public bool IsCompleted { get { return _isCompleted; } }
        public bool IsSucceeded { get { return _isSucceeded; } }
        public bool IsCanceled { get { return _isCanceled; } }
        public string ErrorMessage { get { return _errorMessage ?? string.Empty; } }
        public string DestinationPath { get { return _destPath; } }
        public string PartPath { get { return _partPath; } }

        public int PercentComplete {
            get {
                long total = TotalBytes;
                long rec = BytesReceived;
                if (total <= 0) {
                    return 0;
                }
                int pct = (int)((rec * 100L) / total);
                return Math.Clamp(pct, 0, 100);
            }
        }

        public void Cancel() {
            try {
                _cts.Cancel();
            } catch {
            }
        }

        private async Task ExecuteAsync(HttpClient client, string url) {
            try {
                string dir = Path.GetDirectoryName(_destPath);
                if (!string.IsNullOrEmpty(dir) && !Directory.Exists(dir)) {
                    Directory.CreateDirectory(dir);
                }

                if (File.Exists(_partPath)) {
                    File.Delete(_partPath);
                }

                using (HttpResponseMessage resp = await client.GetAsync(url, HttpCompletionOption.ResponseHeadersRead, _cts.Token).ConfigureAwait(false)) {
                    resp.EnsureSuccessStatusCode();
                    if (resp.Content.Headers.ContentLength.HasValue) {
                        Interlocked.Exchange(ref _totalBytes, resp.Content.Headers.ContentLength.Value);
                    }

                    using (Stream netStream = await resp.Content.ReadAsStreamAsync(_cts.Token).ConfigureAwait(false))
                    using (FileStream fs = new FileStream(_partPath, FileMode.Create, FileAccess.Write, FileShare.None, 65536, true)) {
                        byte[] buf = new byte[65536];
                        while (true) {
                            int read = await netStream.ReadAsync(buf, 0, buf.Length, _cts.Token).ConfigureAwait(false);
                            if (read <= 0) {
                                break;
                            }
                            await fs.WriteAsync(buf, 0, read, _cts.Token).ConfigureAwait(false);
                            Interlocked.Add(ref _bytesReceived, read);
                        }
                        await fs.FlushAsync(_cts.Token).ConfigureAwait(false);
                    }
                }

                if (File.Exists(_destPath)) {
                    File.Delete(_destPath);
                }
                File.Move(_partPath, _destPath);
                _isSucceeded = true;
            } catch (OperationCanceledException) {
                _isCanceled = true;
                _errorMessage = "Download canceled.";
                CleanupPartFile();
            } catch (Exception ex) {
                _errorMessage = ex.Message;
                CleanupPartFile();
            } finally {
                _isCompleted = true;
            }
        }

        private void CleanupPartFile() {
            try {
                if (!string.IsNullOrEmpty(_partPath) && File.Exists(_partPath)) {
                    File.Delete(_partPath);
                }
            } catch {
            }
        }
    }

    public sealed class TerminalGraphicsCapabilities {
        public string Protocol { get; set; }
        public int CellWidthPx { get; set; }
        public int CellHeightPx { get; set; }
        public bool SupportsKgp { get; set; }
        public bool SupportsSixel { get; set; }
        public string RawProbeResponse { get; set; }
    }

    public sealed class NativeTerminalGraphics {
        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);

        [StructLayout(LayoutKind.Explicit, Size = 20)]
        internal struct ConsoleInputRecord {
            [FieldOffset(0)]  public ushort EventType;
            [FieldOffset(4)]  public int bKeyDown;
            [FieldOffset(8)]  public ushort wRepeatCount;
            [FieldOffset(10)] public ushort wVirtualKeyCode;
            [FieldOffset(12)] public ushort wVirtualScanCode;
            [FieldOffset(14)] public char UnicodeChar;
            [FieldOffset(16)] public uint dwControlKeyState;
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool FlushConsoleInputBuffer(IntPtr hConsoleInput);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool GetNumberOfConsoleInputEvents(IntPtr hConsoleInput, out uint lpcNumberOfEvents);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        private static extern bool ReadConsoleInputW(IntPtr hConsoleInput, [Out] ConsoleInputRecord[] lpBuffer, uint nLength, out uint lpNumberOfEventsRead);

        public static TerminalGraphicsCapabilities ParseProbeResponse(string raw) {
            TerminalGraphicsCapabilities caps = new TerminalGraphicsCapabilities {
                Protocol = "HalfBlock",
                CellWidthPx = 8,
                CellHeightPx = 16,
                SupportsKgp = false,
                SupportsSixel = false,
                RawProbeResponse = raw ?? string.Empty
            };

            if (string.IsNullOrEmpty(raw)) {
                return caps;
            }

            if (raw.Contains("\x1b_Gi=31") && raw.Contains("OK")) {
                caps.SupportsKgp = true;
            }

            Match cellMatch = Regex.Match(raw, @"\x1b\[6;(\d+);(\d+)t");
            if (cellMatch.Success) {
                int ch;
                int cw;
                if (int.TryParse(cellMatch.Groups[1].Value, out ch) && ch >= 6 && ch <= 96) {
                    caps.CellHeightPx = ch;
                }
                if (int.TryParse(cellMatch.Groups[2].Value, out cw) && cw >= 4 && cw <= 64) {
                    caps.CellWidthPx = cw;
                }
            }

            Match daMatch = Regex.Match(raw, @"\x1b\[\?([0-9;]+)c");
            if (daMatch.Success) {
                string[] attrs = daMatch.Groups[1].Value.Split(';');
                for (int i = 0; i < attrs.Length; i++) {
                    if (attrs[i] == "4") {
                        caps.SupportsSixel = true;
                        break;
                    }
                }
            }

            if (caps.SupportsKgp) {
                caps.Protocol = "KittyGraphics";
            } else if (caps.SupportsSixel) {
                caps.Protocol = "Sixel";
            } else {
                caps.Protocol = "HalfBlock";
            }

            return caps;
        }

        public static TerminalGraphicsCapabilities ProbeCapabilities() {
            TerminalGraphicsCapabilities fallback = new TerminalGraphicsCapabilities {
                Protocol = "HalfBlock",
                CellWidthPx = 8,
                CellHeightPx = 16,
                SupportsKgp = false,
                SupportsSixel = false,
                RawProbeResponse = string.Empty
            };

            try {
                if (Console.IsInputRedirected || Console.IsOutputRedirected) {
                    return fallback;
                }

                IntPtr hOut = NativeImports.GetStdHandle(-11);
                IntPtr hIn = NativeImports.GetStdHandle(-10);
                uint origOutMode = 0;
                uint origInMode = 0;
                bool hasOutMode = GetConsoleMode(hOut, out origOutMode);
                bool hasInMode = GetConsoleMode(hIn, out origInMode);

                try {
                    if (hasOutMode) {
                        SetConsoleMode(hOut, origOutMode | 0x0004u);
                    }
                    if (hasInMode) {
                        uint newIn = (origInMode | 0x0200u) & ~(0x0001u | 0x0002u | 0x0004u);
                        SetConsoleMode(hIn, newIn);
                    }

                    FlushConsoleInputBuffer(hIn);

                    string probe = "\x1b_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\x1b\\\x1b[16t\x1b[c";
                    char[] buf = probe.ToCharArray();
                    uint written;
                    NativeImports.WriteConsoleW(hOut, buf, (uint)buf.Length, out written, IntPtr.Zero);

                    StringBuilder sb = new StringBuilder(256);
                    ConsoleInputRecord[] records = new ConsoleInputRecord[64];
                    long deadlineTicks = DateTime.UtcNow.AddMilliseconds(250).Ticks;
                    bool sawDa1 = false;

                    while (DateTime.UtcNow.Ticks < deadlineTicks && !sawDa1) {
                        uint pending = 0;
                        if (GetNumberOfConsoleInputEvents(hIn, out pending) && pending > 0) {
                            uint toRead = Math.Min(pending, (uint)records.Length);
                            uint numRead = 0;
                            if (ReadConsoleInputW(hIn, records, toRead, out numRead) && numRead > 0) {
                                for (uint i = 0; i < numRead; i++) {
                                    if (records[i].EventType == 1 && records[i].bKeyDown != 0 && records[i].UnicodeChar != '\0') {
                                        char ch = records[i].UnicodeChar;
                                        sb.Append(ch);
                                        if (ch == 'c' && sb.ToString().Contains("\x1b[?")) {
                                            sawDa1 = true;
                                        }
                                    }
                                }
                            }
                        } else {
                            Thread.Sleep(5);
                        }
                    }

                    return ParseProbeResponse(sb.ToString());
                } finally {
                    if (hasOutMode) {
                        SetConsoleMode(hOut, origOutMode);
                    }
                    if (hasInMode) {
                        SetConsoleMode(hIn, origInMode);
                    }
                }
            } catch {
                return fallback;
            }
        }
    }

    internal sealed class NativeAacAdtsEncoder : IDisposable {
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
                    int hr = NativeImports.MFCreateMediaType(out outType);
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
                int hr = NativeImports.MFCreateMediaType(out inType);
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
                if (NativeImports.MFCreateSample(out inSample) < 0 || inSample == null) {
                    return outputs;
                }
                if (NativeImports.MFCreateMemoryBuffer((uint)byteCount, out inBuffer) < 0 || inBuffer == null) {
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
                            if (NativeImports.MFCreateSample(out allocatedSample) < 0 || allocatedSample == null) {
                                break;
                            }
                            if (NativeImports.MFCreateMemoryBuffer(_outputBufferSize, out allocatedBuf) < 0 || allocatedBuf == null) {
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

    public sealed class NativeRadioEngine : IDisposable {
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
        private const uint MF_SDK_VERSION = 0x00020070;

        private const int BroadcastSampleRate = 44100;
        private const int BroadcastChannels = 2;
        private const int AacFrameSamples = 1024;
        private const int AacFramePcmBytes = AacFrameSamples * BroadcastChannels * 2;
        private const int IcyMetaIntBytes = 16000;
        private const int MaxHttpHeaderBytes = 4096;
        private const int HeaderReadTimeoutMs = 5000;
        private const int ClientSendTimeoutMs = 2000;
        private const int MaxClientQueueBytes = 32768;

        private enum RadioCommandType {
            Load,
            Pause,
            Resume,
            Seek,
            Stop,
            StartBroadcast,
            StopBroadcast,
            Dispose
        }

        private sealed class RadioCommand {
            public RadioCommandType Type;
            public string FilePath;
            public string Title;
            public int SeekMs;
            public string BindAddress;
            public int Port;
            public int BitrateKbps;
            public int MaxListeners;
            public string MountPath;
            public string StationName;
            public bool EnableWebPlayer;
            public bool Result;
            public string ErrorMessage;
            public readonly ManualResetEventSlim Done = new ManualResetEventSlim(false);
        }

        private sealed class ListenerClient : IDisposable {
            public readonly int Id;
            public readonly TcpClient Tcp;
            public readonly NetworkStream Stream;
            public readonly bool WantsIcyMeta;
            public readonly string RemoteEndpoint;
            public readonly long ConnectedUtcTicks;
            public readonly ConcurrentQueue<byte[]> Queue = new ConcurrentQueue<byte[]>();
            public readonly SemaphoreSlim DataSignal = new SemaphoreSlim(0);
            public readonly CancellationTokenSource Cts = new CancellationTokenSource();
            public int QueuedBytes;
            public int BytesSinceMeta;
            public string LastSentTitle = string.Empty;
            public volatile bool Closed;

            public ListenerClient(int id, TcpClient tcp, NetworkStream stream, bool wantsIcyMeta) {
                Id = id;
                Tcp = tcp;
                Stream = stream;
                WantsIcyMeta = wantsIcyMeta;
                ConnectedUtcTicks = DateTime.UtcNow.Ticks;
                string remote = "unknown";
                try {
                    IPEndPoint ep = (tcp != null && tcp.Client != null) ? (tcp.Client.RemoteEndPoint as IPEndPoint) : null;
                    if (ep != null && ep.Address != null) {
                        IPAddress addr = ep.Address.IsIPv4MappedToIPv6 ? ep.Address.MapToIPv4() : ep.Address;
                        remote = addr.ToString();
                    }
                } catch {
                    remote = "unknown";
                }
                RemoteEndpoint = remote;
            }

            public void Dispose() {
                if (Closed) {
                    return;
                }
                Closed = true;
                try { Cts.Cancel(); } catch { }
                try { DataSignal.Release(); } catch { }
                try { Stream.Close(); } catch { }
                try { Tcp.Close(); } catch { }
                try { Cts.Dispose(); } catch { }
                try { DataSignal.Dispose(); } catch { }
            }
        }

        private readonly EqualizerDsp _dsp = new EqualizerDsp();
        private readonly object _cmdLock = new object();
        private readonly Queue<RadioCommand> _cmdQueue = new Queue<RadioCommand>();
        private readonly AutoResetEvent _wakeEvent = new AutoResetEvent(false);
        private readonly Thread _workerThread;

        private volatile bool _disposed;
        private volatile bool _isOnAir;
        private volatile bool _isLoaded;
        private volatile bool _isPlaying;
        private volatile bool _isPaused;
        private volatile bool _hasTrackEnded;
        private volatile int _durationMs;
        private volatile int _positionMs;
        private volatile int _maxListeners = 5;
        private volatile int _bitrateKbps = 128;
        private volatile int _boundPort;
        private long _totalConnections;
        private long _droppedClients;
        private long _broadcastStartTickUtc;
        private int _peakListeners;
        private long _totalBytesSent;
        private readonly object _bwLock = new object();
        private long _bwWindowStartTicks;
        private long _bwWindowBytes;
        private volatile int _outboundKbps;
        private volatile int _audioFeedState;
        private volatile float _outputPeakLinear;
        private string _lastError = string.Empty;
        private string _streamTitle = string.Empty;
        private string _trackArtist = string.Empty;
        private string _trackTitle = string.Empty;
        private string _trackAlbum = string.Empty;
        private string _lastIcyTitleSent = string.Empty;
        private readonly object _titleLock = new object();

        private int _volumePercent = 100;
        private bool _isMuted;

        // WORKER-THREAD TRANSPORT STATE
        private bool _mfStarted;
        private IMFSourceReader _reader;
        private int _sourceChannels = 2;
        private int _sourceSampleRate = 44100;
        private bool _sourceIsFloat = true;
        private int _sourceBitsPerSample = 32;
        private bool _endOfStream;
        private long _seekBaseMs;
        private long _playedFrames;
        private float[] _pendingFloat = new float[0];
        private int _pendingFloatOffset;
        private int _pendingFloatCount;
        private readonly float[] _frameFloat = new float[AacFrameSamples * BroadcastChannels];
        private readonly byte[] _framePcm = new byte[AacFramePcmBytes];
        private readonly byte[] _silencePcm = new byte[AacFramePcmBytes];

        // BROADCAST SERVER STATE
        private NativeAacAdtsEncoder _encoder;
        private TcpListener _listener;
        private CancellationTokenSource _serverCts;
        private Task _acceptTask;
        private readonly object _listenersLock = new object();
        private readonly List<ListenerClient> _listeners = new List<ListenerClient>();
        private int _nextListenerId;
        private string _mountPath = "/stream";
        private string _stationName = "PSBoombox Radio";
        private bool _enableWebPlayer = true;
        private readonly object _assetLock = new object();
        private string _webHtmlTemplate = string.Empty;
        private byte[] _webLogoPng;
        private byte[] _webBgPng;
        private byte[] _webFontWoff2;

        public NativeRadioEngine() {
            _dsp.ConfigureFormat(BroadcastSampleRate, BroadcastChannels);
            _workerThread = new Thread(WorkerLoop);
            _workerThread.IsBackground = true;
            _workerThread.Name = "PSBoomboxRadioWorker";
            _workerThread.Start();
        }

        public bool IsOnAir { get { return _isOnAir; } }
        public bool IsLoaded { get { return _isLoaded; } }
        public bool IsPlaying { get { return _isPlaying; } }
        public bool IsPaused { get { return _isPaused; } }
        public bool HasTrackEnded { get { return _hasTrackEnded; } }
        public int DurationMs { get { return _durationMs; } }
        public int PositionMs { get { return _positionMs; } }
        public int MaxListeners { get { return _maxListeners; } }
        public int BitrateKbps { get { return _bitrateKbps; } }
        public int BoundPort { get { return _boundPort; } }
        public long TotalConnections { get { return Interlocked.Read(ref _totalConnections); } }
        public long DroppedClients { get { return Interlocked.Read(ref _droppedClients); } }
        public int PeakListenerCount { get { return Volatile.Read(ref _peakListeners); } }
        public long TotalBytesSent { get { return Interlocked.Read(ref _totalBytesSent); } }
        public string LastError { get { return _lastError ?? string.Empty; } }
        public int MaxClientQueueCapacityBytes { get { return MaxClientQueueBytes; } }
        public string CurrentStreamTitle { get { return GetStreamTitleSnapshot(); } }

        public string LastIcyTitleSent {
            get {
                lock (_titleLock) {
                    return _lastIcyTitleSent ?? string.Empty;
                }
            }
        }

        public int OutboundKbps {
            get {
                if (!_isOnAir) {
                    return 0;
                }
                lock (_bwLock) {
                    if (_bwWindowStartTicks <= 0) {
                        return _outboundKbps;
                    }
                    double elapsedSec = (double)(DateTime.UtcNow.Ticks - _bwWindowStartTicks) / TimeSpan.TicksPerSecond;
                    if (elapsedSec >= 1.5 && _bwWindowBytes == 0) {
                        _outboundKbps = 0;
                    } else if (elapsedSec >= 0.5 && _bwWindowBytes > 0) {
                        int liveRate = (int)Math.Round((_bwWindowBytes * 8.0) / (elapsedSec * 1000.0));
                        if (elapsedSec >= 1.0) {
                            _outboundKbps = liveRate;
                            _bwWindowStartTicks = DateTime.UtcNow.Ticks;
                            _bwWindowBytes = 0;
                        } else {
                            return liveRate;
                        }
                    }
                    return _outboundKbps;
                }
            }
        }

        public string AudioFeedState {
            get {
                if (!_isOnAir) {
                    return "Off-Air";
                }
                int state = _audioFeedState;
                if (state == 3) return "Audio";
                if (state == 2) return "Muted";
                return "Silence";
            }
        }

        public float OutputPeakLinear {
            get {
                return _isOnAir ? _outputPeakLinear : 0.0f;
            }
        }

        public double OutputPeakDbfs {
            get {
                float linear = OutputPeakLinear;
                if (linear <= 0.0001f) {
                    return -60.0;
                }
                return Math.Clamp(20.0 * Math.Log10(linear), -60.0, 0.0);
            }
        }

        public int IcyListenerCount {
            get {
                lock (_listenersLock) {
                    int count = 0;
                    for (int i = 0; i < _listeners.Count; i++) {
                        if (!_listeners[i].Closed && _listeners[i].WantsIcyMeta) {
                            count++;
                        }
                    }
                    return count;
                }
            }
        }

        public int MaxClientQueuedBytes {
            get {
                lock (_listenersLock) {
                    int maxQ = 0;
                    for (int i = 0; i < _listeners.Count; i++) {
                        if (!_listeners[i].Closed && _listeners[i].QueuedBytes > maxQ) {
                            maxQ = _listeners[i].QueuedBytes;
                        }
                    }
                    return maxQ;
                }
            }
        }

        public string[] GetConnectedClientSummaries() {
            long nowTicks = DateTime.UtcNow.Ticks;
            lock (_listenersLock) {
                List<string> list = new List<string>(_listeners.Count);
                for (int i = 0; i < _listeners.Count; i++) {
                    ListenerClient client = _listeners[i];
                    if (client.Closed) {
                        continue;
                    }
                    long sec = Math.Max(0L, (nowTicks - client.ConnectedUtcTicks) / TimeSpan.TicksPerSecond);
                    TimeSpan span = TimeSpan.FromSeconds(sec);
                    string durStr = (span.TotalHours >= 1.0)
                        ? string.Format("{0:D2}:{1:D2}:{2:D2}", (int)span.TotalHours, span.Minutes, span.Seconds)
                        : string.Format("{0:D2}:{1:D2}", span.Minutes, span.Seconds);
                    string icySuffix = client.WantsIcyMeta ? " [ICY]" : string.Empty;
                    list.Add(client.RemoteEndpoint + " (" + durStr + ")" + icySuffix);
                }
                return list.ToArray();
            }
        }

        private void RecordOutboundBytes(int byteCount) {
            if (byteCount <= 0) {
                return;
            }
            Interlocked.Add(ref _totalBytesSent, byteCount);
            long nowTicks = DateTime.UtcNow.Ticks;
            lock (_bwLock) {
                if (_bwWindowStartTicks <= 0) {
                    _bwWindowStartTicks = nowTicks;
                }
                _bwWindowBytes += byteCount;
                double elapsedSec = (double)(nowTicks - _bwWindowStartTicks) / TimeSpan.TicksPerSecond;
                if (elapsedSec >= 1.0) {
                    _outboundKbps = (int)Math.Round((_bwWindowBytes * 8.0) / (elapsedSec * 1000.0));
                    _bwWindowStartTicks = nowTicks;
                    _bwWindowBytes = 0;
                }
            }
        }

        public int ActiveListenerCount {
            get {
                lock (_listenersLock) {
                    return _listeners.Count;
                }
            }
        }

        public int UptimeSeconds {
            get {
                if (!_isOnAir) {
                    return 0;
                }
                long start = Interlocked.Read(ref _broadcastStartTickUtc);
                if (start <= 0) {
                    return 0;
                }
                long elapsedTicks = DateTime.UtcNow.Ticks - start;
                return (int)Math.Max(0, elapsedTicks / TimeSpan.TicksPerSecond);
            }
        }

        public string StreamHealth {
            get {
                if (!_isOnAir) {
                    return string.IsNullOrEmpty(_lastError) ? "Off-Air" : "Error";
                }
                if (Interlocked.Read(ref _droppedClients) > 0) {
                    return "Degraded";
                }
                return "Healthy";
            }
        }

        public static string GetPreferredLanIPv4() {
            try {
                NetworkInterface[] nics = NetworkInterface.GetAllNetworkInterfaces();
                string fallback = string.Empty;
                for (int i = 0; i < nics.Length; i++) {
                    NetworkInterface nic = nics[i];
                    if (nic.OperationalStatus != OperationalStatus.Up) {
                        continue;
                    }
                    if (nic.NetworkInterfaceType == NetworkInterfaceType.Loopback || nic.NetworkInterfaceType == NetworkInterfaceType.Tunnel) {
                        continue;
                    }
                    IPInterfaceProperties props = nic.GetIPProperties();
                    if (props == null) {
                        continue;
                    }
                    for (int a = 0; a < props.UnicastAddresses.Count; a++) {
                        UnicastIPAddressInformation addr = props.UnicastAddresses[a];
                        if (addr.Address.AddressFamily != AddressFamily.InterNetwork || IPAddress.IsLoopback(addr.Address)) {
                            continue;
                        }
                        string ip = addr.Address.ToString();
                        if (ip.StartsWith("169.254.", StringComparison.Ordinal)) {
                            continue;
                        }
                        if (props.GatewayAddresses != null && props.GatewayAddresses.Count > 0) {
                            return ip;
                        }
                        if (string.IsNullOrEmpty(fallback)) {
                            fallback = ip;
                        }
                    }
                }
                if (!string.IsNullOrEmpty(fallback)) {
                    return fallback;
                }
            } catch {
                // FALL BACK TO LOOPBACK
            }
            return "127.0.0.1";
        }

        public void SetVolume(int percent, bool muted) {
            Volatile.Write(ref _volumePercent, Math.Clamp(percent, 0, 100));
            _isMuted = muted;
        }

        public void ConfigureWebAssets(string htmlTemplate, byte[] logoPng, byte[] bgPng, byte[] fontWoff2) {
            lock (_assetLock) {
                _webHtmlTemplate = htmlTemplate ?? string.Empty;
                _webLogoPng = (logoPng != null && logoPng.Length > 0) ? logoPng : null;
                _webBgPng = (bgPng != null && bgPng.Length > 0) ? bgPng : null;
                _webFontWoff2 = (fontWoff2 != null && fontWoff2.Length > 0) ? fontWoff2 : null;
            }
        }

        public void SetEqualizerState(bool enabled, double preampDb, double[] bandGainsDb) {
            _dsp.SetParameters(enabled, preampDb, bandGainsDb);
        }

        public void SetStreamTitle(string title) {
            lock (_titleLock) {
                _streamTitle = (title ?? string.Empty).Trim();
                if (string.IsNullOrEmpty(_streamTitle)) {
                    _trackArtist = string.Empty;
                    _trackTitle = string.Empty;
                    _trackAlbum = string.Empty;
                }
            }
        }

        public void SetStreamTrackMetadata(string streamTitle, string artist, string title, string album) {
            lock (_titleLock) {
                _streamTitle = (streamTitle ?? string.Empty).Trim();
                _trackArtist = (artist ?? string.Empty).Trim();
                _trackTitle = (title ?? string.Empty).Trim();
                _trackAlbum = (album ?? string.Empty).Trim();
            }
        }

        private string GetStreamTitleSnapshot() {
            lock (_titleLock) {
                return _streamTitle ?? string.Empty;
            }
        }

        private void GetStreamTrackMetadataSnapshot(out string streamTitle, out string artist, out string title, out string album) {
            lock (_titleLock) {
                streamTitle = _streamTitle ?? string.Empty;
                artist = _trackArtist ?? string.Empty;
                title = _trackTitle ?? string.Empty;
                album = _trackAlbum ?? string.Empty;
            }
        }

        public bool LoadAndPlay(string filePath, string streamTitle) {
            if (_disposed) {
                _lastError = "Radio engine has been disposed.";
                return false;
            }
            RadioCommand cmd = new RadioCommand {
                Type = RadioCommandType.Load,
                FilePath = filePath,
                Title = streamTitle ?? string.Empty
            };
            EnqueueAndWait(cmd, 8000);
            if (!cmd.Result) {
                _lastError = cmd.ErrorMessage ?? "Unable to load track for Radio Mode.";
            }
            return cmd.Result;
        }

        public bool Pause() {
            if (_disposed) return false;
            RadioCommand cmd = new RadioCommand { Type = RadioCommandType.Pause };
            EnqueueAndWait(cmd, 3000);
            return cmd.Result;
        }

        public bool Resume() {
            if (_disposed) return false;
            RadioCommand cmd = new RadioCommand { Type = RadioCommandType.Resume };
            EnqueueAndWait(cmd, 3000);
            return cmd.Result;
        }

        public bool Seek(int targetMs) {
            if (_disposed) return false;
            RadioCommand cmd = new RadioCommand { Type = RadioCommandType.Seek, SeekMs = targetMs };
            EnqueueAndWait(cmd, 4000);
            return cmd.Result;
        }

        public void Stop() {
            if (_disposed) return;
            RadioCommand cmd = new RadioCommand { Type = RadioCommandType.Stop };
            EnqueueAndWait(cmd, 3000);
        }

        public bool StartBroadcast(
            string bindAddress,
            int port,
            int bitrateKbps,
            int maxListeners,
            string mountPath,
            string stationName,
            bool enableWebPlayer
        ) {
            if (_disposed) {
                _lastError = "Radio engine has been disposed.";
                return false;
            }
            RadioCommand cmd = new RadioCommand {
                Type = RadioCommandType.StartBroadcast,
                BindAddress = string.IsNullOrWhiteSpace(bindAddress) ? "127.0.0.1" : bindAddress.Trim(),
                Port = (port == 0) ? 0 : Math.Clamp(port, 1024, 65535),
                BitrateKbps = (bitrateKbps == 96 || bitrateKbps == 128 || bitrateKbps == 192) ? bitrateKbps : 128,
                MaxListeners = Math.Clamp(maxListeners, 1, 50),
                MountPath = string.IsNullOrWhiteSpace(mountPath) ? "/stream" : mountPath.Trim(),
                StationName = string.IsNullOrWhiteSpace(stationName) ? "PSBoombox Radio" : stationName.Trim(),
                EnableWebPlayer = enableWebPlayer
            };
            EnqueueAndWait(cmd, 5000);
            if (!cmd.Result) {
                _lastError = cmd.ErrorMessage ?? "Unable to start Radio broadcast.";
            }
            return cmd.Result;
        }

        public void StopBroadcast() {
            if (_disposed) return;
            RadioCommand cmd = new RadioCommand { Type = RadioCommandType.StopBroadcast };
            EnqueueAndWait(cmd, 4000);
        }

        public void Dispose() {
            if (_disposed) {
                return;
            }
            _disposed = true;
            RadioCommand cmd = new RadioCommand { Type = RadioCommandType.Dispose };
            lock (_cmdLock) {
                _cmdQueue.Enqueue(cmd);
            }
            _wakeEvent.Set();
            if (!_workerThread.Join(3000)) {
                try {
                    cmd.Done.Wait(500);
                } catch {
                    // IGNORE SHUTDOWN WAIT ERRORS
                }
            }
            _wakeEvent.Dispose();
        }

        private void EnqueueAndWait(RadioCommand cmd, int timeoutMs) {
            lock (_cmdLock) {
                _cmdQueue.Enqueue(cmd);
            }
            _wakeEvent.Set();
            if (!cmd.Done.Wait(timeoutMs)) {
                cmd.Result = false;
                cmd.ErrorMessage = "Radio worker command timed out.";
            }
        }

        private void WorkerLoop() {
            NativeImports.CoInitializeEx(IntPtr.Zero, 0);
            int mfHr = NativeImports.MFStartup(MF_SDK_VERSION, 0);
            _mfStarted = (mfHr >= 0);

            Stopwatch clock = Stopwatch.StartNew();
            const double framePeriodSec = (double)AacFrameSamples / (double)BroadcastSampleRate;
            double nextTickSec = clock.Elapsed.TotalSeconds;
            bool exitLoop = false;

            while (!exitLoop) {
                RadioCommand cmd = null;
                lock (_cmdLock) {
                    if (_cmdQueue.Count > 0) {
                        cmd = _cmdQueue.Dequeue();
                    }
                }

                if (cmd != null) {
                    switch (cmd.Type) {
                        case RadioCommandType.Load:
                            cmd.Result = ExecuteLoad(cmd.FilePath, cmd.Title, out cmd.ErrorMessage);
                            cmd.Done.Set();
                            break;
                        case RadioCommandType.Pause:
                            cmd.Result = ExecutePause();
                            cmd.Done.Set();
                            break;
                        case RadioCommandType.Resume:
                            cmd.Result = ExecuteResume();
                            cmd.Done.Set();
                            break;
                        case RadioCommandType.Seek:
                            cmd.Result = ExecuteSeek(cmd.SeekMs);
                            cmd.Done.Set();
                            break;
                        case RadioCommandType.Stop:
                            ExecuteStopTransport();
                            cmd.Result = true;
                            cmd.Done.Set();
                            break;
                        case RadioCommandType.StartBroadcast:
                            cmd.Result = ExecuteStartBroadcast(
                                cmd.BindAddress,
                                cmd.Port,
                                cmd.BitrateKbps,
                                cmd.MaxListeners,
                                cmd.MountPath,
                                cmd.StationName,
                                cmd.EnableWebPlayer,
                                out cmd.ErrorMessage
                            );
                            nextTickSec = clock.Elapsed.TotalSeconds;
                            cmd.Done.Set();
                            break;
                        case RadioCommandType.StopBroadcast:
                            ExecuteStopBroadcast();
                            cmd.Result = true;
                            cmd.Done.Set();
                            break;
                        case RadioCommandType.Dispose:
                            ExecuteStopBroadcast();
                            ExecuteStopTransport();
                            cmd.Result = true;
                            cmd.Done.Set();
                            exitLoop = true;
                            break;
                    }
                    continue;
                }

                bool activeTickNeeded = _isOnAir || (_isPlaying && !_isPaused);
                if (!activeTickNeeded) {
                    _wakeEvent.WaitOne(50);
                    nextTickSec = clock.Elapsed.TotalSeconds;
                    continue;
                }

                double nowSec = clock.Elapsed.TotalSeconds;
                if (nowSec < nextTickSec) {
                    int sleepMs = (int)Math.Floor((nextTickSec - nowSec) * 1000.0);
                    if (sleepMs > 0) {
                        _wakeEvent.WaitOne(Math.Min(sleepMs, 20));
                        continue;
                    }
                }

                // CLAMP CLOCK DRIFT SO CATCH-UP BURSTS NEVER FLOOD CLIENTS
                if ((nowSec - nextTickSec) > (framePeriodSec * 6.0)) {
                    nextTickSec = nowSec;
                }

                try {
                    PumpRadioFrame();
                } catch (Exception ex) {
                    _lastError = ex.Message;
                }
                nextTickSec += framePeriodSec;
            }

            if (_mfStarted) {
                NativeImports.MFShutdown();
                _mfStarted = false;
            }
        }

        private bool ConfigureRadioReaderOutput(IMFSourceReader reader, uint requestedSampleRate, out int sourceChannels, out int sampleRate, out bool isFloat, out int bitsPerSample, out string errorMsg) {
            sourceChannels = 2;
            sampleRate = BroadcastSampleRate;
            isFloat = true;
            bitsPerSample = 32;
            errorMsg = string.Empty;

            bool configured = false;
            int lastHr = 0;
            Guid[] subTypes = new Guid[] { MFAudioFormat_Float, MFAudioFormat_PCM };

            for (int attempt = 0; attempt < subTypes.Length; attempt++) {
                IMFAttributes targetType = null;
                try {
                    int hr = NativeImports.MFCreateMediaType(out targetType);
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
                    targetType.SetUINT32(MF_MT_AUDIO_NUM_CHANNELS, 2u);

                    lastHr = reader.SetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO_STREAM, IntPtr.Zero, targetType);
                    if (lastHr >= 0) {
                        configured = true;
                        break;
                    }
                } finally {
                    if (targetType != null) Marshal.ReleaseComObject(targetType);
                }
            }

            if (!configured && requestedSampleRate > 0) {
                return ConfigureRadioReaderOutput(reader, 0, out sourceChannels, out sampleRate, out isFloat, out bitsPerSample, out errorMsg);
            }

            if (!configured) {
                errorMsg = string.Format("SetCurrentMediaType failed (0x{0:X8}).", lastHr);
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
                uint sr = BroadcastSampleRate;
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

        private bool ExecuteLoad(string filePath, string streamTitle, out string errorMsg) {
            errorMsg = string.Empty;
            ExecuteStopTransport();

            if (!_mfStarted) {
                errorMsg = "Windows Media Foundation failed to initialize.";
                return false;
            }

            bool isRemoteUrl = !string.IsNullOrEmpty(filePath) &&
                (filePath.StartsWith("http://", StringComparison.OrdinalIgnoreCase) ||
                 filePath.StartsWith("https://", StringComparison.OrdinalIgnoreCase));

            if (string.IsNullOrEmpty(filePath) || (!isRemoteUrl && !File.Exists(filePath))) {
                errorMsg = "Audio file not found.";
                return false;
            }

            IMFSourceReader reader = null;
            try {
                int hr = NativeImports.MFCreateSourceReaderFromURL(filePath, IntPtr.Zero, out reader);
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

                if (!ConfigureRadioReaderOutput(reader, BroadcastSampleRate, out _sourceChannels, out _sourceSampleRate, out _sourceIsFloat, out _sourceBitsPerSample, out errorMsg)) {
                    return false;
                }

                int durationMs = 0;
                PropVariant durVar = new PropVariant();
                Guid durationKey = MF_PD_DURATION;
                if (reader.GetPresentationAttribute(MF_SOURCE_READER_MEDIASOURCE, ref durationKey, out durVar) >= 0) {
                    if (durVar.vt == 21) {
                        durationMs = (int)(durVar.uhVal / 10000UL);
                    } else if (durVar.vt == 20 && durVar.hVal > 0) {
                        durationMs = (int)(durVar.hVal / 10000L);
                    }
                }
                NativeImports.PropVariantClear(ref durVar);

                _reader = reader;
                reader = null;
                _dsp.ResetStates();
                _pendingFloatOffset = 0;
                _pendingFloatCount = 0;
                _endOfStream = false;
                _seekBaseMs = 0;
                _playedFrames = 0;
                _hasTrackEnded = false;
                _durationMs = durationMs;
                _positionMs = 0;
                _isLoaded = true;
                _isPaused = false;
                _isPlaying = true;
                _lastError = string.Empty;
                if (!string.IsNullOrWhiteSpace(streamTitle)) {
                    SetStreamTitle(streamTitle);
                }
                return true;
            } catch (Exception ex) {
                errorMsg = ex.Message;
                ExecuteStopTransport();
                return false;
            } finally {
                if (reader != null) Marshal.ReleaseComObject(reader);
            }
        }

        private void ExecuteStopTransport() {
            _isPlaying = false;
            _isPaused = false;
            _isLoaded = false;
            if (_reader != null) {
                Marshal.ReleaseComObject(_reader);
                _reader = null;
            }
            _pendingFloatOffset = 0;
            _pendingFloatCount = 0;
            _endOfStream = false;
            _seekBaseMs = 0;
            _playedFrames = 0;
            _positionMs = 0;
            _hasTrackEnded = false;
        }

        private bool ExecutePause() {
            if (!_isPlaying || _isPaused || !_isLoaded) {
                return false;
            }
            _isPaused = true;
            _isPlaying = false;
            return true;
        }

        private bool ExecuteResume() {
            if (!_isPaused || !_isLoaded) {
                return false;
            }
            _isPaused = false;
            _isPlaying = true;
            return true;
        }

        private bool ExecuteSeek(int targetMs) {
            if (_reader == null || !_isLoaded) {
                return false;
            }
            int clampedMs = (_durationMs > 0) ? Math.Clamp(targetMs, 0, _durationMs) : Math.Max(0, targetMs);
            _reader.Flush(MF_SOURCE_READER_FIRST_AUDIO_STREAM);
            Guid guidNull = Guid.Empty;
            PropVariant posVar = new PropVariant { vt = 20, hVal = (long)clampedMs * 10000L };
            int hr = _reader.SetCurrentPosition(ref guidNull, ref posVar);
            if (hr < 0) {
                return false;
            }
            _dsp.ResetStates();
            _pendingFloatOffset = 0;
            _pendingFloatCount = 0;
            _endOfStream = false;
            _hasTrackEnded = false;
            _seekBaseMs = clampedMs;
            _playedFrames = 0;
            _positionMs = clampedMs;
            return true;
        }

        private static float[] DecodeSampleToFloats(IntPtr dataPtr, uint curLen, bool isFloat, int bitsPerSample) {
            if (isFloat) {
                int count = (int)(curLen / 4);
                float[] raw = new float[count];
                Marshal.Copy(dataPtr, raw, 0, count);
                return raw;
            }
            byte[] bytes = new byte[curLen];
            Marshal.Copy(dataPtr, bytes, 0, (int)curLen);
            int bytesPerSample = Math.Max(1, bitsPerSample / 8);
            int samples = (int)(curLen / bytesPerSample);
            float[] floats = new float[samples];
            if (bitsPerSample == 16) {
                for (int i = 0; i < samples; i++) {
                    int b = i * 2;
                    short s = (short)(bytes[b] | (bytes[b + 1] << 8));
                    floats[i] = s / 32768.0f;
                }
            } else if (bitsPerSample == 24) {
                for (int i = 0; i < samples; i++) {
                    int b = i * 3;
                    int s = bytes[b] | (bytes[b + 1] << 8) | (((sbyte)bytes[b + 2]) << 16);
                    floats[i] = s / 8388608.0f;
                }
            } else if (bitsPerSample == 32) {
                for (int i = 0; i < samples; i++) {
                    int b = i * 4;
                    int s = bytes[b] | (bytes[b + 1] << 8) | (bytes[b + 2] << 16) | (bytes[b + 3] << 24);
                    floats[i] = (float)(s / 2147483648.0);
                }
            } else {
                for (int i = 0; i < samples; i++) {
                    floats[i] = (bytes[i] - 128) / 128.0f;
                }
            }
            return floats;
        }

        private int GatherCanonicalStereoFrame() {
            int neededFloats = AacFrameSamples * BroadcastChannels;
            int gathered = 0;

            while (gathered < neededFloats) {
                int avail = _pendingFloatCount - _pendingFloatOffset;
                if (avail > 0) {
                    int toCopy = Math.Min(avail, neededFloats - gathered);
                    Array.Copy(_pendingFloat, _pendingFloatOffset, _frameFloat, gathered, toCopy);
                    _pendingFloatOffset += toCopy;
                    gathered += toCopy;
                    continue;
                }

                if (_endOfStream || _reader == null) {
                    break;
                }

                int actualIdx;
                int streamFlags;
                long ts;
                IMFSample sample;
                int hr = _reader.ReadSample(MF_SOURCE_READER_FIRST_AUDIO_STREAM, 0, out actualIdx, out streamFlags, out ts, out sample);
                if (hr < 0) {
                    _endOfStream = true;
                    break;
                }

                if ((streamFlags & MF_SOURCE_READERF_CURRENTMEDIATYPECHANGED) != 0 && _reader != null) {
                    IMFAttributes changedType = null;
                    try {
                        if (_reader.GetCurrentMediaType(MF_SOURCE_READER_FIRST_AUDIO_STREAM, out changedType) >= 0 && changedType != null) {
                            Guid sub = MFAudioFormat_Float;
                            if (changedType.GetGUID(MF_MT_SUBTYPE, out sub) >= 0) {
                                _sourceIsFloat = (sub == MFAudioFormat_Float);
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
                    if (_endOfStream) break;
                    continue;
                }

                IMFMediaBuffer mediaBuf = null;
                try {
                    if (sample.ConvertToContiguousBuffer(out mediaBuf) >= 0 && mediaBuf != null) {
                        IntPtr ptr;
                        uint maxLen;
                        uint curLen;
                        int bytesPerSample = _sourceIsFloat ? 4 : Math.Max(1, _sourceBitsPerSample / 8);
                        if (mediaBuf.Lock(out ptr, out maxLen, out curLen) >= 0 && curLen >= (uint)bytesPerSample) {
                            try {
                                float[] raw = DecodeSampleToFloats(ptr, curLen, _sourceIsFloat, _sourceBitsPerSample);
                                int srcFrames = raw.Length / _sourceChannels;
                                if (srcFrames > 0) {
                                    // NORMALIZE TO STEREO FIRST
                                    float[] stereo = new float[srcFrames * BroadcastChannels];
                                    if (_sourceChannels == 2) {
                                        Array.Copy(raw, 0, stereo, 0, stereo.Length);
                                    } else if (_sourceChannels == 1) {
                                        for (int f = 0; f < srcFrames; f++) {
                                            float m = raw[f];
                                            stereo[f * 2] = m;
                                            stereo[(f * 2) + 1] = m;
                                        }
                                    } else {
                                        for (int f = 0; f < srcFrames; f++) {
                                            int b = f * _sourceChannels;
                                            stereo[f * 2] = raw[b];
                                            stereo[(f * 2) + 1] = raw[b + 1];
                                        }
                                    }

                                    // LINEAR RESAMPLE ONLY WHEN DECODER REFUSED 44100 HZ
                                    if (_sourceSampleRate != BroadcastSampleRate) {
                                        int dstFrames = Math.Max(1, (int)Math.Round(srcFrames * ((double)BroadcastSampleRate / _sourceSampleRate)));
                                        float[] resampled = new float[dstFrames * BroadcastChannels];
                                        for (int f = 0; f < dstFrames; f++) {
                                            double srcPos = ((double)f * _sourceSampleRate) / BroadcastSampleRate;
                                            int i0 = Math.Min(srcFrames - 1, (int)Math.Floor(srcPos));
                                            int i1 = Math.Min(srcFrames - 1, i0 + 1);
                                            float frac = (float)(srcPos - i0);
                                            resampled[f * 2] = stereo[i0 * 2] + ((stereo[i1 * 2] - stereo[i0 * 2]) * frac);
                                            resampled[(f * 2) + 1] = stereo[(i0 * 2) + 1] + ((stereo[(i1 * 2) + 1] - stereo[(i0 * 2) + 1]) * frac);
                                        }
                                        stereo = resampled;
                                    }

                                    if (_pendingFloat.Length < stereo.Length) {
                                        _pendingFloat = new float[stereo.Length];
                                    }
                                    Array.Copy(stereo, 0, _pendingFloat, 0, stereo.Length);
                                    _pendingFloatOffset = 0;
                                    _pendingFloatCount = stereo.Length;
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

            if (gathered > 0 && gathered < neededFloats) {
                Array.Clear(_frameFloat, gathered, neededFloats - gathered);
            }

            return gathered / BroadcastChannels;
        }

        private void PumpRadioFrame() {
            byte[] pcmToEncode = _silencePcm;
            bool encodedActiveAudio = false;

            if (_isPlaying && !_isPaused && _reader != null) {
                int framesRead = GatherCanonicalStereoFrame();
                if (framesRead > 0) {
                    _playedFrames += framesRead;
                    int calcPos = (int)(_seekBaseMs + ((_playedFrames * 1000L) / BroadcastSampleRate));
                    _positionMs = (_durationMs > 0) ? Math.Clamp(calcPos, 0, _durationMs) : Math.Max(0, calcPos);

                    if (_isOnAir) {
                        double vol = Volatile.Read(ref _volumePercent) / 100.0;
                        _dsp.ProcessInterleavedFloat(_frameFloat, AacFrameSamples, BroadcastChannels, vol, _isMuted);
                        int totalSamples = AacFrameSamples * BroadcastChannels;
                        float framePeak = 0.0f;
                        for (int s = 0; s < totalSamples; s++) {
                            float clamped = Math.Clamp(_frameFloat[s], -1.0f, 1.0f);
                            float absVal = Math.Abs(clamped);
                            if (absVal > framePeak) {
                                framePeak = absVal;
                            }
                            short pcmVal = (short)Math.Round(clamped * 32767.0f);
                            int byteIdx = s * 2;
                            _framePcm[byteIdx] = (byte)(pcmVal & 0xFF);
                            _framePcm[byteIdx + 1] = (byte)((pcmVal >> 8) & 0xFF);
                        }
                        pcmToEncode = _framePcm;
                        float prev = _outputPeakLinear;
                        float smoothed = (framePeak >= prev) ? framePeak : (prev * 0.78f);
                        _outputPeakLinear = (smoothed < 0.0001f) ? 0.0f : smoothed;
                        _audioFeedState = (_isMuted || Volatile.Read(ref _volumePercent) <= 0) ? 2 : 3;
                        encodedActiveAudio = true;
                    }
                } else if (_endOfStream) {
                    if (_durationMs > 0) {
                        _positionMs = _durationMs;
                    }
                    _isPlaying = false;
                    _hasTrackEnded = true;
                }
            }

            if (_isOnAir && !encodedActiveAudio) {
                float decayed = _outputPeakLinear * 0.65f;
                _outputPeakLinear = (decayed < 0.0001f) ? 0.0f : decayed;
                _audioFeedState = 1;
            } else if (!_isOnAir) {
                _outputPeakLinear = 0.0f;
                _audioFeedState = 0;
            }

            if (_isOnAir && _encoder != null) {
                List<byte[]> packets = _encoder.EncodePcmFrame(pcmToEncode, AacFramePcmBytes);
                for (int i = 0; i < packets.Count; i++) {
                    FanOutAudioChunk(packets[i]);
                }
            }
        }

        private void FanOutAudioChunk(byte[] chunk) {
            if (chunk == null || chunk.Length == 0) {
                return;
            }

            List<ListenerClient> toDrop = null;
            lock (_listenersLock) {
                for (int i = 0; i < _listeners.Count; i++) {
                    ListenerClient client = _listeners[i];
                    if (client.Closed) {
                        continue;
                    }
                    int nextBytes = client.QueuedBytes + chunk.Length;
                    if (nextBytes > MaxClientQueueBytes) {
                        if (toDrop == null) toDrop = new List<ListenerClient>();
                        toDrop.Add(client);
                        continue;
                    }
                    client.QueuedBytes = nextBytes;
                    client.Queue.Enqueue(chunk);
                    try {
                        client.DataSignal.Release();
                    } catch {
                        // IGNORE RELEASE ON SHUTDOWN
                    }
                }

                if (toDrop != null) {
                    for (int d = 0; d < toDrop.Count; d++) {
                        _listeners.Remove(toDrop[d]);
                        Interlocked.Increment(ref _droppedClients);
                        toDrop[d].Dispose();
                    }
                }
            }
        }

        private bool ExecuteStartBroadcast(
            string bindAddress,
            int port,
            int bitrateKbps,
            int maxListeners,
            string mountPath,
            string stationName,
            bool enableWebPlayer,
            out string errorMsg
        ) {
            errorMsg = string.Empty;
            ExecuteStopBroadcast();

            if (!_mfStarted) {
                errorMsg = "Windows Media Foundation is not initialized.";
                return false;
            }

            IPAddress ip;
            if (!IPAddress.TryParse(bindAddress, out ip)) {
                errorMsg = "Invalid bind IP address: " + bindAddress;
                return false;
            }

            NativeAacAdtsEncoder encoder = new NativeAacAdtsEncoder();
            if (!encoder.Initialize(bitrateKbps, out errorMsg)) {
                encoder.Dispose();
                return false;
            }

            TcpListener listener = null;
            CancellationTokenSource cts = null;
            try {
                listener = new TcpListener(ip, port);
                listener.Start();
                int actualPort = ((IPEndPoint)listener.LocalEndpoint).Port;
                cts = new CancellationTokenSource();

                _encoder = encoder;
                _listener = listener;
                _serverCts = cts;
                _mountPath = mountPath.StartsWith("/", StringComparison.Ordinal) ? mountPath : ("/" + mountPath);
                _stationName = stationName;
                _enableWebPlayer = enableWebPlayer;
                _bitrateKbps = bitrateKbps;
                _maxListeners = maxListeners;
                _boundPort = actualPort;
                _lastError = string.Empty;
                Interlocked.Exchange(ref _totalConnections, 0);
                Interlocked.Exchange(ref _droppedClients, 0);
                Interlocked.Exchange(ref _totalBytesSent, 0);
                Volatile.Write(ref _peakListeners, 0);
                _outputPeakLinear = 0.0f;
                _audioFeedState = 1;
                lock (_titleLock) {
                    _lastIcyTitleSent = string.Empty;
                }
                lock (_bwLock) {
                    _bwWindowStartTicks = DateTime.UtcNow.Ticks;
                    _bwWindowBytes = 0;
                    _outboundKbps = 0;
                }
                Interlocked.Exchange(ref _broadcastStartTickUtc, DateTime.UtcNow.Ticks);
                _isOnAir = true;

                CancellationToken token = cts.Token;
                _acceptTask = Task.Run(() => AcceptLoopAsync(listener, token));
                return true;
            } catch (Exception ex) {
                _isOnAir = false;
                _boundPort = 0;
                errorMsg = "Failed to bind radio port " + port + ": " + ex.Message;
                if (cts != null) cts.Dispose();
                if (listener != null) {
                    try { listener.Stop(); } catch { }
                }
                encoder.Dispose();
                return false;
            }
        }

        private void ExecuteStopBroadcast() {
            _isOnAir = false;
            _boundPort = 0;
            _audioFeedState = 0;
            _outputPeakLinear = 0.0f;
            lock (_bwLock) {
                _bwWindowStartTicks = 0;
                _bwWindowBytes = 0;
                _outboundKbps = 0;
            }
            Interlocked.Exchange(ref _broadcastStartTickUtc, 0);

            if (_serverCts != null) {
                try { _serverCts.Cancel(); } catch { }
            }
            if (_listener != null) {
                try { _listener.Stop(); } catch { }
                _listener = null;
            }
            if (_acceptTask != null) {
                try { _acceptTask.Wait(1000); } catch { }
                _acceptTask = null;
            }
            if (_serverCts != null) {
                _serverCts.Dispose();
                _serverCts = null;
            }

            lock (_listenersLock) {
                for (int i = 0; i < _listeners.Count; i++) {
                    _listeners[i].Dispose();
                }
                _listeners.Clear();
            }

            if (_encoder != null) {
                _encoder.Dispose();
                _encoder = null;
            }
        }

        private async Task AcceptLoopAsync(TcpListener listener, CancellationToken token) {
            while (!token.IsCancellationRequested) {
                TcpClient client = null;
                try {
                    client = await listener.AcceptTcpClientAsync().ConfigureAwait(false);
                    TcpClient accepted = client;
                    client = null;
                    ThreadPool.QueueUserWorkItem(_ => HandleIncomingClient(accepted, token));
                } catch (ObjectDisposedException) {
                    break;
                } catch (SocketException) {
                    if (token.IsCancellationRequested) break;
                } catch {
                    if (token.IsCancellationRequested) break;
                } finally {
                    if (client != null) {
                        try { client.Close(); } catch { }
                    }
                }
            }
        }

        private void HandleIncomingClient(TcpClient tcp, CancellationToken serverToken) {
            bool handedOff = false;
            try {
                tcp.NoDelay = true;
                tcp.ReceiveBufferSize = 4096;
                tcp.SendBufferSize = 8192;
                tcp.ReceiveTimeout = HeaderReadTimeoutMs;
                tcp.SendTimeout = ClientSendTimeoutMs;

                NetworkStream stream = tcp.GetStream();
                stream.ReadTimeout = HeaderReadTimeoutMs;
                stream.WriteTimeout = ClientSendTimeoutMs;

                byte[] headerBuf = new byte[MaxHttpHeaderBytes + 1];
                int headerLen = 0;
                bool headerComplete = false;
                long deadlineTicks = DateTime.UtcNow.Ticks + (HeaderReadTimeoutMs * TimeSpan.TicksPerMillisecond);

                while (headerLen <= MaxHttpHeaderBytes) {
                    if (DateTime.UtcNow.Ticks > deadlineTicks) {
                        SendSimpleHttpResponse(stream, "HTTP/1.1 408 Request Timeout", "text/plain", "Request Timeout", false);
                        return;
                    }
                    int read = stream.Read(headerBuf, headerLen, 1);
                    if (read <= 0) {
                        return;
                    }
                    headerLen += read;
                    if (headerLen >= 4 &&
                        headerBuf[headerLen - 4] == '\r' &&
                        headerBuf[headerLen - 3] == '\n' &&
                        headerBuf[headerLen - 2] == '\r' &&
                        headerBuf[headerLen - 1] == '\n') {
                        headerComplete = true;
                        break;
                    }
                }

                if (!headerComplete) {
                    SendSimpleHttpResponse(stream, "HTTP/1.1 431 Request Header Fields Too Large", "text/plain", "Request headers exceeded 4096 bytes.", false);
                    return;
                }

                string rawReq = Encoding.ASCII.GetString(headerBuf, 0, headerLen);
                string[] lines = rawReq.Split(new string[] { "\r\n" }, StringSplitOptions.RemoveEmptyEntries);
                if (lines.Length == 0) {
                    return;
                }

                string[] reqParts = lines[0].Split(' ');
                if (reqParts.Length < 2) {
                    SendSimpleHttpResponse(stream, "HTTP/1.1 400 Bad Request", "text/plain", "Bad Request", false);
                    return;
                }

                string method = reqParts[0].Trim().ToUpperInvariant();
                if (method != "GET" && method != "HEAD") {
                    SendSimpleHttpResponse(stream, "HTTP/1.1 405 Method Not Allowed", "text/plain", "Method Not Allowed", false, "Allow: GET, HEAD\r\n");
                    return;
                }

                string reqPath = reqParts[1].Trim();
                int qIdx = reqPath.IndexOf('?');
                if (qIdx >= 0) {
                    reqPath = reqPath.Substring(0, qIdx);
                }

                bool wantsIcyMeta = false;
                for (int i = 1; i < lines.Length; i++) {
                    if (lines[i].StartsWith("Icy-MetaData:", StringComparison.OrdinalIgnoreCase)) {
                        string val = lines[i].Substring("Icy-MetaData:".Length).Trim();
                        if (val == "1") {
                            wantsIcyMeta = true;
                        }
                    }
                }

                bool isHead = (method == "HEAD");
                bool isWebRoute = (reqPath == "/" ||
                    string.Equals(reqPath, "/status.json", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(reqPath, "/logo.png", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(reqPath, "/bg.png", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(reqPath, "/fonts/geist-mono.woff2", StringComparison.OrdinalIgnoreCase));

                if (isWebRoute) {
                    if (!_enableWebPlayer) {
                        SendSimpleHttpResponse(stream, "HTTP/1.1 404 Not Found", "text/plain", "Not Found", isHead);
                        return;
                    }

                    if (reqPath == "/") {
                        string html = RenderWebPlayerHtml();
                        SendSimpleHttpResponse(stream, "HTTP/1.1 200 OK", "text/html; charset=utf-8", html, isHead);
                        return;
                    }

                    if (string.Equals(reqPath, "/status.json", StringComparison.OrdinalIgnoreCase)) {
                        string statusJson = BuildStatusJson();
                        SendSimpleHttpResponse(stream, "HTTP/1.1 200 OK", "application/json; charset=utf-8", statusJson, isHead);
                        return;
                    }

                    if (string.Equals(reqPath, "/logo.png", StringComparison.OrdinalIgnoreCase)) {
                        byte[] logoBytes;
                        lock (_assetLock) { logoBytes = _webLogoPng; }
                        if (logoBytes == null || logoBytes.Length == 0) {
                            SendSimpleHttpResponse(stream, "HTTP/1.1 404 Not Found", "text/plain", "Not Found", isHead);
                        } else {
                            SendBinaryHttpResponse(stream, "HTTP/1.1 200 OK", "image/png", logoBytes, isHead, "public, max-age=3600");
                        }
                        return;
                    }

                    if (string.Equals(reqPath, "/bg.png", StringComparison.OrdinalIgnoreCase)) {
                        byte[] bgBytes;
                        lock (_assetLock) { bgBytes = _webBgPng; }
                        if (bgBytes == null || bgBytes.Length == 0) {
                            SendSimpleHttpResponse(stream, "HTTP/1.1 404 Not Found", "text/plain", "Not Found", isHead);
                        } else {
                            SendBinaryHttpResponse(stream, "HTTP/1.1 200 OK", "image/png", bgBytes, isHead, "public, max-age=3600");
                        }
                        return;
                    }

                    byte[] fontBytes;
                    lock (_assetLock) { fontBytes = _webFontWoff2; }
                    if (fontBytes == null || fontBytes.Length == 0) {
                        SendSimpleHttpResponse(stream, "HTTP/1.1 404 Not Found", "text/plain", "Not Found", isHead);
                    } else {
                        SendBinaryHttpResponse(stream, "HTTP/1.1 200 OK", "font/woff2", fontBytes, isHead, "public, max-age=86400");
                    }
                    return;
                }

                if (!string.Equals(reqPath, _mountPath, StringComparison.OrdinalIgnoreCase)) {
                    SendSimpleHttpResponse(stream, "HTTP/1.1 404 Not Found", "text/plain", "Mount Not Found", isHead);
                    return;
                }

                if (isHead) {
                    string headResp = BuildStreamHeaders(wantsIcyMeta);
                    byte[] headBytes = Encoding.ASCII.GetBytes(headResp);
                    stream.Write(headBytes, 0, headBytes.Length);
                    stream.Flush();
                    return;
                }

                ListenerClient listenerClient = null;
                lock (_listenersLock) {
                    if (!_isOnAir || _listeners.Count >= _maxListeners) {
                        SendSimpleHttpResponse(stream, "HTTP/1.1 503 Service Unavailable", "text/plain", "Max listeners reached.", false);
                        return;
                    }
                    int id = ++_nextListenerId;
                    listenerClient = new ListenerClient(id, tcp, stream, wantsIcyMeta);
                    _listeners.Add(listenerClient);
                    if (_listeners.Count > Volatile.Read(ref _peakListeners)) {
                        Volatile.Write(ref _peakListeners, _listeners.Count);
                    }
                    Interlocked.Increment(ref _totalConnections);
                }

                handedOff = true;
                byte[] streamHeaders = Encoding.ASCII.GetBytes(BuildStreamHeaders(wantsIcyMeta));
                stream.Write(streamHeaders, 0, streamHeaders.Length);
                stream.Flush();

                RunListenerWriteLoop(listenerClient, serverToken);
            } catch {
                // IGNORE CLIENT HANDSHAKE/IO FAILURES
            } finally {
                if (!handedOff) {
                    try { tcp.Close(); } catch { }
                }
            }
        }

        private string BuildStreamHeaders(bool wantsIcyMeta) {
            string safeName = (_stationName ?? "PSBoombox Radio").Replace("\r", string.Empty).Replace("\n", string.Empty);
            StringBuilder sb = new StringBuilder();
            sb.Append("HTTP/1.0 200 OK\r\n");
            sb.Append("Content-Type: audio/aac\r\n");
            sb.Append("Cache-Control: no-cache, no-store\r\n");
            sb.Append("Connection: close\r\n");
            sb.Append("icy-name: ").Append(safeName).Append("\r\n");
            sb.Append("icy-br: ").Append(_bitrateKbps).Append("\r\n");
            sb.Append("icy-pub: 0\r\n");
            sb.Append("icy-sr: 44100\r\n");
            if (wantsIcyMeta) {
                sb.Append("icy-metaint: ").Append(IcyMetaIntBytes).Append("\r\n");
            }
            sb.Append("\r\n");
            return sb.ToString();
        }

        private string RenderWebPlayerHtml() {
            string template;
            bool hasBg;
            lock (_assetLock) {
                template = _webHtmlTemplate;
                hasBg = (_webBgPng != null && _webBgPng.Length > 0);
            }

            string safeStation = WebUtility.HtmlEncode(_stationName ?? "PSBoombox Radio");
            string rawTitle;
            string rawArtist;
            string rawTrackTitle;
            string rawAlbum;
            GetStreamTrackMetadataSnapshot(out rawTitle, out rawArtist, out rawTrackTitle, out rawAlbum);
            string safeTitle = WebUtility.HtmlEncode(string.IsNullOrEmpty(rawTitle) ? "Idle / Ready" : rawTitle);
            string safeAlbum = WebUtility.HtmlEncode(rawAlbum ?? string.Empty);
            string safeMount = WebUtility.HtmlEncode(_mountPath ?? "/stream");
            string bgClass = hasBg ? "has-bg" : string.Empty;

            if (!string.IsNullOrEmpty(template)) {
                return template
                    .Replace("{{STATION_NAME}}", safeStation)
                    .Replace("{{NOW_PLAYING}}", safeTitle)
                    .Replace("{{NOW_PLAYING_ALBUM}}", safeAlbum)
                    .Replace("{{MOUNT_PATH}}", safeMount)
                    .Replace("{{BITRATE_KBPS}}", _bitrateKbps.ToString())
                    .Replace("{{LISTENERS}}", ActiveListenerCount.ToString())
                    .Replace("{{MAX_LISTENERS}}", _maxListeners.ToString())
                    .Replace("{{BG_CLASS}}", bgClass);
            }

            return "<!doctype html><html><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>" +
                safeStation +
                "</title><style>body{font-family:'Geist Mono',monospace;background:#10131c;color:#eaf4ff;display:flex;justify-content:center;align-items:center;min-height:100vh;margin:0}main{background:#181c28;padding:24px 28px;border-radius:12px;max-width:440px;width:90%}</style></head><body><main><h1>" +
                safeStation +
                "</h1><p>Now Playing: " +
                safeTitle +
                "</p><audio controls src=\"" +
                safeMount +
                "\"></audio></main></body></html>";
        }

        private string BuildStatusJson() {
            bool hasBg;
            lock (_assetLock) {
                hasBg = (_webBgPng != null && _webBgPng.Length > 0);
            }
            string rawTitle;
            string rawArtist;
            string rawTrackTitle;
            string rawAlbum;
            GetStreamTrackMetadataSnapshot(out rawTitle, out rawArtist, out rawTrackTitle, out rawAlbum);
            StringBuilder sb = new StringBuilder();
            sb.Append("{\"stationName\":\"").Append(EscapeJsonString(_stationName ?? "PSBoombox Radio")).Append('"');
            sb.Append(",\"nowPlaying\":\"").Append(EscapeJsonString(rawTitle)).Append('"');
            sb.Append(",\"trackArtist\":\"").Append(EscapeJsonString(rawArtist)).Append('"');
            sb.Append(",\"trackTitle\":\"").Append(EscapeJsonString(rawTrackTitle)).Append('"');
            sb.Append(",\"trackAlbum\":\"").Append(EscapeJsonString(rawAlbum)).Append('"');
            sb.Append(",\"isPlaying\":").Append(_isPlaying ? "true" : "false");
            sb.Append(",\"isOnAir\":").Append(_isOnAir ? "true" : "false");
            sb.Append(",\"listeners\":").Append(ActiveListenerCount);
            sb.Append(",\"maxListeners\":").Append(_maxListeners);
            sb.Append(",\"bitrateKbps\":").Append(_bitrateKbps);
            sb.Append(",\"hasBackground\":").Append(hasBg ? "true" : "false").Append('}');
            return sb.ToString();
        }

        private static string EscapeJsonString(string value) {
            if (string.IsNullOrEmpty(value)) {
                return string.Empty;
            }
            StringBuilder sb = new StringBuilder(value.Length + 8);
            for (int i = 0; i < value.Length; i++) {
                char c = value[i];
                switch (c) {
                    case '\\': sb.Append("\\\\"); break;
                    case '"': sb.Append("\\\""); break;
                    case '\r': sb.Append("\\r"); break;
                    case '\n': sb.Append("\\n"); break;
                    case '\t': sb.Append("\\t"); break;
                    default:
                        if (c < 0x20) {
                            sb.AppendFormat("\\u{0:x4}", (int)c);
                        } else {
                            sb.Append(c);
                        }
                        break;
                }
            }
            return sb.ToString();
        }

        private static void SendSimpleHttpResponse(NetworkStream stream, string statusLine, string contentType, string body, bool headersOnly, string extraHeaders = "") {
            byte[] bodyBytes = Encoding.UTF8.GetBytes(body ?? string.Empty);
            SendBinaryHttpResponse(stream, statusLine, contentType, bodyBytes, headersOnly, "no-cache", extraHeaders);
        }

        private static void SendBinaryHttpResponse(NetworkStream stream, string statusLine, string contentType, byte[] bodyBytes, bool headersOnly, string cacheControl = "no-cache", string extraHeaders = "") {
            byte[] payload = bodyBytes ?? new byte[0];
            StringBuilder sb = new StringBuilder();
            sb.Append(statusLine).Append("\r\n");
            sb.Append("Content-Type: ").Append(contentType).Append("\r\n");
            sb.Append("Content-Length: ").Append(payload.Length).Append("\r\n");
            sb.Append("Cache-Control: ").Append(string.IsNullOrEmpty(cacheControl) ? "no-cache" : cacheControl).Append("\r\n");
            sb.Append("Connection: close\r\n");
            if (!string.IsNullOrEmpty(extraHeaders)) {
                sb.Append(extraHeaders);
            }
            sb.Append("\r\n");
            byte[] hdrBytes = Encoding.ASCII.GetBytes(sb.ToString());
            stream.Write(hdrBytes, 0, hdrBytes.Length);
            if (!headersOnly && payload.Length > 0) {
                if (payload.Length > 65536) {
                    stream.WriteTimeout = 10000;
                }
                stream.Write(payload, 0, payload.Length);
            }
            stream.Flush();
        }

        private void RunListenerWriteLoop(ListenerClient client, CancellationToken serverToken) {
            bool droppedAsSlow = false;
            try {
                using (CancellationTokenSource linked = CancellationTokenSource.CreateLinkedTokenSource(serverToken, client.Cts.Token)) {
                    CancellationToken ct = linked.Token;
                    while (!ct.IsCancellationRequested && !client.Closed && _isOnAir) {
                        client.DataSignal.Wait(500, ct);
                        byte[] chunk;
                        while (!ct.IsCancellationRequested && !client.Closed && client.Queue.TryDequeue(out chunk)) {
                            lock (_listenersLock) {
                                client.QueuedBytes = Math.Max(0, client.QueuedBytes - chunk.Length);
                            }
                            if (client.WantsIcyMeta) {
                                WriteChunkWithIcyMetadata(client, chunk);
                            } else {
                                client.Stream.Write(chunk, 0, chunk.Length);
                                RecordOutboundBytes(chunk.Length);
                            }
                        }
                    }
                }
            } catch (IOException) {
                droppedAsSlow = true;
            } catch {
                // CLIENT DISCONNECTED OR CANCELED
            } finally {
                lock (_listenersLock) {
                    if (_listeners.Remove(client)) {
                        if (droppedAsSlow && _isOnAir) {
                            Interlocked.Increment(ref _droppedClients);
                        }
                    }
                }
                client.Dispose();
            }
        }

        private void WriteChunkWithIcyMetadata(ListenerClient client, byte[] chunk) {
            int offset = 0;
            while (offset < chunk.Length) {
                int remainingBeforeMeta = IcyMetaIntBytes - client.BytesSinceMeta;
                int toWrite = Math.Min(remainingBeforeMeta, chunk.Length - offset);
                if (toWrite > 0) {
                    client.Stream.Write(chunk, offset, toWrite);
                    RecordOutboundBytes(toWrite);
                    offset += toWrite;
                    client.BytesSinceMeta += toWrite;
                }
                if (client.BytesSinceMeta >= IcyMetaIntBytes) {
                    client.BytesSinceMeta = 0;
                    string currentTitle = GetStreamTitleSnapshot();
                    if (!string.Equals(currentTitle, client.LastSentTitle, StringComparison.Ordinal)) {
                        client.LastSentTitle = currentTitle;
                        byte[] metaBlock = BuildIcyMetadataBlock(currentTitle);
                        client.Stream.Write(metaBlock, 0, metaBlock.Length);
                        RecordOutboundBytes(metaBlock.Length);
                        lock (_titleLock) {
                            _lastIcyTitleSent = currentTitle;
                        }
                    } else {
                        client.Stream.WriteByte(0);
                        RecordOutboundBytes(1);
                    }
                }
            }
        }

        private static byte[] BuildIcyMetadataBlock(string title) {
            string cleanTitle = (title ?? string.Empty).Replace("'", " ").Replace("\r", " ").Replace("\n", " ").Trim();
            string payloadText = "StreamTitle='" + cleanTitle + "';";
            byte[] textBytes = Encoding.UTF8.GetBytes(payloadText);
            int maxPayload = 255 * 16;
            int actualTextLen = Math.Min(textBytes.Length, maxPayload);
                    int blocks = (actualTextLen + 15) / 16;
            if (blocks <= 0) {
                return new byte[] { 0 };
            }
            int paddedLen = blocks * 16;
            byte[] block = new byte[1 + paddedLen];
            block[0] = (byte)blocks;
            Buffer.BlockCopy(textBytes, 0, block, 1, actualTextLen);
            return block;
        }
    }

    public sealed class AudioTrackMetadata {
        public string Title { get; set; }
        public string Artist { get; set; }
        public string Album { get; set; }
        public string Genre { get; set; }
        public int TrackNumber { get; set; }
        public int Year { get; set; }
        public bool HasMetadata { get; set; }
    }

    public static class NativeAudioMetadata {
        [StructLayout(LayoutKind.Sequential)]
        private struct PROPERTYKEY {
            public Guid fmtid;
            public uint pid;
        }

        [StructLayout(LayoutKind.Explicit, Size = 24)]
        private struct ShellPropVariant {
            [FieldOffset(0)]
            public ushort vt;

            [FieldOffset(8)]
            public IntPtr ptrVal;

            [FieldOffset(8)]
            public uint uintVal;

            [FieldOffset(8)]
            public int intVal;

            [FieldOffset(8)]
            public ushort ushortVal;

            [FieldOffset(8)]
            public short shortVal;

            [FieldOffset(8)]
            public uint vecCount;

            [FieldOffset(16)]
            public IntPtr vecPtr;
        }

        [ComImport]
        [Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99")]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IPropertyStore {
            [PreserveSig]
            int GetCount(out uint cProps);

            [PreserveSig]
            int GetAt(uint iProp, out PROPERTYKEY pkey);

            [PreserveSig]
            int GetValue(ref PROPERTYKEY key, out ShellPropVariant pv);

            [PreserveSig]
            int SetValue(ref PROPERTYKEY key, ref ShellPropVariant propvar);

            [PreserveSig]
            int Commit();
        }

        [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = true)]
        private static extern int SHGetPropertyStoreFromParsingName(
            string pszPath,
            IntPtr pbc,
            uint flags,
            ref Guid riid,
            out IPropertyStore ppv
        );

        [DllImport("ole32.dll", PreserveSig = true)]
        private static extern int PropVariantClear(ref ShellPropVariant pvar);

        private static readonly Guid IidPropertyStore = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
        private static PROPERTYKEY PkeyTitle = new PROPERTYKEY { fmtid = new Guid("F29F85E0-4FF9-1068-AB91-08002B27B3D9"), pid = 2 };
        private static PROPERTYKEY PkeyArtist = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 2 };
        private static PROPERTYKEY PkeyAlbumArtist = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 13 };
        private static PROPERTYKEY PkeyAlbumTitle = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 4 };
        private static PROPERTYKEY PkeyYear = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 5 };
        private static PROPERTYKEY PkeyTrackNumber = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 7 };
        private static PROPERTYKEY PkeyGenre = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 11 };

        public static AudioTrackMetadata Read(string filePath) {
            AudioTrackMetadata meta = new AudioTrackMetadata {
                Title = string.Empty,
                Artist = string.Empty,
                Album = string.Empty,
                Genre = string.Empty,
                TrackNumber = 0,
                Year = 0,
                HasMetadata = false
            };

            if (string.IsNullOrWhiteSpace(filePath)) {
                return meta;
            }

            string trimmedPath = filePath.Trim();
            if (trimmedPath.StartsWith("http://", StringComparison.OrdinalIgnoreCase) ||
                trimmedPath.StartsWith("https://", StringComparison.OrdinalIgnoreCase) ||
                !File.Exists(trimmedPath)) {
                return meta;
            }

            string ext = Path.GetExtension(trimmedPath).ToLowerInvariant();

            // WAV LIST/INFO SPEC HAS NO ENCODING BYTE; PREFER UTF-8 OVER SHELL CP1252 MOJIBAKE
            if (ext == ".wav") {
                TryReadWavInfoFallback(trimmedPath, meta);
            }

            if (string.IsNullOrEmpty(meta.Title) || string.IsNullOrEmpty(meta.Artist) || string.IsNullOrEmpty(meta.Album)) {
                TryReadFromShellPropertyStore(trimmedPath, meta);
            }

            if (string.IsNullOrEmpty(meta.Title) || string.IsNullOrEmpty(meta.Artist) || string.IsNullOrEmpty(meta.Album)) {
                if (ext == ".mp3") {
                    TryReadId3Fallback(trimmedPath, meta);
                } else if (ext == ".flac") {
                    TryReadFlacFallback(trimmedPath, meta);
                }
            }

            meta.Title = CleanTagValue(meta.Title);
            meta.Artist = CleanTagValue(meta.Artist);
            meta.Album = CleanTagValue(meta.Album);
            meta.Genre = CleanTagValue(meta.Genre);
            meta.HasMetadata = (!string.IsNullOrEmpty(meta.Title) || !string.IsNullOrEmpty(meta.Artist) || !string.IsNullOrEmpty(meta.Album));
            return meta;
        }

        private static string CleanTagValue(string val) {
            if (string.IsNullOrEmpty(val)) {
                return string.Empty;
            }
            StringBuilder sb = new StringBuilder(val.Length);
            bool prevSpace = false;
            for (int i = 0; i < val.Length; i++) {
                char c = val[i];
                if (c == '\0') {
                    continue;
                }
                if (c == '\r' || c == '\n' || c == '\t') {
                    if (!prevSpace) {
                        sb.Append(' ');
                        prevSpace = true;
                    }
                    continue;
                }
                if (c < 0x20 || (c >= 0x7F && c <= 0x9F)) {
                    continue;
                }
                sb.Append(c);
                prevSpace = (c == ' ');
            }
            return sb.ToString().Trim();
        }

        private static void TryReadFromShellPropertyStore(string filePath, AudioTrackMetadata meta) {
            IPropertyStore store = null;
            try {
                Guid riid = IidPropertyStore;
                int hr = SHGetPropertyStoreFromParsingName(filePath, IntPtr.Zero, 0u, ref riid, out store);
                if (hr < 0 || store == null) {
                    return;
                }

                string title = ReadPropString(store, ref PkeyTitle);
                string artist = ReadPropString(store, ref PkeyArtist);
                if (string.IsNullOrEmpty(artist)) {
                    artist = ReadPropString(store, ref PkeyAlbumArtist);
                }
                string album = ReadPropString(store, ref PkeyAlbumTitle);
                string genre = ReadPropString(store, ref PkeyGenre);
                int trackNo = ReadPropInt(store, ref PkeyTrackNumber);
                int year = ReadPropInt(store, ref PkeyYear);

                if (string.IsNullOrEmpty(meta.Title) && !string.IsNullOrEmpty(title)) meta.Title = title;
                if (string.IsNullOrEmpty(meta.Artist) && !string.IsNullOrEmpty(artist)) meta.Artist = artist;
                if (string.IsNullOrEmpty(meta.Album) && !string.IsNullOrEmpty(album)) meta.Album = album;
                if (string.IsNullOrEmpty(meta.Genre) && !string.IsNullOrEmpty(genre)) meta.Genre = genre;
                if (meta.TrackNumber <= 0 && trackNo > 0) meta.TrackNumber = trackNo;
                if (meta.Year <= 0 && year > 0) meta.Year = year;
            } catch {
                // FALL BACK TO DIRECT CONTAINER READERS ON HANDLER FAILURE
            } finally {
                if (store != null) {
                    try { Marshal.ReleaseComObject(store); } catch { }
                }
            }
        }

        private static string ReadPropString(IPropertyStore store, ref PROPERTYKEY key) {
            ShellPropVariant pv = new ShellPropVariant();
            try {
                if (store.GetValue(ref key, out pv) < 0) {
                    return string.Empty;
                }
                if (pv.vt == 31 || pv.vt == 8) {
                    return (pv.ptrVal != IntPtr.Zero) ? CleanTagValue(Marshal.PtrToStringUni(pv.ptrVal)) : string.Empty;
                }
                if (pv.vt == 30) {
                    return (pv.ptrVal != IntPtr.Zero) ? CleanTagValue(Marshal.PtrToStringAnsi(pv.ptrVal)) : string.Empty;
                }
                if (pv.vt == 0x101F && pv.vecCount > 0 && pv.vecPtr != IntPtr.Zero) {
                    int count = (int)Math.Min(pv.vecCount, 64u);
                    List<string> parts = new List<string>(count);
                    for (int i = 0; i < count; i++) {
                        IntPtr itemPtr = Marshal.ReadIntPtr(pv.vecPtr, i * IntPtr.Size);
                        if (itemPtr != IntPtr.Zero) {
                            string itemStr = CleanTagValue(Marshal.PtrToStringUni(itemPtr));
                            if (!string.IsNullOrEmpty(itemStr)) {
                                parts.Add(itemStr);
                            }
                        }
                    }
                    return string.Join(", ", parts);
                }
                if (pv.vt == 19) return pv.uintVal.ToString();
                if (pv.vt == 3) return pv.intVal.ToString();
                return string.Empty;
            } catch {
                return string.Empty;
            } finally {
                try { PropVariantClear(ref pv); } catch { }
            }
        }

        private static int ReadPropInt(IPropertyStore store, ref PROPERTYKEY key) {
            ShellPropVariant pv = new ShellPropVariant();
            try {
                if (store.GetValue(ref key, out pv) < 0) {
                    return 0;
                }
                if (pv.vt == 19) return (int)pv.uintVal;
                if (pv.vt == 3) return Math.Max(0, pv.intVal);
                if (pv.vt == 18) return (int)pv.ushortVal;
                if (pv.vt == 2) return Math.Max(0, (int)pv.shortVal);
                if (pv.vt == 31 || pv.vt == 8) {
                    return ParseLeadingInt((pv.ptrVal != IntPtr.Zero) ? Marshal.PtrToStringUni(pv.ptrVal) : string.Empty);
                }
                return 0;
            } catch {
                return 0;
            } finally {
                try { PropVariantClear(ref pv); } catch { }
            }
        }

        private static int ParseLeadingInt(string text) {
            if (string.IsNullOrWhiteSpace(text)) {
                return 0;
            }
            int slashIdx = text.IndexOf('/');
            string token = (slashIdx > 0) ? text.Substring(0, slashIdx) : text;
            int dashIdx = token.IndexOf('-');
            if (dashIdx == 4) {
                token = token.Substring(0, 4);
            }
            int parsed;
            return int.TryParse(token.Trim(), out parsed) ? Math.Max(0, parsed) : 0;
        }

        private static void TryReadId3Fallback(string filePath, AudioTrackMetadata meta) {
            try {
                using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    byte[] hdr = new byte[10];
                    if (fs.Read(hdr, 0, 10) == 10 && hdr[0] == 0x49 && hdr[1] == 0x44 && hdr[2] == 0x33) {
                        int verMajor = hdr[3];
                        int tagSize = ((hdr[6] & 0x7F) << 21) | ((hdr[7] & 0x7F) << 14) | ((hdr[8] & 0x7F) << 7) | (hdr[9] & 0x7F);
                        if (tagSize > 0 && tagSize <= 8388608) {
                            byte[] tagBytes = new byte[tagSize];
                            int totalRead = fs.Read(tagBytes, 0, tagSize);
                            int pos = 0;
                            if ((hdr[5] & 0x40) != 0 && totalRead >= 4) {
                                int extSize = (verMajor == 4)
                                    ? (((tagBytes[0] & 0x7F) << 21) | ((tagBytes[1] & 0x7F) << 14) | ((tagBytes[2] & 0x7F) << 7) | (tagBytes[3] & 0x7F))
                                    : ((tagBytes[0] << 24) | (tagBytes[1] << 16) | (tagBytes[2] << 8) | tagBytes[3]);
                                pos += Math.Max(4, extSize);
                            }

                            int frameHeaderLen = (verMajor == 2) ? 6 : 10;
                            string albumArtistFallback = string.Empty;
                            while (pos + frameHeaderLen <= totalRead) {
                                if (tagBytes[pos] == 0) {
                                    break;
                                }
                                string frameId;
                                int frameSize;
                                if (verMajor == 2) {
                                    frameId = Encoding.ASCII.GetString(tagBytes, pos, 3);
                                    frameSize = (tagBytes[pos + 3] << 16) | (tagBytes[pos + 4] << 8) | tagBytes[pos + 5];
                                } else {
                                    frameId = Encoding.ASCII.GetString(tagBytes, pos, 4);
                                    frameSize = (verMajor == 4)
                                        ? (((tagBytes[pos + 4] & 0x7F) << 21) | ((tagBytes[pos + 5] & 0x7F) << 14) | ((tagBytes[pos + 6] & 0x7F) << 7) | (tagBytes[pos + 7] & 0x7F))
                                        : ((tagBytes[pos + 4] << 24) | (tagBytes[pos + 5] << 16) | (tagBytes[pos + 6] << 8) | tagBytes[pos + 7]);
                                }
                                pos += frameHeaderLen;
                                if (frameSize <= 0 || pos + frameSize > totalRead) {
                                    break;
                                }
                                string decoded = DecodeId3TextFrame(tagBytes, pos, frameSize);
                                if (!string.IsNullOrEmpty(decoded)) {
                                    if (frameId == "TIT2" || frameId == "TT2") {
                                        if (string.IsNullOrEmpty(meta.Title)) meta.Title = decoded;
                                    } else if (frameId == "TPE1" || frameId == "TP1") {
                                        if (string.IsNullOrEmpty(meta.Artist)) meta.Artist = decoded;
                                    } else if (frameId == "TPE2" || frameId == "TP2") {
                                        if (string.IsNullOrEmpty(albumArtistFallback)) albumArtistFallback = decoded;
                                    } else if (frameId == "TALB" || frameId == "TAL") {
                                        if (string.IsNullOrEmpty(meta.Album)) meta.Album = decoded;
                                    } else if (frameId == "TCON" || frameId == "TCO") {
                                        if (string.IsNullOrEmpty(meta.Genre)) meta.Genre = decoded;
                                    } else if (frameId == "TRCK" || frameId == "TRK") {
                                        if (meta.TrackNumber == 0) meta.TrackNumber = ParseLeadingInt(decoded);
                                    } else if (frameId == "TYER" || frameId == "TDRC" || frameId == "TYE") {
                                        if (meta.Year == 0) meta.Year = ParseLeadingInt(decoded);
                                    }
                                }
                                pos += frameSize;
                            }
                            if (string.IsNullOrEmpty(meta.Artist) && !string.IsNullOrEmpty(albumArtistFallback)) {
                                meta.Artist = albumArtistFallback;
                            }
                        }
                    }

                    if ((string.IsNullOrEmpty(meta.Title) || string.IsNullOrEmpty(meta.Artist) || string.IsNullOrEmpty(meta.Album)) && fs.Length >= 128) {
                        fs.Seek(-128, SeekOrigin.End);
                        byte[] id3v1 = new byte[128];
                        if (fs.Read(id3v1, 0, 128) == 128 && id3v1[0] == (byte)'T' && id3v1[1] == (byte)'A' && id3v1[2] == (byte)'G') {
                            Encoding latin1 = Encoding.GetEncoding(28591);
                            if (string.IsNullOrEmpty(meta.Title)) meta.Title = CleanTagValue(latin1.GetString(id3v1, 3, 30));
                            if (string.IsNullOrEmpty(meta.Artist)) meta.Artist = CleanTagValue(latin1.GetString(id3v1, 33, 30));
                            if (string.IsNullOrEmpty(meta.Album)) meta.Album = CleanTagValue(latin1.GetString(id3v1, 63, 30));
                            if (meta.Year == 0) meta.Year = ParseLeadingInt(latin1.GetString(id3v1, 93, 4));
                        }
                    }
                }
            } catch {
                // IGNORE MALFORMED ID3
            }
        }

        private static string DecodeId3TextFrame(byte[] buf, int offset, int length) {
            if (length <= 1) {
                return string.Empty;
            }
            byte enc = buf[offset];
            int textOffset = offset + 1;
            int textLen = length - 1;
            Encoding decoder;
            if (enc == 0) {
                decoder = Encoding.GetEncoding(28591);
            } else if (enc == 1) {
                if (textLen >= 2 && buf[textOffset] == 0xFE && buf[textOffset + 1] == 0xFF) {
                    decoder = Encoding.BigEndianUnicode;
                    textOffset += 2;
                    textLen -= 2;
                } else if (textLen >= 2 && buf[textOffset] == 0xFF && buf[textOffset + 1] == 0xFE) {
                    decoder = Encoding.Unicode;
                    textOffset += 2;
                    textLen -= 2;
                } else {
                    decoder = Encoding.Unicode;
                }
            } else if (enc == 2) {
                decoder = Encoding.BigEndianUnicode;
            } else {
                decoder = Encoding.UTF8;
            }

            if (textLen <= 0) {
                return string.Empty;
            }
            return CleanTagValue(decoder.GetString(buf, textOffset, textLen));
        }

        private static void TryReadFlacFallback(string filePath, AudioTrackMetadata meta) {
            try {
                using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    byte[] magic = new byte[4];
                    if (fs.Read(magic, 0, 4) != 4 || magic[0] != (byte)'f' || magic[1] != (byte)'L' || magic[2] != (byte)'a' || magic[3] != (byte)'C') {
                        return;
                    }
                    byte[] blkHdr = new byte[4];
                    bool isLast = false;
                    while (!isLast && fs.Read(blkHdr, 0, 4) == 4) {
                        isLast = (blkHdr[0] & 0x80) != 0;
                        int blockType = blkHdr[0] & 0x7F;
                        int blockLen = (blkHdr[1] << 16) | (blkHdr[2] << 8) | blkHdr[3];
                        if (blockLen < 0 || blockLen > 4194304) {
                            break;
                        }
                        if (blockType == 4 && blockLen >= 8) {
                            byte[] commentBuf = new byte[blockLen];
                            if (fs.Read(commentBuf, 0, blockLen) != blockLen) {
                                break;
                            }
                            int vendorLen = BitConverter.ToInt32(commentBuf, 0);
                            int p = 4 + Math.Max(0, vendorLen);
                            if (p + 4 <= blockLen) {
                                uint commentCount = BitConverter.ToUInt32(commentBuf, p);
                                p += 4;
                                string albumArtistFallback = string.Empty;
                                for (uint c = 0; c < commentCount && p + 4 <= blockLen; c++) {
                                    int itemLen = BitConverter.ToInt32(commentBuf, p);
                                    p += 4;
                                    if (itemLen <= 0 || p + itemLen > blockLen) {
                                        break;
                                    }
                                    string entry = Encoding.UTF8.GetString(commentBuf, p, itemLen);
                                    p += itemLen;
                                    int eq = entry.IndexOf('=');
                                    if (eq <= 0) {
                                        continue;
                                    }
                                    string k = entry.Substring(0, eq).Trim().ToUpperInvariant();
                                    string v = CleanTagValue(entry.Substring(eq + 1));
                                    if (string.IsNullOrEmpty(v)) {
                                        continue;
                                    }
                                    if (k == "TITLE" && string.IsNullOrEmpty(meta.Title)) meta.Title = v;
                                    else if (k == "ARTIST" && string.IsNullOrEmpty(meta.Artist)) meta.Artist = v;
                                    else if (k == "ALBUMARTIST" && string.IsNullOrEmpty(albumArtistFallback)) albumArtistFallback = v;
                                    else if (k == "ALBUM" && string.IsNullOrEmpty(meta.Album)) meta.Album = v;
                                    else if (k == "GENRE" && string.IsNullOrEmpty(meta.Genre)) meta.Genre = v;
                                    else if (k == "TRACKNUMBER" && meta.TrackNumber == 0) meta.TrackNumber = ParseLeadingInt(v);
                                    else if ((k == "DATE" || k == "YEAR") && meta.Year == 0) meta.Year = ParseLeadingInt(v);
                                }
                                if (string.IsNullOrEmpty(meta.Artist) && !string.IsNullOrEmpty(albumArtistFallback)) {
                                    meta.Artist = albumArtistFallback;
                                }
                            }
                            break;
                        } else {
                            fs.Seek(blockLen, SeekOrigin.Current);
                        }
                    }
                }
            } catch {
                // IGNORE MALFORMED FLAC VORBIS COMMENTS
            }
        }

        private static void TryReadWavInfoFallback(string filePath, AudioTrackMetadata meta) {
            try {
                using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    byte[] riff = new byte[12];
                    if (fs.Read(riff, 0, 12) != 12) {
                        return;
                    }
                    if (riff[0] != (byte)'R' || riff[1] != (byte)'I' || riff[2] != (byte)'F' || riff[3] != (byte)'F' ||
                        riff[8] != (byte)'W' || riff[9] != (byte)'A' || riff[10] != (byte)'V' || riff[11] != (byte)'E') {
                        return;
                    }
                    byte[] hdr = new byte[8];
                    while (fs.Position + 8 <= fs.Length && fs.Read(hdr, 0, 8) == 8) {
                        string chunkId = Encoding.ASCII.GetString(hdr, 0, 4);
                        uint chunkSize = BitConverter.ToUInt32(hdr, 4);
                        long chunkDataStart = fs.Position;
                        long nextPos = chunkDataStart + chunkSize + (chunkSize & 1u);
                        if (chunkId == "LIST" && chunkSize >= 4 && chunkSize <= 1048576) {
                            long listEnd = Math.Min(fs.Length, chunkDataStart + chunkSize);
                            byte[] listType = new byte[4];
                            if (fs.Read(listType, 0, 4) == 4 && Encoding.ASCII.GetString(listType, 0, 4) == "INFO") {
                                while (fs.Position + 8 <= listEnd) {
                                    if (fs.Read(hdr, 0, 8) != 8) break;
                                    string subId = Encoding.ASCII.GetString(hdr, 0, 4);
                                    uint subSize = BitConverter.ToUInt32(hdr, 4);
                                    long subDataStart = fs.Position;
                                    long subNext = subDataStart + subSize + (subSize & 1u);
                                    if (subSize > 0 && subSize <= 65536 && subDataStart + subSize <= listEnd) {
                                        byte[] valBuf = new byte[subSize];
                                        if (fs.Read(valBuf, 0, (int)subSize) == (int)subSize) {
                                            string val = DecodeWavInfoString(valBuf);
                                            if (subId == "INAM" && string.IsNullOrEmpty(meta.Title)) meta.Title = val;
                                            else if (subId == "IART" && string.IsNullOrEmpty(meta.Artist)) meta.Artist = val;
                                            else if (subId == "IPRD" && string.IsNullOrEmpty(meta.Album)) meta.Album = val;
                                            else if (subId == "IGNR" && string.IsNullOrEmpty(meta.Genre)) meta.Genre = val;
                                            else if (subId == "ICRD" && meta.Year == 0) meta.Year = ParseLeadingInt(val);
                                            else if ((subId == "ITRK" || subId == "IPRT") && meta.TrackNumber == 0) meta.TrackNumber = ParseLeadingInt(val);
                                        }
                                    }
                                    if (subNext < subDataStart || subNext > nextPos) break;
                                    fs.Seek(subNext, SeekOrigin.Begin);
                                }
                            }
                        }
                        if (nextPos < chunkDataStart || nextPos > fs.Length) break;
                        fs.Seek(nextPos, SeekOrigin.Begin);
                    }
                }
            } catch {
                // IGNORE MALFORMED WAV LIST/INFO
            }
        }

        private static string DecodeWavInfoString(byte[] rawBytes) {
            if (rawBytes == null || rawBytes.Length == 0) {
                return string.Empty;
            }
            int len = rawBytes.Length;
            while (len > 0 && rawBytes[len - 1] == 0) {
                len--;
            }
            if (len <= 0) {
                return string.Empty;
            }
            try {
                UTF8Encoding strictUtf8 = new UTF8Encoding(false, true);
                return CleanTagValue(strictUtf8.GetString(rawBytes, 0, len));
            } catch {
                return CleanTagValue(Encoding.GetEncoding(1252).GetString(rawBytes, 0, len));
            }
        }
    }
}
'@ -Language CSharp
}





###############################################################################
#
# MM EQUALIZER ENGINE BRIDGE
#
# POWERSHELL FACTORY AND TEST HELPER WRAPPER FOR PSBOOMBOX NATIVE CLASSES
# (AUDIO ENGINE, DSP, ANALYZER, AND 60 FPS VISUALIZER CANVAS & RENDERER).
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
