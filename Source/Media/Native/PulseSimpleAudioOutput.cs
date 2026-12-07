using System;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

namespace PSBoombox {
    internal sealed class PulseSimpleAudioOutput : IAudioOutput {
        private const string PulseSimpleLib = "libpulse-simple.so.0";
        private const int PA_STREAM_PLAYBACK = 1;
        private const int PA_SAMPLE_FLOAT32LE = 5;
        private const uint PA_ATTR_DEFAULT = unchecked((uint)-1);

        [StructLayout(LayoutKind.Sequential)]
        private struct pa_sample_spec {
            public int format;
            public uint rate;
            public byte channels;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct pa_buffer_attr {
            public uint maxlength;
            public uint tlength;
            public uint prebuf;
            public uint minreq;
            public uint fragsize;
        }

        [DllImport(PulseSimpleLib, CallingConvention = CallingConvention.Cdecl)]
        private static extern IntPtr pa_simple_new(
            [MarshalAs(UnmanagedType.LPUTF8Str)] string server,
            [MarshalAs(UnmanagedType.LPUTF8Str)] string name,
            int dir,
            [MarshalAs(UnmanagedType.LPUTF8Str)] string dev,
            [MarshalAs(UnmanagedType.LPUTF8Str)] string streamName,
            ref pa_sample_spec ss,
            IntPtr map,
            ref pa_buffer_attr attr,
            out int error
        );

        [DllImport(PulseSimpleLib, CallingConvention = CallingConvention.Cdecl)]
        private static extern int pa_simple_write(IntPtr s, byte[] data, UIntPtr bytes, out int error);

        [DllImport(PulseSimpleLib, CallingConvention = CallingConvention.Cdecl)]
        private static extern int pa_simple_flush(IntPtr s, out int error);

        [DllImport(PulseSimpleLib, CallingConvention = CallingConvention.Cdecl)]
        private static extern int pa_simple_drain(IntPtr s, out int error);

        [DllImport(PulseSimpleLib, CallingConvention = CallingConvention.Cdecl)]
        private static extern void pa_simple_free(IntPtr s);

        private enum SinkMode {
            None,
            PulseSimple,
            PwCat,
            Paplay,
            Aplay
        }

        private SinkMode _mode = SinkMode.None;
        private IntPtr _paHandle = IntPtr.Zero;
        private Process _cliProcess;
        private Stream _cliStdin;
        private string _cliExecutable = string.Empty;
        private byte[] _byteBuffer = new byte[16384];
        private int _sampleRate = 44100;
        private int _channels = 2;
        private int _framesPerBuffer = 735;
        private bool _isOpen;
        private bool _paused;

        public WaitHandle WaitEvent { get { return null; } }
        public bool IsOpen { get { return _isOpen; } }
        public bool IsBlockingWrite { get { return true; } }
        public bool HasFreeSlot { get { return _isOpen && !_paused; } }
        public bool HasInFlightBuffers { get { return false; } }
        public int SampleRate { get { return _sampleRate; } }
        public int Channels { get { return _channels; } }
        public int FramesPerBuffer { get { return _framesPerBuffer; } }

        public bool Open(int sampleRate, int channels, int framesPerBuffer, out string errorMsg) {
            errorMsg = string.Empty;
            Close();

            _sampleRate = Math.Max(8000, sampleRate);
            _channels = Math.Clamp(channels, 1, 2);
            _framesPerBuffer = Math.Max(256, framesPerBuffer);
            _paused = false;

            if (TryOpenPulseSimple(out errorMsg)) {
                _mode = SinkMode.PulseSimple;
                _isOpen = true;
                return true;
            }

            if (TryOpenCliFallback(out errorMsg)) {
                _isOpen = true;
                return true;
            }

            return false;
        }

        private bool TryOpenPulseSimple(out string errorMsg) {
            errorMsg = string.Empty;
            IntPtr libHandle = IntPtr.Zero;
            if (!NativeLibrary.TryLoad(PulseSimpleLib, out libHandle)) {
                errorMsg = "libpulse-simple.so.0 not available.";
                return false;
            }
            NativeLibrary.Free(libHandle);

            try {
                pa_sample_spec ss = new pa_sample_spec {
                    format = PA_SAMPLE_FLOAT32LE,
                    rate = (uint)_sampleRate,
                    channels = (byte)_channels
                };

                // TARGET ~90 MS PLAYBACK LATENCY BUFFER
                uint targetBytes = (uint)Math.Max(4096, (_sampleRate * _channels * 4 * 90) / 1000);
                pa_buffer_attr attr = new pa_buffer_attr {
                    maxlength = PA_ATTR_DEFAULT,
                    tlength = targetBytes,
                    prebuf = PA_ATTR_DEFAULT,
                    minreq = PA_ATTR_DEFAULT,
                    fragsize = PA_ATTR_DEFAULT
                };

                int paError = 0;
                IntPtr handle = pa_simple_new(
                    null,
                    "PSBoombox",
                    PA_STREAM_PLAYBACK,
                    null,
                    "Audio Playback",
                    ref ss,
                    IntPtr.Zero,
                    ref attr,
                    out paError
                );

                if (handle == IntPtr.Zero) {
                    errorMsg = string.Format("pa_simple_new failed (error {0}).", paError);
                    return false;
                }

                _paHandle = handle;
                return true;
            } catch (Exception ex) {
                errorMsg = "PulseAudio initialization failed: " + ex.Message;
                return false;
            }
        }

        private bool TryOpenCliFallback(out string errorMsg) {
            errorMsg = string.Empty;

            string pwCat = FfmpegPipeAudio.ResolveExecutablePath("pw-cat");
            if (!string.IsNullOrEmpty(pwCat)) {
                _mode = SinkMode.PwCat;
                _cliExecutable = pwCat;
                if (SpawnCliSink(out errorMsg)) {
                    return true;
                }
            }

            string paplay = FfmpegPipeAudio.ResolveExecutablePath("paplay");
            if (!string.IsNullOrEmpty(paplay)) {
                _mode = SinkMode.Paplay;
                _cliExecutable = paplay;
                if (SpawnCliSink(out errorMsg)) {
                    return true;
                }
            }

            string aplay = FfmpegPipeAudio.ResolveExecutablePath("aplay");
            if (!string.IsNullOrEmpty(aplay)) {
                _mode = SinkMode.Aplay;
                _cliExecutable = aplay;
                if (SpawnCliSink(out errorMsg)) {
                    return true;
                }
            }

            _mode = SinkMode.None;
            _cliExecutable = string.Empty;
            errorMsg = "No Linux audio output backend available (libpulse-simple.so.0, pw-cat, paplay, or aplay).";
            return false;
        }

        private bool SpawnCliSink(out string errorMsg) {
            errorMsg = string.Empty;
            StopCliSink();

            try {
                ProcessStartInfo psi = new ProcessStartInfo {
                    FileName = _cliExecutable,
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    RedirectStandardInput = true,
                    RedirectStandardError = true
                };

                string rateStr = _sampleRate.ToString(CultureInfo.InvariantCulture);
                string chStr = _channels.ToString(CultureInfo.InvariantCulture);

                if (_mode == SinkMode.PwCat) {
                    psi.ArgumentList.Add("--playback");
                    psi.ArgumentList.Add("--raw");
                    psi.ArgumentList.Add("--format");
                    psi.ArgumentList.Add("f32");
                    psi.ArgumentList.Add("--rate");
                    psi.ArgumentList.Add(rateStr);
                    psi.ArgumentList.Add("--channels");
                    psi.ArgumentList.Add(chStr);
                    psi.ArgumentList.Add("-");
                } else if (_mode == SinkMode.Paplay) {
                    psi.ArgumentList.Add("--raw");
                    psi.ArgumentList.Add("--format=float32le");
                    psi.ArgumentList.Add("--rate=" + rateStr);
                    psi.ArgumentList.Add("--channels=" + chStr);
                    psi.ArgumentList.Add("--latency-msec=90");
                } else if (_mode == SinkMode.Aplay) {
                    psi.ArgumentList.Add("-q");
                    psi.ArgumentList.Add("-t");
                    psi.ArgumentList.Add("raw");
                    psi.ArgumentList.Add("-f");
                    psi.ArgumentList.Add("FLOAT_LE");
                    psi.ArgumentList.Add("-r");
                    psi.ArgumentList.Add(rateStr);
                    psi.ArgumentList.Add("-c");
                    psi.ArgumentList.Add(chStr);
                    psi.ArgumentList.Add("-");
                } else {
                    errorMsg = "Invalid CLI audio sink mode.";
                    return false;
                }

                Process proc = new Process { StartInfo = psi };
                proc.ErrorDataReceived += (sender, args) => { };
                if (!proc.Start()) {
                    proc.Dispose();
                    errorMsg = "Failed to start CLI audio sink.";
                    return false;
                }
                proc.BeginErrorReadLine();
                _cliProcess = proc;
                _cliStdin = proc.StandardInput.BaseStream;
                return true;
            } catch (Exception ex) {
                errorMsg = "Failed to launch Linux audio sink: " + ex.Message;
                return false;
            }
        }

        private void StopCliSink() {
            if (_cliStdin != null) {
                try { _cliStdin.Close(); } catch { }
                _cliStdin = null;
            }
            if (_cliProcess != null) {
                FfmpegPipeAudio.KillProcessTreeSafe(_cliProcess);
                _cliProcess = null;
            }
        }

        public bool Pause() {
            if (!_isOpen) {
                return false;
            }
            _paused = true;
            if (_mode == SinkMode.PulseSimple && _paHandle != IntPtr.Zero) {
                int err;
                pa_simple_flush(_paHandle, out err);
                return true;
            }
            StopCliSink();
            return true;
        }

        public bool Resume() {
            if (!_isOpen) {
                return false;
            }
            _paused = false;
            if (_mode != SinkMode.PulseSimple && _cliProcess == null) {
                string err;
                return SpawnCliSink(out err);
            }
            return true;
        }

        public void Reset() {
            if (!_isOpen) {
                return;
            }
            if (_mode == SinkMode.PulseSimple && _paHandle != IntPtr.Zero) {
                int err;
                pa_simple_flush(_paHandle, out err);
            } else if (_mode != SinkMode.PulseSimple) {
                StopCliSink();
                if (!_paused) {
                    string err;
                    SpawnCliSink(out err);
                }
            }
        }

        public int ReclaimCompletedFrames(out int completedBlocks) {
            completedBlocks = 0;
            return 0;
        }

        public bool WriteBlock(float[] interleavedFloats, int frameCount) {
            if (!_isOpen || _paused || interleavedFloats == null || frameCount <= 0) {
                return false;
            }

            int sampleCount = frameCount * _channels;
            int byteCount = sampleCount * 4;
            if (_byteBuffer.Length < byteCount) {
                _byteBuffer = new byte[byteCount];
            }

            if (BitConverter.IsLittleEndian) {
                Buffer.BlockCopy(interleavedFloats, 0, _byteBuffer, 0, byteCount);
            } else {
                for (int i = 0; i < sampleCount; i++) {
                    int bits = BitConverter.SingleToInt32Bits(interleavedFloats[i]);
                    int b = i * 4;
                    _byteBuffer[b] = (byte)(bits & 0xFF);
                    _byteBuffer[b + 1] = (byte)((bits >> 8) & 0xFF);
                    _byteBuffer[b + 2] = (byte)((bits >> 16) & 0xFF);
                    _byteBuffer[b + 3] = (byte)((bits >> 24) & 0xFF);
                }
            }

            if (_mode == SinkMode.PulseSimple && _paHandle != IntPtr.Zero) {
                int err;
                return pa_simple_write(_paHandle, _byteBuffer, (UIntPtr)byteCount, out err) >= 0;
            }

            if (_cliStdin == null) {
                string err;
                if (!SpawnCliSink(out err)) {
                    return false;
                }
            }

            try {
                _cliStdin.Write(_byteBuffer, 0, byteCount);
                _cliStdin.Flush();
                return true;
            } catch {
                return false;
            }
        }

        public void Drain() {
            if (!_isOpen) {
                return;
            }
            if (_mode == SinkMode.PulseSimple && _paHandle != IntPtr.Zero) {
                int err;
                pa_simple_drain(_paHandle, out err);
            } else if (_cliProcess != null) {
                if (_cliStdin != null) {
                    try { _cliStdin.Close(); } catch { }
                    _cliStdin = null;
                }
                try { _cliProcess.WaitForExit(1500); } catch { }
                StopCliSink();
            }
        }

        public void Close() {
            _isOpen = false;
            _paused = false;
            if (_paHandle != IntPtr.Zero) {
                int err;
                try { pa_simple_flush(_paHandle, out err); } catch { }
                try { pa_simple_free(_paHandle); } catch { }
                _paHandle = IntPtr.Zero;
            }
            StopCliSink();
            _mode = SinkMode.None;
        }

        public void Dispose() {
            Close();
        }
    }
}
