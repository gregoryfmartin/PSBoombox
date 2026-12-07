using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Threading;

namespace PSBoombox {
    public sealed class NativeAudioEngine : IDisposable {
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

        private sealed class AudioAnalysisBlock {
            public float[] PostEqMono;
            public int Frames;
            public float LeftRms;
            public float RightRms;
        }

        private readonly EqualizerDsp _dsp = new EqualizerDsp();
        private readonly AudioAnalyzer _analyzer = new AudioAnalyzer();
        private readonly object _cmdLock = new object();
        private readonly Queue<EngineCommand> _cmdQueue = new Queue<EngineCommand>();
        private readonly AutoResetEvent _wakeEvent = new AutoResetEvent(false);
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
        private MediaFoundationThreadScope _mfScope;
        private IAudioDecoder _decoder;
        private IAudioOutput _output;
        private int _outputChannels = 2;
        private int _sampleRate = 44100;
        private int _framesPerBuffer = 735;
        private long _seekBaseMs;
        private long _completedFrames;
        private bool _needsFlushOnResume;
        private float[] _dspWorkBuffer = new float[4096];
        private readonly float[][] _monoPool = new float[16][];
        private int _monoPoolIndex;
        private readonly Queue<AudioAnalysisBlock> _inFlightAnalysis = new Queue<AudioAnalysisBlock>();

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

        private static IAudioOutput CreatePlatformOutput() {
            if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) {
                return new WinMMWaveOutOutput();
            }
            if (RuntimeInformation.IsOSPlatform(OSPlatform.OSX)) {
                return new CoreAudioQueueOutput();
            }
            return new PulseSimpleAudioOutput();
        }

        private static IAudioDecoder CreatePlatformDecoder() {
            if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) {
                return new WindowsMediaFoundationDecoder();
            }
            return new FfmpegPipeAudioDecoder();
        }

        private void WorkerLoop() {
            using (MediaFoundationThreadScope mfScope = new MediaFoundationThreadScope()) {
                _mfScope = mfScope;
                _output = CreatePlatformOutput();

                WaitHandle[] waitHandles = (_output.WaitEvent != null)
                    ? new WaitHandle[] { _wakeEvent, _output.WaitEvent }
                    : new WaitHandle[] { _wakeEvent };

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

                    bool wroteBlocking = false;
                    if (_isPlaying && !_isPaused && _output != null && _output.IsOpen) {
                        wroteBlocking = PumpAudioBuffers();
                    }

                    if (!exitLoop) {
                        if (wroteBlocking && _isPlaying && !_isPaused) {
                            // BLOCKING OUTPUT PACES ITSELF; CHECK COMMAND QUEUE IMMEDIATELY
                            continue;
                        }
                        int waitMs = (_isPlaying && !_isPaused) ? 8 : 100;
                        WaitHandle.WaitAny(waitHandles, waitMs);
                    }
                }

                if (_output != null) {
                    _output.Dispose();
                    _output = null;
                }
                _mfScope = null;
            }
        }

        private bool ExecuteLoad(string filePath, out string errorMsg) {
            errorMsg = string.Empty;
            ExecuteStop();

            bool isWindows = RuntimeInformation.IsOSPlatform(OSPlatform.Windows);
            if (isWindows && (_mfScope == null || !_mfScope.IsInitialized)) {
                errorMsg = "Windows Media Foundation failed to initialize.";
                return false;
            }

            IAudioDecoder decoder = CreatePlatformDecoder();
            try {
                int requestedRate = isWindows ? 0 : 44100;
                int requestedChannels = isWindows ? 0 : 2;
                if (!decoder.Open(filePath, requestedRate, requestedChannels, out errorMsg)) {
                    decoder.Dispose();
                    return false;
                }

                _sampleRate = decoder.SampleRate;
                _outputChannels = decoder.Channels;
                _framesPerBuffer = Math.Max(256, _sampleRate / 60);

                if (!_output.Open(_sampleRate, _outputChannels, _framesPerBuffer, out errorMsg)) {
                    if (isWindows && _sampleRate != 48000) {
                        string resampleErr;
                        if (decoder.TryReconfigureSampleRate(48000, out resampleErr)) {
                            _sampleRate = decoder.SampleRate;
                            _outputChannels = decoder.Channels;
                            _framesPerBuffer = Math.Max(256, _sampleRate / 60);
                            if (!_output.Open(_sampleRate, _outputChannels, _framesPerBuffer, out errorMsg)) {
                                decoder.Dispose();
                                return false;
                            }
                        } else {
                            decoder.Dispose();
                            return false;
                        }
                    } else {
                        decoder.Dispose();
                        return false;
                    }
                }

                _decoder = decoder;
                decoder = null;

                _dsp.ConfigureFormat(_sampleRate, _outputChannels);
                _dsp.ResetStates();
                _analyzer.Configure(_sampleRate);
                _analyzer.Reset();

                _inFlightAnalysis.Clear();
                _seekBaseMs = 0;
                _completedFrames = 0;
                _needsFlushOnResume = false;
                _hasTrackEnded = false;

                _durationMs = _decoder.DurationMs;
                _positionMs = 0;
                _isLoaded = true;
                _isPaused = false;
                _isPlaying = true;
                _lastError = string.Empty;

                PumpAudioBuffers();
                return true;
            } catch (Exception ex) {
                errorMsg = ex.Message;
                if (decoder != null) {
                    decoder.Dispose();
                }
                ExecuteStop();
                return false;
            }
        }

        private void ExecuteStop() {
            _isPlaying = false;
            _isPaused = false;
            _isLoaded = false;

            if (_output != null) {
                _output.Close();
            }

            if (_decoder != null) {
                _decoder.Dispose();
                _decoder = null;
            }

            _inFlightAnalysis.Clear();
            _seekBaseMs = 0;
            _completedFrames = 0;
            _needsFlushOnResume = false;
            _positionMs = 0;
            _hasTrackEnded = false;
            _analyzer.Reset();
        }

        private bool ExecutePause() {
            if (!_isPlaying || _isPaused || _output == null || !_output.IsOpen) {
                return false;
            }
            if (!_output.Pause()) {
                return false;
            }
            _isPaused = true;
            _isPlaying = false;
            return true;
        }

        private bool ExecuteResume() {
            if (!_isPaused || _output == null || !_output.IsOpen) {
                return false;
            }
            if (!_output.Resume()) {
                return false;
            }
            _isPaused = false;
            _isPlaying = true;
            _needsFlushOnResume = false;
            PumpAudioBuffers();
            return true;
        }

        private bool ExecuteSeek(int targetMs) {
            if (_decoder == null || _output == null || !_output.IsOpen) {
                return false;
            }

            int clampedMs = (_durationMs > 0) ? Math.Clamp(targetMs, 0, _durationMs) : Math.Max(0, targetMs);
            bool wasPaused = _isPaused;

            _output.Reset();
            _inFlightAnalysis.Clear();

            if (!_decoder.Seek(clampedMs)) {
                return false;
            }

            _dsp.ResetStates();
            _analyzer.Reset();
            _hasTrackEnded = false;
            _seekBaseMs = clampedMs;
            _completedFrames = 0;
            _positionMs = clampedMs;

            if (wasPaused) {
                _output.Pause();
                _needsFlushOnResume = true;
            } else {
                _needsFlushOnResume = false;
                PumpAudioBuffers();
            }

            return true;
        }

        private float[] RentMonoBuffer(int frameCount) {
            int idx = _monoPoolIndex;
            _monoPoolIndex = (_monoPoolIndex + 1) & 15;
            float[] buf = _monoPool[idx];
            if (buf == null || buf.Length < frameCount) {
                buf = new float[frameCount];
                _monoPool[idx] = buf;
            }
            return buf;
        }

        private bool PumpAudioBuffers() {
            if (_decoder == null || _output == null || !_output.IsOpen || _needsFlushOnResume) {
                return false;
            }

            int neededSamples = _framesPerBuffer * _outputChannels;
            if (_dspWorkBuffer.Length < neededSamples) {
                _dspWorkBuffer = new float[neededSamples];
            }

            if (_output.IsBlockingWrite) {
                return PumpBlockingBlock();
            }

            PumpRingBuffers();
            return false;
        }

        private bool PumpBlockingBlock() {
            int framesRead = _decoder.ReadFloatFrames(_dspWorkBuffer, _framesPerBuffer);
            if (framesRead > 0) {
                double vol = Volatile.Read(ref _volumePercent) / 100.0;
                float[] postEqMono = RentMonoBuffer(framesRead);
                float leftRms;
                float rightRms;
                _dsp.ProcessInterleavedFloat(_dspWorkBuffer, framesRead, _outputChannels, vol, _isMuted, postEqMono, out leftRms, out rightRms);

                _analyzer.PushBlock(postEqMono, framesRead, leftRms, rightRms);
                bool ok = _output.WriteBlock(_dspWorkBuffer, framesRead);
                if (!ok) {
                    return false;
                }

                _completedFrames += framesRead;
                int calcPos = (int)(_seekBaseMs + ((_completedFrames * 1000L) / _sampleRate));
                _positionMs = (_durationMs > 0) ? Math.Clamp(calcPos, 0, _durationMs) : Math.Max(0, calcPos);
                return true;
            }

            if (_decoder.EndOfStream) {
                _output.Drain();
                if (_durationMs > 0) {
                    _positionMs = _durationMs;
                }
                _isPlaying = false;
                _hasTrackEnded = true;
            }
            return false;
        }

        private void PumpRingBuffers() {
            bool hadActiveBefore = _output.HasInFlightBuffers;
            int completedBlocks;
            int newlyCompletedFrames = _output.ReclaimCompletedFrames(out completedBlocks);

            if (newlyCompletedFrames > 0) {
                _completedFrames += newlyCompletedFrames;
                int calcPos = (int)(_seekBaseMs + ((_completedFrames * 1000L) / _sampleRate));
                _positionMs = (_durationMs > 0) ? Math.Clamp(calcPos, 0, _durationMs) : Math.Max(0, calcPos);
            }

            while (!_decoder.EndOfStream && _output.HasFreeSlot) {
                int framesRead = _decoder.ReadFloatFrames(_dspWorkBuffer, _framesPerBuffer);
                if (framesRead <= 0) {
                    break;
                }

                double vol = Volatile.Read(ref _volumePercent) / 100.0;
                float[] postEqMono = RentMonoBuffer(framesRead);
                float leftRms;
                float rightRms;
                _dsp.ProcessInterleavedFloat(_dspWorkBuffer, framesRead, _outputChannels, vol, _isMuted, postEqMono, out leftRms, out rightRms);

                if (!_output.WriteBlock(_dspWorkBuffer, framesRead)) {
                    break;
                }

                if (!hadActiveBefore) {
                    _analyzer.PushBlock(postEqMono, framesRead, leftRms, rightRms);
                    hadActiveBefore = true;
                } else {
                    _inFlightAnalysis.Enqueue(new AudioAnalysisBlock {
                        PostEqMono = postEqMono,
                        Frames = framesRead,
                        LeftRms = leftRms,
                        RightRms = rightRms
                    });
                }
            }

            while (completedBlocks > 0 && _inFlightAnalysis.Count > 0) {
                AudioAnalysisBlock nextBlock = _inFlightAnalysis.Dequeue();
                _analyzer.PushBlock(nextBlock.PostEqMono, nextBlock.Frames, nextBlock.LeftRms, nextBlock.RightRms);
                completedBlocks--;
            }

            if (_decoder.EndOfStream && !_output.HasInFlightBuffers) {
                if (_durationMs > 0) {
                    _positionMs = _durationMs;
                }
                _isPlaying = false;
                _hasTrackEnded = true;
            }
        }
    }
}
