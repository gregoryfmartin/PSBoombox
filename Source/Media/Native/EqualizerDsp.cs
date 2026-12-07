using System;

namespace PSBoombox {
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
}
