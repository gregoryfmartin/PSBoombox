using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Threading;

namespace PSBoombox {
    public static class FfmpegPipeAudio {
        private static readonly string[] UnixFallbackDirs = new string[] {
            "/opt/homebrew/bin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin"
        };

        public static bool IsFfmpegAvailable() {
            return !string.IsNullOrEmpty(ResolveExecutablePath("ffmpeg"));
        }

        internal static bool IsOggOrOpusSource(string pathOrUrl) {
            if (string.IsNullOrWhiteSpace(pathOrUrl)) {
                return false;
            }
            string clean = pathOrUrl.Trim();
            int qIdx = clean.IndexOf('?');
            if (qIdx >= 0) {
                clean = clean.Substring(0, qIdx);
            }
            int fIdx = clean.IndexOf('#');
            if (fIdx >= 0) {
                clean = clean.Substring(0, fIdx);
            }
            string ext = Path.GetExtension(clean).ToLowerInvariant();
            return ext == ".ogg" || ext == ".oga" || ext == ".opus";
        }

        internal static bool TryOpenDecoder(string filePath, int requestedRate, int requestedChannels, out IAudioDecoder openedDecoder, out string errorMsg) {
            openedDecoder = null;
            errorMsg = string.Empty;
            bool isWindows = RuntimeInformation.IsOSPlatform(OSPlatform.Windows);

            IAudioDecoder primary = isWindows
                ? (IAudioDecoder)new WindowsMediaFoundationDecoder()
                : (IAudioDecoder)new FfmpegPipeAudioDecoder();

            if (primary.Open(filePath, requestedRate, requestedChannels, out errorMsg)) {
                openedDecoder = primary;
                return true;
            }

            string primaryError = errorMsg;
            primary.Dispose();

            if (isWindows) {
                if (IsFfmpegAvailable()) {
                    FfmpegPipeAudioDecoder ffDecoder = new FfmpegPipeAudioDecoder();
                    string ffErr;
                    int ffRate = (requestedRate > 0) ? requestedRate : 44100;
                    int ffCh = (requestedChannels > 0) ? requestedChannels : 2;
                    if (ffDecoder.Open(filePath, ffRate, ffCh, out ffErr)) {
                        openedDecoder = ffDecoder;
                        errorMsg = string.Empty;
                        return true;
                    }
                    ffDecoder.Dispose();
                    errorMsg = !string.IsNullOrEmpty(ffErr) ? ffErr : primaryError;
                } else if (IsOggOrOpusSource(filePath)) {
                    errorMsg = "Install Microsoft Web Media Extensions or ffmpeg for Ogg/Opus playback on Windows.";
                }
            }

            return false;
        }

        public static string ResolveExecutablePath(string executableName) {
            if (string.IsNullOrWhiteSpace(executableName)) {
                return string.Empty;
            }

            bool isWin = RuntimeInformation.IsOSPlatform(OSPlatform.Windows);
            string[] candidates = isWin
                ? new string[] { executableName + ".exe", executableName }
                : new string[] { executableName };

            string pathEnv = Environment.GetEnvironmentVariable("PATH");
            if (!string.IsNullOrEmpty(pathEnv)) {
                string[] dirs = pathEnv.Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries);
                for (int d = 0; d < dirs.Length; d++) {
                    string dir = dirs[d].Trim().Trim('"');
                    if (string.IsNullOrEmpty(dir)) {
                        continue;
                    }
                    for (int c = 0; c < candidates.Length; c++) {
                        try {
                            string full = Path.Combine(dir, candidates[c]);
                            if (File.Exists(full)) {
                                return full;
                            }
                        } catch {
                            // IGNORE INVALID PATH ENTRIES
                        }
                    }
                }
            }

            if (!isWin) {
                for (int d = 0; d < UnixFallbackDirs.Length; d++) {
                    try {
                        string full = Path.Combine(UnixFallbackDirs[d], executableName);
                        if (File.Exists(full)) {
                            return full;
                        }
                    } catch {
                        // IGNORE ACCESS ERRORS
                    }
                }
            }

            return string.Empty;
        }

        internal static void KillProcessTreeSafe(Process proc) {
            if (proc == null) {
                return;
            }
            try {
                if (!proc.HasExited) {
                    proc.Kill(true);
                }
            } catch {
                try {
                    if (!proc.HasExited) {
                        proc.Kill();
                    }
                } catch {
                    // IGNORE EXIT RACE
                }
            }
            try {
                proc.WaitForExit(1000);
            } catch {
                // IGNORE WAIT ERRORS
            }
            try {
                proc.Dispose();
            } catch {
                // IGNORE DISPOSE ERRORS
            }
        }
    }

    internal sealed class FfmpegPipeAudioDecoder : IAudioDecoder {
        private Process _process;
        private Stream _stdout;
        private string _ffmpegPath = string.Empty;
        private string _sourcePathOrUrl = string.Empty;
        private int _sampleRate = 44100;
        private int _channels = 2;
        private int _durationMs;
        private bool _endOfStream;
        private string _lastStderr = string.Empty;
        private byte[] _readBuffer = new byte[16384];
        private readonly byte[] _partialBytes = new byte[16];
        private int _partialCount;

        public int SampleRate { get { return _sampleRate; } }
        public int Channels { get { return _channels; } }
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

            _ffmpegPath = FfmpegPipeAudio.ResolveExecutablePath("ffmpeg");
            if (string.IsNullOrEmpty(_ffmpegPath)) {
                errorMsg = "ffmpeg was not found on PATH. Install ffmpeg to enable audio playback.";
                return false;
            }

            _sourcePathOrUrl = pathOrUrl;
            _sampleRate = (targetSampleRate > 0) ? targetSampleRate : 44100;
            _channels = (targetChannels > 0) ? Math.Clamp(targetChannels, 1, 2) : 2;
            _durationMs = ProbeDurationMs(pathOrUrl, isRemoteUrl ? 4000 : 3000);

            if (!SpawnFfmpegAt(0, out errorMsg)) {
                Close();
                return false;
            }

            return true;
        }

        public bool TryReconfigureSampleRate(int sampleRate, out string errorMsg) {
            errorMsg = string.Empty;
            if (string.IsNullOrEmpty(_sourcePathOrUrl) || sampleRate <= 0) {
                errorMsg = "Decoder is not open.";
                return false;
            }
            _sampleRate = sampleRate;
            StopProcess();
            return SpawnFfmpegAt(0, out errorMsg);
        }

        private static int ProbeDurationMs(string pathOrUrl, int timeoutMs) {
            string ffprobePath = FfmpegPipeAudio.ResolveExecutablePath("ffprobe");
            if (string.IsNullOrEmpty(ffprobePath)) {
                return 0;
            }

            Process probe = null;
            try {
                ProcessStartInfo psi = new ProcessStartInfo {
                    FileName = ffprobePath,
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true
                };
                psi.ArgumentList.Add("-v");
                psi.ArgumentList.Add("error");
                psi.ArgumentList.Add("-show_entries");
                psi.ArgumentList.Add("format=duration");
                psi.ArgumentList.Add("-of");
                psi.ArgumentList.Add("default=noprint_wrappers=1:nokey=1");
                psi.ArgumentList.Add(pathOrUrl);

                probe = Process.Start(psi);
                if (probe == null) {
                    return 0;
                }

                probe.BeginErrorReadLine();
                string stdoutText = string.Empty;
                Thread readThread = new Thread(() => {
                    try {
                        stdoutText = probe.StandardOutput.ReadToEnd();
                    } catch {
                        // IGNORE READ ERRORS ON TIMEOUT
                    }
                });
                readThread.IsBackground = true;
                readThread.Start();

                if (!probe.WaitForExit(timeoutMs)) {
                    FfmpegPipeAudio.KillProcessTreeSafe(probe);
                    probe = null;
                    return 0;
                }

                readThread.Join(250);
                if (!string.IsNullOrWhiteSpace(stdoutText)) {
                    string firstLine = stdoutText.Trim();
                    int nl = firstLine.IndexOfAny(new char[] { '\r', '\n' });
                    if (nl >= 0) {
                        firstLine = firstLine.Substring(0, nl).Trim();
                    }
                    double seconds;
                    if (double.TryParse(firstLine, NumberStyles.Float, CultureInfo.InvariantCulture, out seconds) &&
                        !double.IsNaN(seconds) &&
                        !double.IsInfinity(seconds) &&
                        seconds > 0.0) {
                        double ms = seconds * 1000.0;
                        if (ms < int.MaxValue) {
                            return (int)Math.Round(ms);
                        }
                    }
                }
            } catch {
                // GRACEFULLY RETURN 0 FOR UNKNOWN OR LIVE STREAMS
            } finally {
                if (probe != null) {
                    FfmpegPipeAudio.KillProcessTreeSafe(probe);
                }
            }

            return 0;
        }

        private bool SpawnFfmpegAt(int startMs, out string errorMsg) {
            errorMsg = string.Empty;
            _partialCount = 0;
            _endOfStream = false;
            _lastStderr = string.Empty;

            try {
                ProcessStartInfo psi = new ProcessStartInfo {
                    FileName = _ffmpegPath,
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true
                };

                psi.ArgumentList.Add("-nostdin");
                psi.ArgumentList.Add("-hide_banner");
                psi.ArgumentList.Add("-loglevel");
                psi.ArgumentList.Add("error");

                if (startMs > 0) {
                    double sec = startMs / 1000.0;
                    psi.ArgumentList.Add("-ss");
                    psi.ArgumentList.Add(sec.ToString("0.###", CultureInfo.InvariantCulture));
                }

                psi.ArgumentList.Add("-i");
                psi.ArgumentList.Add(_sourcePathOrUrl);
                psi.ArgumentList.Add("-vn");
                psi.ArgumentList.Add("-sn");
                psi.ArgumentList.Add("-dn");
                psi.ArgumentList.Add("-f");
                psi.ArgumentList.Add("f32le");
                psi.ArgumentList.Add("-ac");
                psi.ArgumentList.Add(_channels.ToString(CultureInfo.InvariantCulture));
                psi.ArgumentList.Add("-ar");
                psi.ArgumentList.Add(_sampleRate.ToString(CultureInfo.InvariantCulture));
                psi.ArgumentList.Add("pipe:1");

                Process proc = new Process { StartInfo = psi };
                proc.ErrorDataReceived += (sender, args) => {
                    if (!string.IsNullOrWhiteSpace(args.Data)) {
                        _lastStderr = args.Data.Trim();
                    }
                };

                if (!proc.Start()) {
                    proc.Dispose();
                    errorMsg = "Failed to start ffmpeg decoder process.";
                    return false;
                }

                proc.BeginErrorReadLine();
                _process = proc;
                _stdout = proc.StandardOutput.BaseStream;
                return true;
            } catch (Exception ex) {
                errorMsg = "Failed to start ffmpeg: " + ex.Message;
                return false;
            }
        }

        public bool Seek(int targetMs) {
            if (string.IsNullOrEmpty(_sourcePathOrUrl) || string.IsNullOrEmpty(_ffmpegPath)) {
                return false;
            }

            int clampedMs = (_durationMs > 0) ? Math.Clamp(targetMs, 0, _durationMs) : Math.Max(0, targetMs);
            StopProcess();
            string err;
            return SpawnFfmpegAt(clampedMs, out err);
        }

        public int ReadFloatFrames(float[] destination, int frameCount) {
            if (destination == null || frameCount <= 0 || _stdout == null || _endOfStream) {
                return 0;
            }

            int frameBytes = _channels * 4;
            int maxFrames = Math.Min(frameCount, destination.Length / _channels);
            if (maxFrames <= 0) {
                return 0;
            }

            int targetBytes = maxFrames * frameBytes;
            if (_readBuffer.Length < targetBytes) {
                _readBuffer = new byte[targetBytes];
            }

            int totalBytes = 0;
            if (_partialCount > 0) {
                int copyPartial = Math.Min(_partialCount, targetBytes);
                Buffer.BlockCopy(_partialBytes, 0, _readBuffer, 0, copyPartial);
                totalBytes = copyPartial;
                _partialCount -= copyPartial;
                if (_partialCount > 0) {
                    Buffer.BlockCopy(_partialBytes, copyPartial, _partialBytes, 0, _partialCount);
                }
            }

            while (totalBytes < targetBytes) {
                int read = 0;
                try {
                    read = _stdout.Read(_readBuffer, totalBytes, targetBytes - totalBytes);
                } catch {
                    read = 0;
                }
                if (read <= 0) {
                    _endOfStream = true;
                    break;
                }
                totalBytes += read;
            }

            int completeFrames = totalBytes / frameBytes;
            int completeBytes = completeFrames * frameBytes;
            int leftover = totalBytes - completeBytes;
            if (leftover > 0 && leftover <= _partialBytes.Length) {
                Buffer.BlockCopy(_readBuffer, completeBytes, _partialBytes, 0, leftover);
                _partialCount = leftover;
            }

            if (completeFrames <= 0) {
                return 0;
            }

            int floatCount = completeFrames * _channels;
            if (BitConverter.IsLittleEndian) {
                Buffer.BlockCopy(_readBuffer, 0, destination, 0, completeBytes);
            } else {
                for (int i = 0; i < floatCount; i++) {
                    int b = i * 4;
                    int bits = _readBuffer[b] | (_readBuffer[b + 1] << 8) | (_readBuffer[b + 2] << 16) | (_readBuffer[b + 3] << 24);
                    destination[i] = BitConverter.Int32BitsToSingle(bits);
                }
            }

            return completeFrames;
        }

        private void StopProcess() {
            _stdout = null;
            if (_process != null) {
                FfmpegPipeAudio.KillProcessTreeSafe(_process);
                _process = null;
            }
            _partialCount = 0;
        }

        public void Close() {
            StopProcess();
            _sourcePathOrUrl = string.Empty;
            _durationMs = 0;
            _endOfStream = false;
        }

        public void Dispose() {
            Close();
        }
    }

    public sealed class FfmpegAacAdtsEncoder : IRadioAudioEncoder {
        internal sealed class AdtsFrameParser {
            private byte[] _buffer = new byte[16384];
            private int _length;

            public void Append(byte[] data, int offset, int count, List<byte[]> outFrames) {
                if (data == null || count <= 0 || outFrames == null) {
                    return;
                }

                if (_length + count > _buffer.Length) {
                    int newSize = Math.Max(_buffer.Length * 2, _length + count);
                    byte[] grown = new byte[newSize];
                    if (_length > 0) {
                        Buffer.BlockCopy(_buffer, 0, grown, 0, _length);
                    }
                    _buffer = grown;
                }

                Buffer.BlockCopy(data, offset, _buffer, _length, count);
                _length += count;

                int pos = 0;
                while (pos + 7 <= _length) {
                    // 12-BIT ADTS SYNCWORD 0xFFF + 2-BIT LAYER MUST BE 00
                    if (_buffer[pos] != 0xFF || (_buffer[pos + 1] & 0xF6) != 0xF0) {
                        pos++;
                        continue;
                    }

                    // SAMPLING FREQUENCY INDEX 15 IS FORBIDDEN IN ISO/IEC 13818-7
                    int freqIdx = (_buffer[pos + 2] >> 2) & 0x0F;
                    if (freqIdx == 15) {
                        pos++;
                        continue;
                    }

                    bool hasCrc = (_buffer[pos + 1] & 0x01) == 0;
                    int minHeaderLen = hasCrc ? 9 : 7;

                    // 13-BIT AAC_FRAME_LENGTH ACROSS BYTES 3..5
                    int frameLen = ((_buffer[pos + 3] & 0x03) << 11) |
                                   (_buffer[pos + 4] << 3) |
                                   ((_buffer[pos + 5] & 0xE0) >> 5);

                    if (frameLen < minHeaderLen) {
                        pos++;
                        continue;
                    }

                    if (pos + frameLen > _length) {
                        // INCOMPLETE FRAME AT BUFFER TAIL; RETAIN FOR NEXT READ
                        break;
                    }

                    byte[] frame = new byte[frameLen];
                    Buffer.BlockCopy(_buffer, pos, frame, 0, frameLen);
                    outFrames.Add(frame);
                    pos += frameLen;
                }

                if (pos > 0) {
                    int remaining = _length - pos;
                    if (remaining > 0) {
                        Buffer.BlockCopy(_buffer, pos, _buffer, 0, remaining);
                    }
                    _length = remaining;
                }
            }
        }

        private Process _process;
        private Stream _stdin;
        private Thread _readerThread;
        private readonly ConcurrentQueue<byte[]> _outputQueue = new ConcurrentQueue<byte[]>();
        private volatile bool _disposed;
        private string _lastStderr = string.Empty;

        public static List<byte[]> ExtractAdtsFramesForTest(byte[] rawStream) {
            List<byte[]> frames = new List<byte[]>();
            if (rawStream == null || rawStream.Length == 0) {
                return frames;
            }
            AdtsFrameParser parser = new AdtsFrameParser();
            parser.Append(rawStream, 0, rawStream.Length, frames);
            return frames;
        }

        public bool Initialize(int bitrateKbps, out string errorMsg) {
            errorMsg = string.Empty;
            Dispose();
            _disposed = false;

            string ffmpegPath = FfmpegPipeAudio.ResolveExecutablePath("ffmpeg");
            if (string.IsNullOrEmpty(ffmpegPath)) {
                errorMsg = "ffmpeg was not found on PATH. Install ffmpeg to enable Radio Mode broadcasting.";
                return false;
            }

            int clampedBitrate = Math.Clamp(bitrateKbps, 96, 192);

            try {
                ProcessStartInfo psi = new ProcessStartInfo {
                    FileName = ffmpegPath,
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    RedirectStandardInput = true,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true
                };

                psi.ArgumentList.Add("-nostdin");
                psi.ArgumentList.Add("-hide_banner");
                psi.ArgumentList.Add("-loglevel");
                psi.ArgumentList.Add("error");
                psi.ArgumentList.Add("-f");
                psi.ArgumentList.Add("s16le");
                psi.ArgumentList.Add("-ar");
                psi.ArgumentList.Add("44100");
                psi.ArgumentList.Add("-ac");
                psi.ArgumentList.Add("2");
                psi.ArgumentList.Add("-i");
                psi.ArgumentList.Add("pipe:0");
                psi.ArgumentList.Add("-c:a");
                psi.ArgumentList.Add("aac");
                psi.ArgumentList.Add("-profile:a");
                psi.ArgumentList.Add("aac_low");
                psi.ArgumentList.Add("-b:a");
                psi.ArgumentList.Add(clampedBitrate.ToString(CultureInfo.InvariantCulture) + "k");
                psi.ArgumentList.Add("-f");
                psi.ArgumentList.Add("adts");
                psi.ArgumentList.Add("-flush_packets");
                psi.ArgumentList.Add("1");
                psi.ArgumentList.Add("pipe:1");

                Process proc = new Process { StartInfo = psi };
                proc.ErrorDataReceived += (sender, args) => {
                    if (!string.IsNullOrWhiteSpace(args.Data)) {
                        _lastStderr = args.Data.Trim();
                    }
                };

                if (!proc.Start()) {
                    proc.Dispose();
                    errorMsg = "Failed to start ffmpeg AAC encoder process.";
                    return false;
                }

                proc.BeginErrorReadLine();
                _process = proc;
                _stdin = proc.StandardInput.BaseStream;

                Stream stdoutStream = proc.StandardOutput.BaseStream;
                _readerThread = new Thread(() => ReadStdoutLoop(stdoutStream));
                _readerThread.IsBackground = true;
                _readerThread.Name = "PSBoomboxFfmpegAacReader";
                _readerThread.Start();

                return true;
            } catch (Exception ex) {
                errorMsg = "Failed to initialize ffmpeg AAC encoder: " + ex.Message;
                Dispose();
                return false;
            }
        }

        private void ReadStdoutLoop(Stream stdoutStream) {
            AdtsFrameParser parser = new AdtsFrameParser();
            byte[] readBuf = new byte[8192];
            List<byte[]> parsedBatch = new List<byte[]>(8);

            try {
                while (!_disposed) {
                    int read = stdoutStream.Read(readBuf, 0, readBuf.Length);
                    if (read <= 0) {
                        break;
                    }
                    parsedBatch.Clear();
                    parser.Append(readBuf, 0, read, parsedBatch);
                    for (int i = 0; i < parsedBatch.Count; i++) {
                        _outputQueue.Enqueue(parsedBatch[i]);
                    }
                }
            } catch {
                // PIPE CLOSED ON SHUTDOWN
            }
        }

        public List<byte[]> EncodePcmFrame(byte[] pcmBytes, int byteCount) {
            List<byte[]> outputs = new List<byte[]>();
            if (_disposed || _stdin == null || pcmBytes == null || byteCount <= 0) {
                return outputs;
            }

            try {
                _stdin.Write(pcmBytes, 0, byteCount);
                _stdin.Flush();
            } catch {
                // ENCODER PROCESS EXITED
            }

            byte[] frame;
            while (_outputQueue.TryDequeue(out frame)) {
                outputs.Add(frame);
            }

            return outputs;
        }

        public void Dispose() {
            _disposed = true;
            if (_stdin != null) {
                try { _stdin.Close(); } catch { }
                _stdin = null;
            }
            if (_process != null) {
                FfmpegPipeAudio.KillProcessTreeSafe(_process);
                _process = null;
            }
            if (_readerThread != null) {
                try { _readerThread.Join(1000); } catch { }
                _readerThread = null;
            }
            byte[] discarded;
            while (_outputQueue.TryDequeue(out discarded)) {
            }
        }
    }
}
