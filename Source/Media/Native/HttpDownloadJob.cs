using System;
using System.IO;
using System.Net.Http;
using System.Threading;
using System.Threading.Tasks;

namespace PSBoombox {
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
}
