using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;

namespace PSBoombox {
    public sealed class NativeRadioEngine : IDisposable {
        private const int BroadcastSampleRate = 44100;
        private const int BroadcastChannels = 2;
        private const int AacFrameSamples = 1024;
        private const int AacFramePcmBytes = AacFrameSamples * BroadcastChannels * 2;
        private const int IcyMetaIntBytes = 16000;
        private const int MaxHttpHeaderBytes = 4096;
        private const int HeaderReadTimeoutMs = 5000;
        private const int ClientSendTimeoutMs = 2000;
        private const int MaxClientQueueBytes = 65536;
        private const int StatusCacheTtlMs = 500;
        private static readonly byte[] IcyEmptyMetaByte = new byte[] { 0 };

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
        private MediaFoundationThreadScope _mfScope;
        private IAudioDecoder _decoder;
        private long _seekBaseMs;
        private long _playedFrames;
        private readonly float[] _frameFloat = new float[AacFrameSamples * BroadcastChannels];
        private readonly byte[] _framePcm = new byte[AacFramePcmBytes];
        private readonly byte[] _silencePcm = new byte[AacFramePcmBytes];

        // BROADCAST SERVER STATE
        private IRadioAudioEncoder _encoder;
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
        private byte[] _webBgDarkWebp;
        private byte[] _webBgLightWebp;
        private byte[] _webFontWoff2;
        private string _webLogoEtag = string.Empty;
        private string _webBgDarkEtag = string.Empty;
        private string _webBgLightEtag = string.Empty;
        private string _webFontEtag = string.Empty;
        private readonly object _statusCacheLock = new object();
        private byte[] _cachedStatusJsonBytes;
        private long _cachedStatusTicksUtc;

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
                long nowTicks = DateTime.UtcNow.Ticks;
                lock (_bwLock) {
                    if (_bwWindowStartTicks <= 0) {
                        _bwWindowStartTicks = nowTicks;
                        return _outboundKbps;
                    }
                    long windowBytes = Interlocked.Read(ref _bwWindowBytes);
                    double elapsedSec = (double)(nowTicks - _bwWindowStartTicks) / TimeSpan.TicksPerSecond;
                    if (elapsedSec >= 1.5 && windowBytes == 0) {
                        _outboundKbps = 0;
                        _bwWindowStartTicks = nowTicks;
                    } else if (elapsedSec >= 1.0) {
                        long drained = Interlocked.Exchange(ref _bwWindowBytes, 0);
                        _outboundKbps = (int)Math.Round((drained * 8.0) / (elapsedSec * 1000.0));
                        _bwWindowStartTicks = nowTicks;
                    } else if (elapsedSec >= 0.5 && windowBytes > 0) {
                        return (int)Math.Round((windowBytes * 8.0) / (elapsedSec * 1000.0));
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
                        if (!_listeners[i].Closed) {
                            int q = Volatile.Read(ref _listeners[i].QueuedBytes);
                            if (q > maxQ) {
                                maxQ = q;
                            }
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
            Interlocked.Add(ref _bwWindowBytes, byteCount);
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
            string fallback = string.Empty;
            try {
                NetworkInterface[] nics = NetworkInterface.GetAllNetworkInterfaces();
                for (int i = 0; i < nics.Length; i++) {
                    NetworkInterface nic = nics[i];
                    if (nic.OperationalStatus != OperationalStatus.Up) {
                        continue;
                    }
                    if (nic.NetworkInterfaceType == NetworkInterfaceType.Loopback || nic.NetworkInterfaceType == NetworkInterfaceType.Tunnel) {
                        continue;
                    }
                    IPInterfaceProperties props;
                    try {
                        props = nic.GetIPProperties();
                    } catch {
                        continue;
                    }
                    if (props == null) {
                        continue;
                    }
                    bool hasGateway = false;
                    try {
                        hasGateway = (props.GatewayAddresses != null && props.GatewayAddresses.Count > 0);
                    } catch {
                        hasGateway = false;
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
                        if (hasGateway) {
                            return ip;
                        }
                        if (string.IsNullOrEmpty(fallback)) {
                            fallback = ip;
                        }
                    }
                }
            } catch {
                // FALL THROUGH TO UDP ROUTE PROBE
            }

            // UDP ROUTE TABLE PROBE (DOES NOT TRANSMIT PACKETS; QUERIES OS DEFAULT ROUTE)
            string probed = ProbeDefaultRouteIPv4();
            if (!string.IsNullOrEmpty(probed)) {
                return probed;
            }

            if (!string.IsNullOrEmpty(fallback)) {
                return fallback;
            }

            return "127.0.0.1";
        }

        private static string ProbeDefaultRouteIPv4() {
            try {
                using (Socket sock = new Socket(AddressFamily.InterNetwork, SocketType.Dgram, ProtocolType.Udp)) {
                    sock.Connect("1.1.1.1", 80);
                    IPEndPoint localEp = sock.LocalEndPoint as IPEndPoint;
                    if (localEp != null && localEp.Address != null &&
                        localEp.Address.AddressFamily == AddressFamily.InterNetwork &&
                        !IPAddress.IsLoopback(localEp.Address)) {
                        string ip = localEp.Address.ToString();
                        if (!ip.StartsWith("169.254.", StringComparison.Ordinal) && ip != "0.0.0.0") {
                            return ip;
                        }
                    }
                }
            } catch {
                // NO DEFAULT ROUTE AVAILABLE
            }
            return string.Empty;
        }

        public void SetVolume(int percent, bool muted) {
            Volatile.Write(ref _volumePercent, Math.Clamp(percent, 0, 100));
            _isMuted = muted;
        }

        private static string ComputeEtag(byte[] data) {
            if (data == null || data.Length == 0) {
                return string.Empty;
            }
            using (SHA256 sha = SHA256.Create()) {
                byte[] hash = sha.ComputeHash(data);
                StringBuilder sb = new StringBuilder(18);
                sb.Append('"');
                for (int i = 0; i < 8; i++) {
                    sb.Append(hash[i].ToString("x2"));
                }
                sb.Append('"');
                return sb.ToString();
            }
        }

        private static bool MatchesIfNoneMatch(string headerValue, string etag) {
            if (string.IsNullOrWhiteSpace(headerValue) || string.IsNullOrEmpty(etag)) {
                return false;
            }
            string trimmed = headerValue.Trim();
            if (trimmed == "*") {
                return true;
            }
            string[] parts = trimmed.Split(',');
            for (int i = 0; i < parts.Length; i++) {
                string token = parts[i].Trim();
                if (token.StartsWith("W/", StringComparison.OrdinalIgnoreCase)) {
                    token = token.Substring(2).Trim();
                }
                if (string.Equals(token, etag, StringComparison.Ordinal)) {
                    return true;
                }
            }
            return false;
        }

        private void InvalidateStatusCache() {
            lock (_statusCacheLock) {
                _cachedStatusTicksUtc = 0;
                _cachedStatusJsonBytes = null;
            }
        }

        private byte[] GetStatusJsonBytes() {
            long nowTicks = DateTime.UtcNow.Ticks;
            long ttlTicks = StatusCacheTtlMs * TimeSpan.TicksPerMillisecond;
            lock (_statusCacheLock) {
                if (_cachedStatusJsonBytes != null && (nowTicks - _cachedStatusTicksUtc) < ttlTicks) {
                    return _cachedStatusJsonBytes;
                }
                byte[] encoded = Encoding.UTF8.GetBytes(BuildStatusJson());
                _cachedStatusJsonBytes = encoded;
                _cachedStatusTicksUtc = nowTicks;
                return encoded;
            }
        }

        public void ConfigureWebAssets(string htmlTemplate, byte[] logoPng, byte[] bgDarkWebp, byte[] bgLightWebp, byte[] fontWoff2) {
            lock (_assetLock) {
                _webHtmlTemplate = htmlTemplate ?? string.Empty;
                _webLogoPng = (logoPng != null && logoPng.Length > 0) ? logoPng : null;
                _webBgDarkWebp = (bgDarkWebp != null && bgDarkWebp.Length > 0) ? bgDarkWebp : null;
                _webBgLightWebp = (bgLightWebp != null && bgLightWebp.Length > 0) ? bgLightWebp : null;
                _webFontWoff2 = (fontWoff2 != null && fontWoff2.Length > 0) ? fontWoff2 : null;
                _webLogoEtag = ComputeEtag(_webLogoPng);
                _webBgDarkEtag = ComputeEtag(_webBgDarkWebp);
                _webBgLightEtag = ComputeEtag(_webBgLightWebp);
                _webFontEtag = ComputeEtag(_webFontWoff2);
            }
            InvalidateStatusCache();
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
            InvalidateStatusCache();
        }

        public void SetStreamTrackMetadata(string streamTitle, string artist, string title, string album) {
            lock (_titleLock) {
                _streamTitle = (streamTitle ?? string.Empty).Trim();
                _trackArtist = (artist ?? string.Empty).Trim();
                _trackTitle = (title ?? string.Empty).Trim();
                _trackAlbum = (album ?? string.Empty).Trim();
            }
            InvalidateStatusCache();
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
            if (port < 0 || port > 65535) {
                _lastError = "Invalid radio port " + port + ". Choose a port between 1024 and 65535.";
                return false;
            }
            if (port > 0 && port < 1024) {
                _lastError = "Port " + port + " is a privileged port (< 1024). Choose an unprivileged port between 1024 and 65535.";
                return false;
            }

            RadioCommand cmd = new RadioCommand {
                Type = RadioCommandType.StartBroadcast,
                BindAddress = string.IsNullOrWhiteSpace(bindAddress) ? "127.0.0.1" : bindAddress.Trim(),
                Port = port,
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

        private static IAudioDecoder CreatePlatformDecoder() {
            if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) {
                return new WindowsMediaFoundationDecoder();
            }
            return new FfmpegPipeAudioDecoder();
        }

        private static IRadioAudioEncoder CreatePlatformEncoder() {
            if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) {
                return new MediaFoundationAacEncoder();
            }
            return new FfmpegAacAdtsEncoder();
        }

        private void WorkerLoop() {
            using (MediaFoundationThreadScope mfScope = new MediaFoundationThreadScope()) {
                _mfScope = mfScope;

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

                _mfScope = null;
            }
        }

        private bool ExecuteLoad(string filePath, string streamTitle, out string errorMsg) {
            errorMsg = string.Empty;
            ExecuteStopTransport();

            if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows) && (_mfScope == null || !_mfScope.IsInitialized)) {
                errorMsg = "Windows Media Foundation failed to initialize.";
                return false;
            }

            IAudioDecoder decoder = CreatePlatformDecoder();
            try {
                if (!decoder.Open(filePath, BroadcastSampleRate, BroadcastChannels, out errorMsg)) {
                    decoder.Dispose();
                    return false;
                }

                _decoder = decoder;
                decoder = null;
                _dsp.ResetStates();
                _seekBaseMs = 0;
                _playedFrames = 0;
                _hasTrackEnded = false;
                _durationMs = _decoder.DurationMs;
                _positionMs = 0;
                _isLoaded = true;
                _isPaused = false;
                _isPlaying = true;
                _lastError = string.Empty;
                if (!string.IsNullOrWhiteSpace(streamTitle)) {
                    SetStreamTitle(streamTitle);
                }
                InvalidateStatusCache();
                return true;
            } catch (Exception ex) {
                errorMsg = ex.Message;
                if (decoder != null) {
                    decoder.Dispose();
                }
                ExecuteStopTransport();
                return false;
            }
        }

        private void ExecuteStopTransport() {
            _isPlaying = false;
            _isPaused = false;
            _isLoaded = false;
            if (_decoder != null) {
                _decoder.Dispose();
                _decoder = null;
            }
            _seekBaseMs = 0;
            _playedFrames = 0;
            _positionMs = 0;
            _hasTrackEnded = false;
            InvalidateStatusCache();
        }

        private bool ExecutePause() {
            if (!_isPlaying || _isPaused || !_isLoaded) {
                return false;
            }
            _isPaused = true;
            _isPlaying = false;
            InvalidateStatusCache();
            return true;
        }

        private bool ExecuteResume() {
            if (!_isPaused || !_isLoaded) {
                return false;
            }
            _isPaused = false;
            _isPlaying = true;
            InvalidateStatusCache();
            return true;
        }

        private bool ExecuteSeek(int targetMs) {
            if (_decoder == null || !_isLoaded) {
                return false;
            }
            int clampedMs = (_durationMs > 0) ? Math.Clamp(targetMs, 0, _durationMs) : Math.Max(0, targetMs);
            if (!_decoder.Seek(clampedMs)) {
                return false;
            }
            _dsp.ResetStates();
            _hasTrackEnded = false;
            _seekBaseMs = clampedMs;
            _playedFrames = 0;
            _positionMs = clampedMs;
            return true;
        }

        private void PumpRadioFrame() {
            byte[] pcmToEncode = _silencePcm;
            bool encodedActiveAudio = false;

            if (_isPlaying && !_isPaused && _decoder != null) {
                int framesRead = _decoder.ReadFloatFrames(_frameFloat, AacFrameSamples);
                if (framesRead > 0) {
                    int gatheredFloats = framesRead * BroadcastChannels;
                    int neededFloats = AacFrameSamples * BroadcastChannels;
                    if (gatheredFloats < neededFloats) {
                        Array.Clear(_frameFloat, gatheredFloats, neededFloats - gatheredFloats);
                    }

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
                } else if (_decoder.EndOfStream) {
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
                    int currentQueued = Volatile.Read(ref client.QueuedBytes);
                    if (currentQueued + chunk.Length > MaxClientQueueBytes) {
                        if (toDrop == null) toDrop = new List<ListenerClient>();
                        toDrop.Add(client);
                        continue;
                    }
                    Interlocked.Add(ref client.QueuedBytes, chunk.Length);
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
                    InvalidateStatusCache();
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

            if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows) && (_mfScope == null || !_mfScope.IsInitialized)) {
                errorMsg = "Windows Media Foundation is not initialized.";
                return false;
            }

            if (port > 0 && port < 1024) {
                errorMsg = "Port " + port + " is a privileged port (< 1024). Choose an unprivileged port between 1024 and 65535.";
                return false;
            }

            IPAddress ip;
            if (!IPAddress.TryParse(bindAddress, out ip)) {
                errorMsg = "Invalid bind IP address: " + bindAddress;
                return false;
            }

            IRadioAudioEncoder encoder = CreatePlatformEncoder();
            if (!encoder.Initialize(bitrateKbps, out errorMsg)) {
                encoder.Dispose();
                return false;
            }

            TcpListener listener = null;
            CancellationTokenSource cts = null;
            try {
                listener = new TcpListener(ip, port);
                if (!RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) {
                    listener.Server.SetSocketOption(SocketOptionLevel.Socket, SocketOptionName.ReuseAddress, true);
                }
                listener.Start(128);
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
                Interlocked.Exchange(ref _bwWindowBytes, 0);
                lock (_bwLock) {
                    _bwWindowStartTicks = DateTime.UtcNow.Ticks;
                    _outboundKbps = 0;
                }
                Interlocked.Exchange(ref _broadcastStartTickUtc, DateTime.UtcNow.Ticks);
                _isOnAir = true;
                InvalidateStatusCache();

                CancellationToken token = cts.Token;
                _acceptTask = Task.Run(() => AcceptLoopAsync(listener, token));
                return true;
            } catch (SocketException sex) {
                _isOnAir = false;
                _boundPort = 0;
                if (sex.SocketErrorCode == SocketError.AccessDenied) {
                    errorMsg = "Permission denied binding radio port " + port + " (privileged ports < 1024 require elevated permissions; choose a port >= 1024).";
                } else {
                    errorMsg = "Failed to bind radio port " + port + ": " + sex.Message;
                }
                if (cts != null) cts.Dispose();
                if (listener != null) {
                    try { listener.Stop(); } catch { }
                }
                encoder.Dispose();
                return false;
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
            Interlocked.Exchange(ref _bwWindowBytes, 0);
            lock (_bwLock) {
                _bwWindowStartTicks = 0;
                _outboundKbps = 0;
            }
            Interlocked.Exchange(ref _broadcastStartTickUtc, 0);
            InvalidateStatusCache();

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
                    _ = HandleIncomingClientAsync(accepted, token);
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

        private async Task HandleIncomingClientAsync(TcpClient tcp, CancellationToken serverToken) {
            bool handedOff = false;
            try {
                tcp.NoDelay = true;
                tcp.ReceiveBufferSize = 4096;
                tcp.SendBufferSize = 16384;

                NetworkStream stream = tcp.GetStream();

                byte[] headerBuf = new byte[MaxHttpHeaderBytes + 1];
                int headerLen = 0;
                int headerEndIdx = -1;

                using (CancellationTokenSource headerCts = CancellationTokenSource.CreateLinkedTokenSource(serverToken)) {
                    headerCts.CancelAfter(HeaderReadTimeoutMs);
                    while (headerLen < headerBuf.Length) {
                        int read;
                        try {
                            read = await stream.ReadAsync(headerBuf, headerLen, headerBuf.Length - headerLen, headerCts.Token).ConfigureAwait(false);
                        } catch (OperationCanceledException) {
                            if (serverToken.IsCancellationRequested) {
                                return;
                            }
                            try {
                                await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 408 Request Timeout", "text/plain", "Request Timeout", false, "", serverToken).ConfigureAwait(false);
                            } catch { }
                            return;
                        }
                        if (read <= 0) {
                            return;
                        }
                        int scanStart = Math.Max(0, headerLen - 3);
                        headerLen += read;
                        for (int idx = scanStart; idx <= headerLen - 4; idx++) {
                            if (headerBuf[idx] == '\r' &&
                                headerBuf[idx + 1] == '\n' &&
                                headerBuf[idx + 2] == '\r' &&
                                headerBuf[idx + 3] == '\n') {
                                headerEndIdx = idx;
                                break;
                            }
                        }
                        if (headerEndIdx >= 0) {
                            break;
                        }
                    }
                }

                if (headerEndIdx < 0) {
                    int drainedTotal = 0;
                    while (stream.DataAvailable && drainedTotal < 65536) {
                        int drained = await stream.ReadAsync(headerBuf, 0, headerBuf.Length, serverToken).ConfigureAwait(false);
                        if (drained <= 0) break;
                        drainedTotal += drained;
                    }
                    await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 431 Request Header Fields Too Large", "text/plain", "Request headers exceeded 4096 bytes.", false, "", serverToken).ConfigureAwait(false);
                    try { tcp.Client.Shutdown(SocketShutdown.Send); } catch { }
                    using (CancellationTokenSource drainCts = CancellationTokenSource.CreateLinkedTokenSource(serverToken)) {
                        drainCts.CancelAfter(50);
                        try {
                            while (drainedTotal < 65536) {
                                int tailRead = await stream.ReadAsync(headerBuf, 0, headerBuf.Length, drainCts.Token).ConfigureAwait(false);
                                if (tailRead <= 0) break;
                                drainedTotal += tailRead;
                            }
                        } catch { }
                    }
                    return;
                }

                string rawReq = Encoding.ASCII.GetString(headerBuf, 0, headerEndIdx + 4);
                string[] lines = rawReq.Split(new string[] { "\r\n" }, StringSplitOptions.RemoveEmptyEntries);
                if (lines.Length == 0) {
                    return;
                }

                string[] reqParts = lines[0].Split(' ');
                if (reqParts.Length < 2) {
                    await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 400 Bad Request", "text/plain", "Bad Request", false, "", serverToken).ConfigureAwait(false);
                    return;
                }

                string method = reqParts[0].Trim().ToUpperInvariant();
                if (method != "GET" && method != "HEAD") {
                    await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 405 Method Not Allowed", "text/plain", "Method Not Allowed", false, "Allow: GET, HEAD\r\n", serverToken).ConfigureAwait(false);
                    return;
                }

                string reqPath = reqParts[1].Trim();
                int qIdx = reqPath.IndexOf('?');
                if (qIdx >= 0) {
                    reqPath = reqPath.Substring(0, qIdx);
                }

                bool wantsIcyMeta = false;
                string ifNoneMatch = string.Empty;
                for (int i = 1; i < lines.Length; i++) {
                    if (lines[i].StartsWith("Icy-MetaData:", StringComparison.OrdinalIgnoreCase)) {
                        string val = lines[i].Substring("Icy-MetaData:".Length).Trim();
                        if (val == "1") {
                            wantsIcyMeta = true;
                        }
                    } else if (lines[i].StartsWith("If-None-Match:", StringComparison.OrdinalIgnoreCase)) {
                        ifNoneMatch = lines[i].Substring("If-None-Match:".Length).Trim();
                    }
                }

                bool isHead = (method == "HEAD");
                bool isWebRoute = (reqPath == "/" ||
                    string.Equals(reqPath, "/status.json", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(reqPath, "/logo.png", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(reqPath, "/bg-dark.webp", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(reqPath, "/bg-light.webp", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(reqPath, "/fonts/geist-mono.woff2", StringComparison.OrdinalIgnoreCase));

                if (isWebRoute) {
                    if (!_enableWebPlayer) {
                        await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 404 Not Found", "text/plain", "Not Found", isHead, "", serverToken).ConfigureAwait(false);
                        return;
                    }

                    if (reqPath == "/") {
                        string html = RenderWebPlayerHtml();
                        await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 200 OK", "text/html; charset=utf-8", html, isHead, "", serverToken).ConfigureAwait(false);
                        return;
                    }

                    if (string.Equals(reqPath, "/status.json", StringComparison.OrdinalIgnoreCase)) {
                        byte[] statusBytes = GetStatusJsonBytes();
                        await SendBinaryHttpResponseAsync(tcp, stream, "HTTP/1.1 200 OK", "application/json; charset=utf-8", statusBytes, isHead, "no-cache", "", serverToken).ConfigureAwait(false);
                        return;
                    }

                    if (string.Equals(reqPath, "/logo.png", StringComparison.OrdinalIgnoreCase)) {
                        byte[] logoBytes;
                        string logoEtag;
                        lock (_assetLock) {
                            logoBytes = _webLogoPng;
                            logoEtag = _webLogoEtag;
                        }
                        if (logoBytes == null || logoBytes.Length == 0) {
                            await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 404 Not Found", "text/plain", "Not Found", isHead, "", serverToken).ConfigureAwait(false);
                        } else if (MatchesIfNoneMatch(ifNoneMatch, logoEtag)) {
                            await SendNotModifiedAsync(tcp, stream, "public, max-age=3600", logoEtag, serverToken).ConfigureAwait(false);
                        } else {
                            string extra = string.IsNullOrEmpty(logoEtag) ? string.Empty : ("ETag: " + logoEtag + "\r\n");
                            await SendBinaryHttpResponseAsync(tcp, stream, "HTTP/1.1 200 OK", "image/png", logoBytes, isHead, "public, max-age=3600", extra, serverToken).ConfigureAwait(false);
                        }
                        return;
                    }

                    if (string.Equals(reqPath, "/bg-dark.webp", StringComparison.OrdinalIgnoreCase)) {
                        byte[] bgDarkBytes;
                        string bgDarkEtag;
                        lock (_assetLock) {
                            bgDarkBytes = _webBgDarkWebp;
                            bgDarkEtag = _webBgDarkEtag;
                        }
                        if (bgDarkBytes == null || bgDarkBytes.Length == 0) {
                            await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 404 Not Found", "text/plain", "Not Found", isHead, "", serverToken).ConfigureAwait(false);
                        } else if (MatchesIfNoneMatch(ifNoneMatch, bgDarkEtag)) {
                            await SendNotModifiedAsync(tcp, stream, "public, max-age=3600", bgDarkEtag, serverToken).ConfigureAwait(false);
                        } else {
                            string extra = string.IsNullOrEmpty(bgDarkEtag) ? string.Empty : ("ETag: " + bgDarkEtag + "\r\n");
                            await SendBinaryHttpResponseAsync(tcp, stream, "HTTP/1.1 200 OK", "image/webp", bgDarkBytes, isHead, "public, max-age=3600", extra, serverToken).ConfigureAwait(false);
                        }
                        return;
                    }

                    if (string.Equals(reqPath, "/bg-light.webp", StringComparison.OrdinalIgnoreCase)) {
                        byte[] bgLightBytes;
                        string bgLightEtag;
                        lock (_assetLock) {
                            bgLightBytes = _webBgLightWebp;
                            bgLightEtag = _webBgLightEtag;
                        }
                        if (bgLightBytes == null || bgLightBytes.Length == 0) {
                            await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 404 Not Found", "text/plain", "Not Found", isHead, "", serverToken).ConfigureAwait(false);
                        } else if (MatchesIfNoneMatch(ifNoneMatch, bgLightEtag)) {
                            await SendNotModifiedAsync(tcp, stream, "public, max-age=3600", bgLightEtag, serverToken).ConfigureAwait(false);
                        } else {
                            string extra = string.IsNullOrEmpty(bgLightEtag) ? string.Empty : ("ETag: " + bgLightEtag + "\r\n");
                            await SendBinaryHttpResponseAsync(tcp, stream, "HTTP/1.1 200 OK", "image/webp", bgLightBytes, isHead, "public, max-age=3600", extra, serverToken).ConfigureAwait(false);
                        }
                        return;
                    }

                    byte[] fontBytes;
                    string fontEtag;
                    lock (_assetLock) {
                        fontBytes = _webFontWoff2;
                        fontEtag = _webFontEtag;
                    }
                    if (fontBytes == null || fontBytes.Length == 0) {
                        await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 404 Not Found", "text/plain", "Not Found", isHead, "", serverToken).ConfigureAwait(false);
                    } else if (MatchesIfNoneMatch(ifNoneMatch, fontEtag)) {
                        await SendNotModifiedAsync(tcp, stream, "public, max-age=86400", fontEtag, serverToken).ConfigureAwait(false);
                    } else {
                        string extra = string.IsNullOrEmpty(fontEtag) ? string.Empty : ("ETag: " + fontEtag + "\r\n");
                        await SendBinaryHttpResponseAsync(tcp, stream, "HTTP/1.1 200 OK", "font/woff2", fontBytes, isHead, "public, max-age=86400", extra, serverToken).ConfigureAwait(false);
                    }
                    return;
                }

                if (!string.Equals(reqPath, _mountPath, StringComparison.OrdinalIgnoreCase)) {
                    await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 404 Not Found", "text/plain", "Mount Not Found", isHead, "", serverToken).ConfigureAwait(false);
                    return;
                }

                if (isHead) {
                    string headResp = BuildStreamHeaders(wantsIcyMeta);
                    byte[] headBytes = Encoding.ASCII.GetBytes(headResp);
                    await WriteWithTimeoutAsync(tcp, stream, headBytes, 0, headBytes.Length, ClientSendTimeoutMs, serverToken).ConfigureAwait(false);
                    await stream.FlushAsync(serverToken).ConfigureAwait(false);
                    return;
                }

                ListenerClient listenerClient = null;
                bool maxListenersReached = false;
                lock (_listenersLock) {
                    if (!_isOnAir || _listeners.Count >= _maxListeners) {
                        maxListenersReached = true;
                    } else {
                        int id = ++_nextListenerId;
                        listenerClient = new ListenerClient(id, tcp, stream, wantsIcyMeta);
                        _listeners.Add(listenerClient);
                        if (_listeners.Count > Volatile.Read(ref _peakListeners)) {
                            Volatile.Write(ref _peakListeners, _listeners.Count);
                        }
                        Interlocked.Increment(ref _totalConnections);
                    }
                }

                if (maxListenersReached) {
                    await SendSimpleHttpResponseAsync(tcp, stream, "HTTP/1.1 503 Service Unavailable", "text/plain", "Max listeners reached.", false, "", serverToken).ConfigureAwait(false);
                    return;
                }

                InvalidateStatusCache();
                handedOff = true;
                tcp.NoDelay = false;
                byte[] streamHeaders = Encoding.ASCII.GetBytes(BuildStreamHeaders(wantsIcyMeta));
                try {
                    await WriteWithTimeoutAsync(tcp, stream, streamHeaders, 0, streamHeaders.Length, ClientSendTimeoutMs, serverToken).ConfigureAwait(false);
                    await stream.FlushAsync(serverToken).ConfigureAwait(false);
                } catch {
                    lock (_listenersLock) {
                        _listeners.Remove(listenerClient);
                    }
                    InvalidateStatusCache();
                    listenerClient.Dispose();
                    return;
                }

                await RunListenerWriteLoopAsync(listenerClient, serverToken).ConfigureAwait(false);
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
            bool hasBgDark;
            bool hasBgLight;
            lock (_assetLock) {
                template = _webHtmlTemplate;
                hasBgDark = (_webBgDarkWebp != null && _webBgDarkWebp.Length > 0);
                hasBgLight = (_webBgLightWebp != null && _webBgLightWebp.Length > 0);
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
            string bgClass = (hasBgDark && hasBgLight)
                ? "has-bg-dark has-bg-light"
                : (hasBgDark ? "has-bg-dark" : (hasBgLight ? "has-bg-light" : string.Empty));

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
            bool hasBgDark;
            bool hasBgLight;
            lock (_assetLock) {
                hasBgDark = (_webBgDarkWebp != null && _webBgDarkWebp.Length > 0);
                hasBgLight = (_webBgLightWebp != null && _webBgLightWebp.Length > 0);
            }
            bool hasBg = (hasBgDark || hasBgLight);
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
            sb.Append(",\"hasBackground\":").Append(hasBg ? "true" : "false");
            sb.Append(",\"hasBackgroundDark\":").Append(hasBgDark ? "true" : "false");
            sb.Append(",\"hasBackgroundLight\":").Append(hasBgLight ? "true" : "false").Append('}');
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

        private static async Task WriteWithTimeoutAsync(TcpClient tcp, NetworkStream stream, byte[] buffer, int offset, int count, int timeoutMs, CancellationToken ct) {
            using (CancellationTokenSource writeCts = CancellationTokenSource.CreateLinkedTokenSource(ct)) {
                writeCts.CancelAfter(timeoutMs);
                using (writeCts.Token.Register(() => {
                    if (!ct.IsCancellationRequested) {
                        try { tcp.Close(); } catch { }
                    }
                })) {
                    try {
                        await stream.WriteAsync(buffer, offset, count, writeCts.Token).ConfigureAwait(false);
                    } catch (OperationCanceledException) {
                        if (!ct.IsCancellationRequested) {
                            throw new IOException("Client write timed out.");
                        }
                        throw;
                    }
                }
            }
        }

        private static Task SendSimpleHttpResponseAsync(TcpClient tcp, NetworkStream stream, string statusLine, string contentType, string body, bool headersOnly, string extraHeaders, CancellationToken ct) {
            byte[] bodyBytes = Encoding.UTF8.GetBytes(body ?? string.Empty);
            return SendBinaryHttpResponseAsync(tcp, stream, statusLine, contentType, bodyBytes, headersOnly, "no-cache", extraHeaders, ct);
        }

        private static Task SendNotModifiedAsync(TcpClient tcp, NetworkStream stream, string cacheControl, string etag, CancellationToken ct) {
            StringBuilder sb = new StringBuilder();
            sb.Append("HTTP/1.1 304 Not Modified\r\n");
            sb.Append("Cache-Control: ").Append(string.IsNullOrEmpty(cacheControl) ? "no-cache" : cacheControl).Append("\r\n");
            if (!string.IsNullOrEmpty(etag)) {
                sb.Append("ETag: ").Append(etag).Append("\r\n");
            }
            sb.Append("Connection: close\r\n");
            sb.Append("\r\n");
            byte[] hdrBytes = Encoding.ASCII.GetBytes(sb.ToString());
            return SendRawBufferAsync(tcp, stream, hdrBytes, null, true, ClientSendTimeoutMs, ct);
        }

        private static Task SendBinaryHttpResponseAsync(TcpClient tcp, NetworkStream stream, string statusLine, string contentType, byte[] bodyBytes, bool headersOnly, string cacheControl, string extraHeaders, CancellationToken ct) {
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
            int timeoutMs = (payload.Length > 65536) ? 10000 : ClientSendTimeoutMs;
            return SendRawBufferAsync(tcp, stream, hdrBytes, payload, headersOnly, timeoutMs, ct);
        }

        private static async Task SendRawBufferAsync(TcpClient tcp, NetworkStream stream, byte[] hdrBytes, byte[] payload, bool headersOnly, int timeoutMs, CancellationToken ct) {
            await WriteWithTimeoutAsync(tcp, stream, hdrBytes, 0, hdrBytes.Length, ClientSendTimeoutMs, ct).ConfigureAwait(false);
            if (!headersOnly && payload != null && payload.Length > 0) {
                await WriteWithTimeoutAsync(tcp, stream, payload, 0, payload.Length, timeoutMs, ct).ConfigureAwait(false);
            }
            await stream.FlushAsync(ct).ConfigureAwait(false);
        }

        private async Task RunListenerWriteLoopAsync(ListenerClient client, CancellationToken serverToken) {
            bool droppedAsSlow = false;
            try {
                using (CancellationTokenSource linked = CancellationTokenSource.CreateLinkedTokenSource(serverToken, client.Cts.Token)) {
                    CancellationToken ct = linked.Token;
                    while (!ct.IsCancellationRequested && !client.Closed && _isOnAir) {
                        await client.DataSignal.WaitAsync(500, ct).ConfigureAwait(false);
                        byte[] chunk;
                        while (!ct.IsCancellationRequested && !client.Closed && client.Queue.TryDequeue(out chunk)) {
                            Interlocked.Add(ref client.QueuedBytes, -chunk.Length);
                            if (client.WantsIcyMeta) {
                                await WriteChunkWithIcyMetadataAsync(client, chunk, ct).ConfigureAwait(false);
                            } else {
                                await WriteWithTimeoutAsync(client.Tcp, client.Stream, chunk, 0, chunk.Length, ClientSendTimeoutMs, ct).ConfigureAwait(false);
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
                bool removed = false;
                lock (_listenersLock) {
                    removed = _listeners.Remove(client);
                }
                if (removed) {
                    if (droppedAsSlow && _isOnAir) {
                        Interlocked.Increment(ref _droppedClients);
                    }
                    InvalidateStatusCache();
                }
                client.Dispose();
            }
        }

        private async Task WriteChunkWithIcyMetadataAsync(ListenerClient client, byte[] chunk, CancellationToken ct) {
            int offset = 0;
            while (offset < chunk.Length) {
                int remainingInChunk = chunk.Length - offset;
                int remainingBeforeMeta = IcyMetaIntBytes - client.BytesSinceMeta;
                if (remainingInChunk < remainingBeforeMeta) {
                    await WriteWithTimeoutAsync(client.Tcp, client.Stream, chunk, offset, remainingInChunk, ClientSendTimeoutMs, ct).ConfigureAwait(false);
                    RecordOutboundBytes(remainingInChunk);
                    client.BytesSinceMeta += remainingInChunk;
                    break;
                }

                int preCount = remainingBeforeMeta;
                int postCount = Math.Min(remainingInChunk - preCount, IcyMetaIntBytes - 1);

                client.BytesSinceMeta = 0;
                string currentTitle = GetStreamTitleSnapshot();
                byte[] metaBlock;
                if (!string.Equals(currentTitle, client.LastSentTitle, StringComparison.Ordinal)) {
                    client.LastSentTitle = currentTitle;
                    metaBlock = BuildIcyMetadataBlock(currentTitle);
                    lock (_titleLock) {
                        _lastIcyTitleSent = currentTitle;
                    }
                } else {
                    metaBlock = IcyEmptyMetaByte;
                }

                byte[] combined = new byte[preCount + metaBlock.Length + postCount];
                if (preCount > 0) {
                    Buffer.BlockCopy(chunk, offset, combined, 0, preCount);
                }
                Buffer.BlockCopy(metaBlock, 0, combined, preCount, metaBlock.Length);
                if (postCount > 0) {
                    Buffer.BlockCopy(chunk, offset + preCount, combined, preCount + metaBlock.Length, postCount);
                }

                await WriteWithTimeoutAsync(client.Tcp, client.Stream, combined, 0, combined.Length, ClientSendTimeoutMs, ct).ConfigureAwait(false);
                RecordOutboundBytes(combined.Length);
                offset += preCount + postCount;
                client.BytesSinceMeta = postCount;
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
}
