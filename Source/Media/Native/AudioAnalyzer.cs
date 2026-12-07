using System;

namespace PSBoombox {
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
}
