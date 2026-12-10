using System;

namespace PSBoombox {
    public sealed partial class NativeVisualizerRenderer {
        private struct SeasonalParticle {
            public double X;
            public double Y;
            public double Vx;
            public double Vy;
            public double Phase;
            public double Speed;
            public int ColorSlot;
            public int GlyphSlot;
        }

        private struct SpringFlowerSpot {
            public double ColNorm;
            public double RowNorm;
            public int HeightCells;
            public int ColorSlot;
            public int GlyphSlot;
            public int SpecBin;
            public double Phase;
        }

        private static readonly int[] DefaultSpringMeadowPalette = new int[] {
            0x2B78C5, 0x87CEFA, 0xFFF4B0, 0xFFFFFF, 0x2E8B57, 0x1E6B3A, 0x3CB371,
            0x228B22, 0xFF7EB6, 0xFFD93D, 0xC39BD3, 0xFF6B6B, 0xFFFDF7, 0xF4D03F
        };

        private static readonly int[] DefaultFlowerGardenPalette = new int[] {
            0x4AA3DF, 0x8D6E63, 0xBCAAA4, 0x3E2723, 0x1B5E20, 0x43A047, 0x2E7D32,
            0xFFD600, 0x5D4037, 0xE53935, 0xF06292, 0xAB47BC, 0xFFFFFF, 0xFFF176
        };

        private static readonly int[] DefaultVolleyballPalette = new int[] {
            0x2C225A, 0xD95B5B, 0xFFB36B, 0xFFF5C0, 0xFF8C42, 0x134E6F, 0xFFCA7A,
            0xB97A45, 0xE6B87D, 0x140E1A, 0xFF924C, 0x2B2533, 0xF2E6D8, 0xFFFDF5
        };

        private static readonly int[] DefaultOceanWavesPalette = new int[] {
            0xF0D5A0, 0xD4B47C, 0x9E7B4F, 0x0A4F70, 0x1282A2, 0x38C6BD, 0xF7FCFF,
            0xA8ECE7, 0xFFD52E, 0xD9A404, 0x1D6FD8, 0x5CA8FF, 0xF4A28C, 0xFFFFFF
        };

        private static readonly int[] DefaultAutumnPathPalette = new int[] {
            0x5E4B56, 0xE8B878, 0x3B2314, 0x6B4226, 0xA9744F, 0x5C3A21, 0xC0392B,
            0xD35400, 0xE67E22, 0xF1C40F, 0x8E3B2E, 0x556B2F, 0xFFAE42, 0xFFF3C4
        };

        private static readonly int[] DefaultAutumnBikePalette = new int[] {
            0x3D5A80, 0xE09F3E, 0xD95D39, 0xFFF0A6, 0x1E1B24, 0x2E2633, 0xFFD166,
            0x26282E, 0xE9B44C, 0x575B66, 0x0E0D12, 0xFFB703, 0xD62828, 0xF77F00
        };

        private static readonly char[] PetalGlyphs = new char[] { '\u273F', '\u2740', '\u2022', '\u00B7' };
        private static readonly char[] BloomGlyphs = new char[] { '\u273F', '\u2740', '\u2741', '\u25CF', '*' };
        private static readonly char[] AutumnLeafGlyphs = new char[] { '\u273F', '\u2741', '\u2022', '*' };

        // TELEMETRY EXPOSED FOR DETERMINISTIC AUTOMATED TESTS
        public int LastActivePetalCount { get; private set; }
        public double LastSpringWindVelocity { get; private set; }
        public double LastGardenDanceEnergy { get; private set; }
        public double LastVolleyballX { get; private set; }
        public double LastVolleyballY { get; private set; }
        public double LastSunsetGlow { get; private set; }
        public double LastWaveSurge { get; private set; }
        public int LastActiveFallLeafCount { get; private set; }
        public double LastFallWindVelocity { get; private set; }
        public double LastBikeScrollOffset { get; private set; }
        public int LastBikeLeafCount { get; private set; }

        // SPRING MEADOW STATE
        private double _springTime;
        private double _springWindSmooth;
        private double _springTrebleSmooth;
        private int _springLastW;
        private int _springLastH;
        private bool _springInitDone;
        private readonly SeasonalParticle[] _springPetals = new SeasonalParticle[145];
        private readonly SpringFlowerSpot[] _springFlowers = new SpringFlowerSpot[140];

        // FLOWER GARDEN STATE
        private double _gardenTime;
        private double _gardenBassSmooth;
        private double _gardenMidSmooth;
        private double _gardenTrebleSmooth;
        private bool _gardenInitDone;
        private readonly SeasonalParticle[] _gardenPollen = new SeasonalParticle[65];

        // BEACH VOLLEYBALL STATE
        private double _volleyTime;
        private double _volleyRallyPhase;
        private double _volleyBassSmooth;
        private double _volleyMidSmooth;
        private double _volleyTrebleSmooth;

        // OCEAN WAVES STATE
        private double _oceanTime;
        private double _oceanBassSmooth;
        private double _oceanMidSmooth;
        private double _oceanTrebleSmooth;
        private bool _oceanInitDone;
        private readonly SeasonalParticle[] _oceanSparkles = new SeasonalParticle[48];

        // AUTUMN PATHWAY STATE
        private double _fallTime;
        private double _fallWindSmooth;
        private double _fallTrebleSmooth;
        private bool _fallInitDone;
        private readonly SeasonalParticle[] _fallLeaves = new SeasonalParticle[145];

        // AUTUMN BIKE RIDE STATE
        private double _bikeTime;
        private double _bikeScrollOffset;
        private double _bikeBassSmooth;
        private double _bikeTrebleSmooth;
        private bool _bikeInitDone;
        private readonly SeasonalParticle[] _bikeLeaves = new SeasonalParticle[115];

        partial void ResetSeasonalState() {
            _springTime = 0.0;
            _springWindSmooth = 0.0;
            _springTrebleSmooth = 0.0;
            _springLastW = 0;
            _springLastH = 0;
            _springInitDone = false;
            LastActivePetalCount = 0;
            LastSpringWindVelocity = 0.0;

            _gardenTime = 0.0;
            _gardenBassSmooth = 0.0;
            _gardenMidSmooth = 0.0;
            _gardenTrebleSmooth = 0.0;
            _gardenInitDone = false;
            LastGardenDanceEnergy = 0.0;

            _volleyTime = 0.0;
            _volleyRallyPhase = 0.15;
            _volleyBassSmooth = 0.0;
            _volleyMidSmooth = 0.0;
            _volleyTrebleSmooth = 0.0;
            LastVolleyballX = 0.0;
            LastVolleyballY = 0.0;
            LastSunsetGlow = 0.0;

            _oceanTime = 0.0;
            _oceanBassSmooth = 0.0;
            _oceanMidSmooth = 0.0;
            _oceanTrebleSmooth = 0.0;
            _oceanInitDone = false;
            LastWaveSurge = 0.0;

            _fallTime = 0.0;
            _fallWindSmooth = 0.0;
            _fallTrebleSmooth = 0.0;
            _fallInitDone = false;
            LastActiveFallLeafCount = 0;
            LastFallWindVelocity = 0.0;

            _bikeTime = 0.0;
            _bikeScrollOffset = 0.0;
            _bikeBassSmooth = 0.0;
            _bikeTrebleSmooth = 0.0;
            _bikeInitDone = false;
            LastBikeScrollOffset = 0.0;
            LastBikeLeafCount = 0;
        }

        private static void InitParticleRing(SeasonalParticle[] buffer, uint seedBase, int colorSlotCount, int glyphSlotCount) {
            uint s = seedBase;
            for (int i = 0; i < buffer.Length; i++) {
                uint r1 = NextXmasRand(ref s);
                uint r2 = NextXmasRand(ref s);
                uint r3 = NextXmasRand(ref s);
                buffer[i] = new SeasonalParticle {
                    X = ((r1 & 0xFFFFu) / 65536.0),
                    Y = (((r1 >> 16) & 0xFFFFu) / 65536.0),
                    Vx = 0.4 + (((r2 & 0xFFu) / 255.0) * 1.1),
                    Vy = 0.55 + ((((r2 >> 8) & 0xFFu) / 255.0) * 1.25),
                    Phase = (((r2 >> 16) & 0xFFFFu) / 65535.0) * (Math.PI * 2.0),
                    Speed = 1.6 + (((r3 & 0xFFu) / 255.0) * 3.0),
                    ColorSlot = (int)((r3 >> 8) % (uint)Math.Max(1, colorSlotCount)),
                    GlyphSlot = (int)((r3 >> 16) % (uint)Math.Max(1, glyphSlotCount))
                };
            }
        }

        private static double GetMetric(float[] metrics, int index) {
            if (metrics != null && index >= 0 && index < metrics.Length) {
                return Math.Clamp((double)metrics[index], 0.0, 1.0);
            }
            return 0.0;
        }

        private static double GetSpectrumSample(float[] spectrum, int index) {
            if (spectrum == null || spectrum.Length == 0) {
                return 0.0;
            }
            int idx = ((index % spectrum.Length) + spectrum.Length) % spectrum.Length;
            return Math.Clamp((double)spectrum[idx], 0.0, 1.0);
        }

        private static void DrawFilledDisc(NativeVisualizerCanvas canvas, int centerRow, int centerCol, double radiusR, double radiusC, char glyph, int fgRgb, int bgRgb, int rimRgb) {
            int rMin = (int)Math.Floor(centerRow - radiusR);
            int rMax = (int)Math.Ceiling(centerRow + radiusR);
            int cMin = (int)Math.Floor(centerCol - radiusC);
            int cMax = (int)Math.Ceiling(centerCol + radiusC);
            double invR2 = 1.0 / Math.Max(0.25, radiusR * radiusR);
            double invC2 = 1.0 / Math.Max(0.25, radiusC * radiusC);

            for (int r = rMin; r <= rMax; r++) {
                if (r < 0 || r >= canvas.Height) {
                    continue;
                }
                double dr = r - centerRow;
                double dr2 = (dr * dr) * invR2;
                for (int c = cMin; c <= cMax; c++) {
                    if (c < 0 || c >= canvas.Width) {
                        continue;
                    }
                    double dc = c - centerCol;
                    double d2 = dr2 + ((dc * dc) * invC2);
                    if (d2 <= 1.0) {
                        int useFg = (rimRgb >= 0 && d2 > 0.72) ? rimRgb : fgRgb;
                        SetSceneCell(canvas, r, c, glyph, useFg, bgRgb);
                    }
                }
            }
        }

        private static void DrawLineCells(NativeVisualizerCanvas canvas, double x0, double y0, double x1, double y1, char glyph, int fgRgb, int bgRgb) {
            double dx = x1 - x0;
            double dy = y1 - y0;
            int steps = Math.Max(1, (int)Math.Ceiling(Math.Max(Math.Abs(dx), Math.Abs(dy)) * 1.6));
            for (int s = 0; s <= steps; s++) {
                double t = (double)s / steps;
                int c = (int)Math.Round(x0 + (dx * t));
                int r = (int)Math.Round(y0 + (dy * t));
                if (r >= 0 && r < canvas.Height && c >= 0 && c < canvas.Width) {
                    SetSceneCell(canvas, r, c, glyph, fgRgb, bgRgb);
                }
            }
        }

        // =========================================================================
        // 1. SPRING MEADOW: FLOWER PLAIN WITH PETALS BLOWING IN THE WIND
        // =========================================================================
        public void RenderSpringMeadow(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 0 || h <= 0) {
                return;
            }

            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);
            _springTime += dt;

            if (!_springInitDone || _springLastW != w || _springLastH != h) {
                _springLastW = w;
                _springLastH = h;
                _springInitDone = true;
                InitParticleRing(_springPetals, 0x51A7BEEF, 5, PetalGlyphs.Length);

                uint fSeed = 0x9E3779B9u;
                for (int i = 0; i < _springFlowers.Length; i++) {
                    uint r1 = NextXmasRand(ref fSeed);
                    uint r2 = NextXmasRand(ref fSeed);
                    _springFlowers[i] = new SpringFlowerSpot {
                        ColNorm = (i + (((r1 & 0xFFu) / 255.0) * 0.7)) / _springFlowers.Length,
                        RowNorm = 0.08 + (((r1 >> 8) & 0xFFFFu) / 65535.0) * 0.88,
                        HeightCells = 1 + (int)((r2 & 0xFFu) % 2),
                        ColorSlot = (int)((r2 >> 8) % 5u),
                        GlyphSlot = (int)((r2 >> 16) % (uint)BloomGlyphs.Length),
                        SpecBin = (int)((r2 >> 24) & 0x1Fu),
                        Phase = (((r1 >> 24) & 0xFFu) / 255.0) * (Math.PI * 2.0)
                    };
                }
            }

            double bass = GetMetric(metrics, 2);
            double mid = GetMetric(metrics, 3);
            double treble = GetMetric(metrics, 4);

            double lerpRate = Math.Min(1.0, dt * 7.5);
            _springWindSmooth += (bass - _springWindSmooth) * lerpRate;
            _springTrebleSmooth += (treble - _springTrebleSmooth) * lerpRate;

            double windSpeed = 1.6 + (_springWindSmooth * 10.5) + (Math.Sin(_springTime * 1.15) * 0.85);
            LastSpringWindVelocity = windSpeed;

            int activePetals = Math.Clamp(18 + (int)Math.Round(_springTrebleSmooth * 124.0), 18, _springPetals.Length);
            LastActivePetalCount = activePetals;

            int skyTop = GetIndexedColor(palette, DefaultSpringMeadowPalette, 0);
            int skyHor = GetIndexedColor(palette, DefaultSpringMeadowPalette, 1);
            int sunCore = GetIndexedColor(palette, DefaultSpringMeadowPalette, 2);
            int cloudClr = GetIndexedColor(palette, DefaultSpringMeadowPalette, 3);
            int farHill = GetIndexedColor(palette, DefaultSpringMeadowPalette, 4);
            int meadowDark = GetIndexedColor(palette, DefaultSpringMeadowPalette, 5);
            int meadowBright = GetIndexedColor(palette, DefaultSpringMeadowPalette, 6);
            int stemGreen = GetIndexedColor(palette, DefaultSpringMeadowPalette, 7);

            int horizonBase = Math.Max(4, (int)Math.Round(h * 0.43));
            canvas.ClearFrame();

            // SKY & FAR ROLLING HILLS & GREEN MEADOW PLAIN
            for (int r = 0; r < h; r++) {
                double rowFrac = (double)r / Math.Max(1, horizonBase);
                int skyRowClr = BlendRgb(skyTop, skyHor, Math.Min(1.0, rowFrac));
                for (int c = 0; c < w; c++) {
                    double hillWave = Math.Sin((c * 0.065) + 0.4) * Math.Max(1.0, h * 0.055)
                                    + Math.Sin((c * 0.14) - 1.1) * Math.Max(0.8, h * 0.025);
                    int hillRow = horizonBase - (int)Math.Round(Math.Abs(hillWave));
                    int plainRow = horizonBase + 1 + (int)Math.Round(Math.Sin(c * 0.045) * 1.0);

                    if (r < hillRow) {
                        SetSceneCell(canvas, r, c, '\u2588', skyRowClr, skyRowClr);
                    } else if (r < plainRow) {
                        char hc = (r == hillRow) ? '\u2584' : '\u2588';
                        int fg = (r == hillRow) ? farHill : BlendRgb(farHill, meadowDark, 0.35);
                        int bg = (r == hillRow) ? skyRowClr : fg;
                        SetSceneCell(canvas, r, c, hc, fg, bg);
                    } else {
                        double depthT = (double)(r - plainRow) / Math.Max(1, (h - 1) - plainRow);
                        int grassBg = BlendRgb(meadowDark, meadowBright, depthT);
                        int grassTuft = BlendRgb(grassBg, stemGreen, 0.45);
                        int hash = ((r * 31) + (c * 17)) & 7;
                        char gc = (hash == 0 || hash == 5) ? '\u2591' : '\u2588';
                        SetSceneCell(canvas, r, c, gc, (gc == '\u2588') ? grassBg : grassTuft, grassBg);
                    }
                }
            }

            // SUN & DRIFTING PUFFY CLOUDS
            int sunR = Math.Max(2, (int)Math.Round(h * 0.16));
            int sunC = Math.Max(5, (int)Math.Round(w * 0.16));
            int sunGlow = BlendRgb(sunCore, skyHor, 0.25);
            DrawFilledDisc(canvas, sunR, sunC, Math.Max(1.4, h * 0.08), Math.Max(2.8, w * 0.032), '\u2588', sunCore, sunCore, sunGlow);

            for (int cl = 0; cl < 3; cl++) {
                double baseX = ((w * (0.28 + (cl * 0.29))) + (_springTime * (1.2 + (cl * 0.4)))) % (w + 18) - 9.0;
                int cloudR = Math.Max(2, (int)Math.Round(h * (0.11 + ((cl % 2) * 0.07))));
                int cloudC = (int)Math.Round(baseX);
                int cBg = BlendRgb(skyTop, skyHor, (double)cloudR / Math.Max(1, horizonBase));
                DrawFilledDisc(canvas, cloudR, cloudC, 1.2, 4.2, '\u2588', cloudClr, cBg, -1);
                DrawFilledDisc(canvas, cloudR - 1, cloudC + 1, 0.9, 2.4, '\u2588', cloudClr, cBg, -1);
            }

            // WILDFLOWER PLAIN WITH WIND SWAY
            int leanCols = (_springWindSmooth > 0.55) ? 2 : ((_springWindSmooth > 0.22) ? 1 : 0);
            int meadowSpan = Math.Max(2, (h - 1) - (horizonBase + 1));

            for (int i = 0; i < _springFlowers.Length; i++) {
                SpringFlowerSpot f = _springFlowers[i];
                int col = Math.Clamp((int)Math.Round(f.ColNorm * (w - 1)), 1, w - 2);
                int baseRow = Math.Clamp(horizonBase + 2 + (int)Math.Round(f.RowNorm * (meadowSpan - 1)), horizonBase + 1, h - 1);
                double depthT = Math.Clamp(f.RowNorm, 0.0, 1.0);
                int grassBg = BlendRgb(meadowDark, meadowBright, depthT);

                double specE = GetSpectrumSample(spectrum, f.SpecBin);
                int gustLean = leanCols + ((Math.Sin((_springTime * 3.2) + f.Phase + (col * 0.08)) > 0.45 && _springWindSmooth > 0.15) ? 1 : 0);

                // STEM
                if (f.HeightCells > 1 && (baseRow - 1) > horizonBase) {
                    char stemCh = (gustLean > 0) ? '/' : '|';
                    SetSceneCell(canvas, baseRow, col, stemCh, stemGreen, grassBg);
                }

                int headR = Math.Max(horizonBase + 1, baseRow - (f.HeightCells - 1));
                int headC = Math.Clamp(col + gustLean, 0, w - 1);
                int headBg = BlendRgb(meadowDark, meadowBright, Math.Clamp((double)(headR - horizonBase) / Math.Max(1, meadowSpan), 0.0, 1.0));
                int petalClr = GetIndexedColor(palette, DefaultSpringMeadowPalette, 8 + f.ColorSlot);
                if (specE > 0.65 || mid > 0.65) {
                    petalClr = BlendRgb(petalClr, GetIndexedColor(palette, DefaultSpringMeadowPalette, 13), 0.30);
                }
                char bloomCh = BloomGlyphs[f.GlyphSlot];
                SetSceneCell(canvas, headR, headC, bloomCh, petalClr, headBg);
            }

            // BLOWING PETAL PARTICLES ACROSS SKY & MEADOW
            for (int i = 0; i < activePetals; i++) {
                SeasonalParticle p = _springPetals[i];
                double pxNorm = p.X + ((_springTime * ((p.Vx * 0.04) + (windSpeed * 0.025))) + (Math.Sin((_springTime * p.Speed) + p.Phase) * 0.02));
                double pyNorm = p.Y + ((_springTime * (p.Vy * 0.035)) - (_springWindSmooth * 0.015 * Math.Cos((_springTime * p.Speed) + p.Phase)));
                double wx = pxNorm - Math.Floor(pxNorm);
                double wy = pyNorm - Math.Floor(pyNorm);
                int c = Math.Clamp((int)Math.Floor(wx * w), 0, w - 1);
                int r = Math.Clamp((int)Math.Floor(wy * h), 0, h - 1);
                int bg = (canvas.CurrBg[(r * w) + c] >= 0) ? canvas.CurrBg[(r * w) + c] : skyTop;
                int fg = GetIndexedColor(palette, DefaultSpringMeadowPalette, 8 + p.ColorSlot);
                char pg = PetalGlyphs[p.GlyphSlot];
                SetSceneCell(canvas, r, c, pg, fg, bg);
            }
        }

        // =========================================================================
        // 2. FLOWER GARDEN: DANCING HERO FLOWERS BESIDE GARDEN FENCE
        // =========================================================================
        public void RenderFlowerGarden(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 0 || h <= 0) {
                return;
            }

            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);
            _gardenTime += dt;

            if (!_gardenInitDone) {
                _gardenInitDone = true;
                InitParticleRing(_gardenPollen, 0xF10FE742u, 2, 2);
            }

            double bass = GetMetric(metrics, 2);
            double mid = GetMetric(metrics, 3);
            double treble = GetMetric(metrics, 4);
            double lerpRate = Math.Min(1.0, dt * 8.0);
            _gardenBassSmooth += (bass - _gardenBassSmooth) * lerpRate;
            _gardenMidSmooth += (mid - _gardenMidSmooth) * lerpRate;
            _gardenTrebleSmooth += (treble - _gardenTrebleSmooth) * lerpRate;

            double danceEnergy = (_gardenBassSmooth * 0.65) + (_gardenMidSmooth * 0.55);
            LastGardenDanceEnergy = danceEnergy;

            int skyClr = GetIndexedColor(palette, DefaultFlowerGardenPalette, 0);
            int fenceWood = GetIndexedColor(palette, DefaultFlowerGardenPalette, 1);
            int fenceLight = GetIndexedColor(palette, DefaultFlowerGardenPalette, 2);
            int soilClr = GetIndexedColor(palette, DefaultFlowerGardenPalette, 3);
            int leafDark = GetIndexedColor(palette, DefaultFlowerGardenPalette, 4);
            int leafBright = GetIndexedColor(palette, DefaultFlowerGardenPalette, 5);
            int stemGreen = GetIndexedColor(palette, DefaultFlowerGardenPalette, 6);
            int sunYellow = GetIndexedColor(palette, DefaultFlowerGardenPalette, 7);
            int brownCenter = GetIndexedColor(palette, DefaultFlowerGardenPalette, 8);
            int poppyRed = GetIndexedColor(palette, DefaultFlowerGardenPalette, 9);
            int tulipPink = GetIndexedColor(palette, DefaultFlowerGardenPalette, 10);
            int lavenderClr = GetIndexedColor(palette, DefaultFlowerGardenPalette, 11);
            int daisyWhite = GetIndexedColor(palette, DefaultFlowerGardenPalette, 12);
            int pollenGold = GetIndexedColor(palette, DefaultFlowerGardenPalette, 13);

            int fenceTopRow = Math.Max(3, (int)Math.Round(h * 0.24));
            int soilTopRow = Math.Max(fenceTopRow + 4, (int)Math.Round(h * 0.78));
            int railTop = fenceTopRow + Math.Max(2, (soilTopRow - fenceTopRow) / 4);
            int railBot = soilTopRow - Math.Max(2, (soilTopRow - fenceTopRow) / 4);

            canvas.ClearFrame();

            // SKY, PICKET FENCE, AND RICH GARDEN SOIL/FOLIAGE BED
            for (int r = 0; r < h; r++) {
                int skyRow = BlendRgb(skyClr, BlendRgb(skyClr, 0xFFFFFF, 0.28), (double)r / Math.Max(1, soilTopRow));
                for (int c = 0; c < w; c++) {
                    if (r < soilTopRow) {
                        bool isPicketCol = (c % 5) <= 2;
                        if (r == fenceTopRow && (c % 5) == 1) {
                            SetSceneCell(canvas, r, c, '^', fenceLight, skyRow);
                        } else if (r > fenceTopRow && isPicketCol) {
                            int pc = ((c % 5) == 0) ? fenceLight : fenceWood;
                            SetSceneCell(canvas, r, c, '\u2588', pc, pc);
                        } else if (r == railTop || r == railBot) {
                            SetSceneCell(canvas, r, c, '\u2500', fenceLight, skyRow);
                        } else {
                            SetSceneCell(canvas, r, c, '\u2588', skyRow, skyRow);
                        }
                    } else if (r == soilTopRow) {
                        int topLeaf = ((c & 1) == 0) ? leafBright : leafDark;
                        SetSceneCell(canvas, r, c, '\u2584', topLeaf, skyRow);
                    } else {
                        int bedMix = (((r + c) % 4) == 0) ? leafDark : soilClr;
                        SetSceneCell(canvas, r, c, '\u2593', leafDark, bedMix);
                    }
                }
            }

            // DANCING HERO FLOWERS
            int flowerCount = (w >= 115) ? 9 : 7;
            double colStep = (double)(w - 10) / Math.Max(1, flowerCount - 1);
            int[] petalChoices = new int[] { sunYellow, tulipPink, poppyRed, daisyWhite, lavenderClr };

            for (int fIdx = 0; fIdx < flowerCount; fIdx++) {
                int baseC = 5 + (int)Math.Round(fIdx * colStep);
                int baseR = soilTopRow;
                int specIdx = (fIdx * 11) % 32;
                double specE = GetSpectrumSample(spectrum, specIdx);
                double beatAmp = 0.7 + (danceEnergy * 2.1) + (specE * 1.4);

                double swayPhase = (_gardenTime * 3.4) + (fIdx * 1.05);
                double swayX = Math.Sin(swayPhase) * beatAmp * 1.35;
                int bobY = (int)Math.Round(Math.Sin((_gardenTime * 6.2) + (fIdx * 0.9)) * Math.Min(2.0, beatAmp * 0.65));

                int defaultStemH = Math.Max(5, (int)Math.Round(h * (0.34 + ((fIdx % 3) * 0.08))));
                int headR = Math.Clamp(baseR - defaultStemH + bobY, 3, Math.Max(3, baseR - 3));
                int headC = Math.Clamp(baseC + (int)Math.Round(swayX), 4, Math.Max(4, w - 5));

                // CURVING STEM + SIDE LEAVES
                int midStemR = (baseR + headR) / 2;
                int midStemC = (int)Math.Round((baseC + headC) * 0.5);
                DrawLineCells(canvas, baseC, baseR, midStemC, midStemR, (swayX >= 0.4) ? '/' : ((swayX <= -0.4) ? '\\' : '|'), stemGreen, skyClr);
                DrawLineCells(canvas, midStemC, midStemR, headC, headR, (swayX >= 0.4) ? '/' : ((swayX <= -0.4) ? '\\' : '|'), leafBright, skyClr);

                int leafR = Math.Clamp(midStemR + 1, 1, soilTopRow - 1);
                if (midStemC - 2 >= 0) {
                    SetSceneCell(canvas, leafR, midStemC - 1, '\u2584', leafBright, skyClr);
                    SetSceneCell(canvas, leafR, midStemC - 2, '\u2593', leafDark, skyClr);
                }
                if (midStemC + 2 < w) {
                    SetSceneCell(canvas, leafR, midStemC + 1, '\u2584', leafBright, skyClr);
                    SetSceneCell(canvas, leafR, midStemC + 2, '\u2593', leafDark, skyClr);
                }

                // LARGE BLOOMING PETAL RING + CENTER DISC
                int pColor = petalChoices[fIdx % petalChoices.Length];
                int cColor = ((fIdx % petalChoices.Length) == 0) ? brownCenter : sunYellow;
                double bloomRadiusC = (w >= 115 ? 3.2 : 2.5) + (specE * 0.9);
                double bloomRadiusR = 1.6 + (specE * 0.5);

                DrawFilledDisc(canvas, headR, headC, bloomRadiusR, bloomRadiusC, '\u2588', pColor, skyClr, BlendRgb(pColor, pollenGold, 0.25));
                SetSceneCell(canvas, headR, headC, '\u25CF', cColor, pColor);
                if (headC - 1 >= 0) {
                    SetSceneCell(canvas, headR, headC - 1, '\u2588', cColor, cColor);
                }
                if (headC + 1 < w) {
                    SetSceneCell(canvas, headR, headC + 1, '\u2588', cColor, cColor);
                }
            }

            // FLOATING POLLEN SPARKLES DRIVEN BY TREBLE
            int activePollen = Math.Clamp(12 + (int)Math.Round(_gardenTrebleSmooth * 48.0), 12, _gardenPollen.Length);
            for (int i = 0; i < activePollen; i++) {
                SeasonalParticle p = _gardenPollen[i];
                double wx = (p.X + (Math.Sin((_gardenTime * p.Speed) + p.Phase) * 0.04)) % 1.0;
                if (wx < 0.0) { wx += 1.0; }
                double wy = (p.Y - (_gardenTime * p.Vy * 0.05)) % 1.0;
                if (wy < 0.0) { wy += 1.0; }
                int c = Math.Clamp((int)Math.Floor(wx * w), 0, w - 1);
                int r = Math.Clamp((int)Math.Floor(wy * soilTopRow), 0, soilTopRow - 1);
                int bg = (canvas.CurrBg[(r * w) + c] >= 0) ? canvas.CurrBg[(r * w) + c] : skyClr;
                SetSceneCell(canvas, r, c, (p.GlyphSlot == 0) ? '\u2726' : '\u00B7', pollenGold, bg);
            }
        }

        // =========================================================================
        // 3. BEACH VOLLEYBALL: EARLY SUNSET SILHOUETTES & ARCING BALL
        // =========================================================================
        public void RenderBeachVolleyball(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 0 || h <= 0) {
                return;
            }

            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);
            _volleyTime += dt;

            double bass = GetMetric(metrics, 2);
            double mid = GetMetric(metrics, 3);
            double treble = GetMetric(metrics, 4);
            double lerpRate = Math.Min(1.0, dt * 7.0);
            _volleyBassSmooth += (bass - _volleyBassSmooth) * lerpRate;
            _volleyMidSmooth += (mid - _volleyMidSmooth) * lerpRate;
            _volleyTrebleSmooth += (treble - _volleyTrebleSmooth) * lerpRate;

            double rallySpeed = 0.52 + (_volleyBassSmooth * 0.45) + (_volleyMidSmooth * 0.35);
            _volleyRallyPhase = (_volleyRallyPhase + (dt * rallySpeed)) % 2.0;

            double glowIntensity = Math.Clamp(0.45 + (_volleyBassSmooth * 0.35) + (_volleyMidSmooth * 0.35), 0.3, 1.0);
            LastSunsetGlow = glowIntensity;

            int skyTop = GetIndexedColor(palette, DefaultVolleyballPalette, 0);
            int skyMid = GetIndexedColor(palette, DefaultVolleyballPalette, 1);
            int skyHor = GetIndexedColor(palette, DefaultVolleyballPalette, 2);
            int sunCore = GetIndexedColor(palette, DefaultVolleyballPalette, 3);
            int sunHalo = GetIndexedColor(palette, DefaultVolleyballPalette, 4);
            int oceanDeep = GetIndexedColor(palette, DefaultVolleyballPalette, 5);
            int oceanShimmer = GetIndexedColor(palette, DefaultVolleyballPalette, 6);
            int wetSand = GetIndexedColor(palette, DefaultVolleyballPalette, 7);
            int drySand = GetIndexedColor(palette, DefaultVolleyballPalette, 8);
            int silCore = GetIndexedColor(palette, DefaultVolleyballPalette, 9);
            int silRim = GetIndexedColor(palette, DefaultVolleyballPalette, 10);
            int netPost = GetIndexedColor(palette, DefaultVolleyballPalette, 11);
            int netMesh = GetIndexedColor(palette, DefaultVolleyballPalette, 12);
            int ballClr = GetIndexedColor(palette, DefaultVolleyballPalette, 13);

            int horizonR = Math.Max(6, (int)Math.Round(h * 0.46));
            int shoreR = Math.Max(horizonR + 3, (int)Math.Round(h * 0.61));
            int sunR = Math.Max(3, horizonR - Math.Max(2, (int)Math.Round(h * 0.08)));
            int sunC = w / 2;

            canvas.ClearFrame();

            // SKY GRADIENT + SETTING SUN + SHIMMERING OCEAN + BEACH SAND
            for (int r = 0; r < h; r++) {
                if (r < horizonR) {
                    double st = (double)r / Math.Max(1, horizonR - 1);
                    int skyRow = (st < 0.5)
                        ? BlendRgb(skyTop, skyMid, st * 2.0)
                        : BlendRgb(skyMid, BlendRgb(skyHor, sunHalo, glowIntensity * 0.25), (st - 0.5) * 2.0);
                    for (int c = 0; c < w; c++) {
                        double dx = (c - sunC) * 0.48;
                        double dy = (r - sunR);
                        double dist = Math.Sqrt((dx * dx) + (dy * dy));
                        double sunRadius = Math.Max(2.5, h * 0.13);
                        int cellClr = skyRow;
                        if (dist <= sunRadius) {
                            cellClr = BlendRgb(sunCore, sunHalo, (dist / sunRadius) * 0.4);
                        } else if (dist <= sunRadius * 2.3) {
                            double haloFactor = (1.0 - ((dist - sunRadius) / (sunRadius * 1.3))) * (0.45 * glowIntensity);
                            cellClr = BlendRgb(skyRow, sunHalo, haloFactor);
                        }
                        SetSceneCell(canvas, r, c, '\u2588', cellClr, cellClr);
                    }
                } else if (r < shoreR) {
                    double wt = (double)(r - horizonR) / Math.Max(1, (shoreR - 1) - horizonR);
                    int waterBase = BlendRgb(oceanDeep, BlendRgb(oceanDeep, skyMid, 0.25), 1.0 - wt);
                    for (int c = 0; c < w; c++) {
                        double halfColSpan = Math.Max(2.0, (w * 0.04) + (wt * w * 0.07));
                        double ripple = Math.Sin((_volleyTime * 4.5) + (r * 1.4) + (c * 0.35));
                        if (Math.Abs(c - sunC) <= halfColSpan && (ripple > -0.15 || _volleyTrebleSmooth > 0.45)) {
                            int shimmer = BlendRgb(waterBase, oceanShimmer, 0.55 + (0.35 * glowIntensity));
                            SetSceneCell(canvas, r, c, (ripple > 0.35) ? '\u2248' : '\u2592', shimmer, waterBase);
                        } else {
                            SetSceneCell(canvas, r, c, '\u2588', waterBase, waterBase);
                        }
                    }
                } else {
                    double sdt = (double)(r - shoreR) / Math.Max(1, (h - 1) - shoreR);
                    int sandClr = BlendRgb(wetSand, drySand, sdt);
                    for (int c = 0; c < w; c++) {
                        char sc = (((r * 17 + c * 11) % 9) == 0) ? '\u2591' : '\u2588';
                        SetSceneCell(canvas, r, c, sc, BlendRgb(sandClr, wetSand, 0.25), sandClr);
                    }
                }
            }

            // VOLLEYBALL NET IN CENTER
            int netTopR = Math.Max(horizonR - 3, (int)Math.Round(h * 0.38));
            int netMeshBotR = Math.Min(h - 3, (int)Math.Round(h * 0.56));
            int netGroundR = Math.Min(h - 2, (int)Math.Round(h * 0.80));
            int netHalfW = Math.Max(3, (int)Math.Round(w * 0.05));
            int netLeftC = sunC - netHalfW;
            int netRightC = sunC + netHalfW;

            DrawLineCells(canvas, netLeftC, netTopR, netLeftC, netGroundR, '\u2502', netPost, (canvas.CurrBg[(netGroundR * w) + netLeftC] >= 0 ? canvas.CurrBg[(netGroundR * w) + netLeftC] : drySand));
            DrawLineCells(canvas, netRightC, netTopR, netRightC, netGroundR, '\u2502', netPost, (canvas.CurrBg[(netGroundR * w) + netRightC] >= 0 ? canvas.CurrBg[(netGroundR * w) + netRightC] : drySand));
            for (int r = netTopR; r <= netMeshBotR; r++) {
                for (int c = netLeftC + 1; c < netRightC; c++) {
                    int bg = (canvas.CurrBg[(r * w) + c] >= 0) ? canvas.CurrBg[(r * w) + c] : oceanDeep;
                    char mc = (r == netTopR || r == netMeshBotR) ? '\u2500' : ((((r + c) % 2) == 0) ? '+' : '\u2591');
                    SetSceneCell(canvas, r, c, mc, netMesh, bg);
                }
            }

            // BALL PARABOLIC ARC POSITION
            bool goingRight = _volleyRallyPhase <= 1.0;
            double segT = goingRight ? _volleyRallyPhase : (_volleyRallyPhase - 1.0);
            double leftHitX = w * 0.25;
            double rightHitX = w * 0.75;
            double ballX = goingRight
                ? leftHitX + ((rightHitX - leftHitX) * segT)
                : rightHitX - ((rightHitX - leftHitX) * segT);
            double arcHeight = Math.Max(4.0, h * 0.30) + (_volleyBassSmooth * h * 0.09);
            double peakClearR = Math.Min(netTopR - 2.0, shoreR - 1.0);
            double hitR = Math.Max(peakClearR + 2.0, h * 0.62);
            double ballY = hitR - (Math.Sin(segT * Math.PI) * arcHeight);
            LastVolleyballX = ballX;
            LastVolleyballY = ballY;

            // SILHOUETTED VOLLEYBALL PLAYERS (2 LEFT, 2 RIGHT)
            double leftJump = (!goingRight && segT > 0.72) ? Math.Sin(((segT - 0.72) / 0.28) * Math.PI) : ((goingRight && segT < 0.22) ? Math.Sin(((0.22 - segT) / 0.22) * Math.PI) : 0.0);
            double rightJump = (goingRight && segT > 0.72) ? Math.Sin(((segT - 0.72) / 0.28) * Math.PI) : ((!goingRight && segT < 0.22) ? Math.Sin(((0.22 - segT) / 0.22) * Math.PI) : 0.0);

            int[] playerCols = new int[] {
                Math.Max(4, (int)Math.Round(w * 0.16)),
                Math.Max(8, (int)Math.Round(w * 0.31)),
                Math.Min(w - 9, (int)Math.Round(w * 0.69)),
                Math.Min(w - 5, (int)Math.Round(w * 0.84))
            };
            double[] playerJumps = new double[] {
                leftJump * 0.3,
                leftJump * (1.2 + (_volleyBassSmooth * 1.8)),
                rightJump * (1.2 + (_volleyBassSmooth * 1.8)),
                rightJump * 0.3
            };

            int figureH = Math.Clamp((int)Math.Round(h * 0.22), 5, 10);
            for (int p = 0; p < 4; p++) {
                int pc = playerCols[p];
                int footR = Math.Min(h - 2, (int)Math.Round((h * 0.84) + ((p == 1 || p == 2) ? 1 : -1)) - (int)Math.Round(playerJumps[p]));
                int hipR = footR - Math.Max(2, figureH / 2);
                int shoulderR = hipR - Math.Max(2, figureH / 3);
                int headR = shoulderR - 1;
                bool facingRight = (p < 2);
                int rimDir = facingRight ? 1 : -1;

                // LEGS
                DrawLineCells(canvas, pc, hipR, pc - 1, footR, '/', silCore, drySand);
                DrawLineCells(canvas, pc, hipR, pc + 1, footR, '\\', silCore, drySand);
                // TORSO + SUNSET RIM HIGHLIGHT
                DrawLineCells(canvas, pc, shoulderR, pc, hipR, '\u2588', silCore, silCore);
                if (pc + rimDir >= 0 && pc + rimDir < w) {
                    DrawLineCells(canvas, pc + rimDir, shoulderR, pc + rimDir, hipR, '\u2592', silRim, drySand);
                }
                // RAISED ARMS (SETTING / SPIKING)
                int armTipR = (playerJumps[p] > 0.35) ? Math.Max(1, shoulderR - 2) : shoulderR - 1;
                DrawLineCells(canvas, pc, shoulderR, pc + (rimDir * 2), armTipR, facingRight ? '/' : '\\', silCore, drySand);
                DrawLineCells(canvas, pc, shoulderR, pc + rimDir, armTipR - 1, facingRight ? '/' : '\\', silRim, drySand);
                // HEAD
                if (headR >= 0 && headR < h) {
                    int headBg = (canvas.CurrBg[(headR * w) + pc] >= 0) ? canvas.CurrBg[(headR * w) + pc] : skyHor;
                    SetSceneCell(canvas, headR, pc, '\u25CF', silCore, headBg);
                    if (pc + rimDir >= 0 && pc + rimDir < w) {
                        SetSceneCell(canvas, headR, pc + rimDir, '\u2591', silRim, headBg);
                    }
                }
            }

            // DRAW VOLLEYBALL LAST SO IT STAYS CRISP OVER SKY/NET
            int br = Math.Clamp((int)Math.Round(ballY), 1, h - 2);
            int bc = Math.Clamp((int)Math.Round(ballX), 1, w - 2);
            int ballBg = (canvas.CurrBg[(br * w) + bc] >= 0) ? canvas.CurrBg[(br * w) + bc] : skyHor;
            SetSceneCell(canvas, br, bc, '\u25CF', ballClr, ballBg);
            if (bc + 1 < w) {
                SetSceneCell(canvas, br, bc + 1, '\u2592', blendOrb(ballClr, sunHalo), ballBg);
            }
        }

        private static int blendOrb(int a, int b) {
            return BlendRgb(a, b, 0.35);
        }

        // =========================================================================
        // 4. OCEAN WAVES: TOP-DOWN SHORE WITH BLUE & YELLOW SANDAL ON LEFT
        // =========================================================================
        public void RenderOceanWaves(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 0 || h <= 0) {
                return;
            }

            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);
            _oceanTime += dt;

            if (!_oceanInitDone) {
                _oceanInitDone = true;
                InitParticleRing(_oceanSparkles, 0x0CEAA991u, 1, 2);
            }

            double bass = GetMetric(metrics, 2);
            double mid = GetMetric(metrics, 3);
            double treble = GetMetric(metrics, 4);
            double lerpRate = Math.Min(1.0, dt * 7.5);
            _oceanBassSmooth += (bass - _oceanBassSmooth) * lerpRate;
            _oceanMidSmooth += (mid - _oceanMidSmooth) * lerpRate;
            _oceanTrebleSmooth += (treble - _oceanTrebleSmooth) * lerpRate;

            double waveCycle = Math.Sin(_oceanTime * 1.65);
            double surgeReach = Math.Clamp(0.06 + (0.07 * (waveCycle * 0.5 + 0.5)) + (_oceanBassSmooth * 0.12) + (_oceanMidSmooth * 0.05), 0.04, 0.28);
            LastWaveSurge = surgeReach;

            int drySandLight = GetIndexedColor(palette, DefaultOceanWavesPalette, 0);
            int drySandGrain = GetIndexedColor(palette, DefaultOceanWavesPalette, 1);
            int wetSand = GetIndexedColor(palette, DefaultOceanWavesPalette, 2);
            int oceanDeep = GetIndexedColor(palette, DefaultOceanWavesPalette, 3);
            int oceanMid = GetIndexedColor(palette, DefaultOceanWavesPalette, 4);
            int shallowTeal = GetIndexedColor(palette, DefaultOceanWavesPalette, 5);
            int foamBright = GetIndexedColor(palette, DefaultOceanWavesPalette, 6);
            int foamMist = GetIndexedColor(palette, DefaultOceanWavesPalette, 7);
            int sandalYellow = GetIndexedColor(palette, DefaultOceanWavesPalette, 8);
            int sandalYellowShade = GetIndexedColor(palette, DefaultOceanWavesPalette, 9);
            int sandalBlue = GetIndexedColor(palette, DefaultOceanWavesPalette, 10);
            int sandalBlueHi = GetIndexedColor(palette, DefaultOceanWavesPalette, 11);
            int shellCoral = GetIndexedColor(palette, DefaultOceanWavesPalette, 12);
            int sparkleWhite = GetIndexedColor(palette, DefaultOceanWavesPalette, 13);

            canvas.ClearFrame();

            // TOP-DOWN SHORELINE: LEFT DRY SAND -> WET WASH -> LAYERED TURQUOISE/DEEP WAVES
            for (int r = 0; r < h; r++) {
                double yNorm = (double)r / Math.Max(1, h - 1);
                double shoreCurve = 0.44 + (0.045 * Math.Sin((yNorm * 4.2) + 0.3)) + ((yNorm - 0.5) * 0.08);
                double wetMaxNorm = shoreCurve;
                double waveFrontNorm = shoreCurve - (surgeReach * 0.65) + (0.025 * Math.Sin((yNorm * 8.5) + (_oceanTime * 2.2)));
                double wave2FrontNorm = shoreCurve + 0.16 + (0.03 * Math.Sin((yNorm * 6.5) - (_oceanTime * 2.6)));

                for (int c = 0; c < w; c++) {
                    double xNorm = (double)c / Math.Max(1, w - 1);
                    if (xNorm < waveFrontNorm - 0.03) {
                        // SAND ZONE (LEFT)
                        if (xNorm < wetMaxNorm - 0.14) {
                            int grainHash = ((r * 19) + (c * 37)) & 7;
                            char sc = (grainHash == 0) ? '\u00B7' : ((grainHash == 4) ? '\u2591' : '\u2588');
                            int sfg = (grainHash == 0 || grainHash == 4) ? drySandGrain : drySandLight;
                            SetSceneCell(canvas, r, c, sc, sfg, drySandLight);
                        } else {
                            // WET-SAND GLISTEN LINE FROM PRIOR WAVES
                            double wt = Math.Clamp((xNorm - (wetMaxNorm - 0.14)) / 0.14, 0.0, 1.0);
                            int wc = BlendRgb(drySandGrain, wetSand, wt);
                            SetSceneCell(canvas, r, c, ((c + r) % 4 == 0) ? '\u2591' : '\u2588', BlendRgb(wc, drySandLight, 0.2), wc);
                        }
                    } else if (xNorm < waveFrontNorm + 0.028) {
                        // PRIMARY FROTHY WHITE FOAM CREST WASHING ASHORE
                        double ft = Math.Abs(xNorm - waveFrontNorm) / 0.028;
                        char fc = (ft < 0.45) ? '\u2588' : ((ft < 0.78) ? '\u2593' : '\u2592');
                        int fBg = (xNorm < waveFrontNorm) ? wetSand : shallowTeal;
                        SetSceneCell(canvas, r, c, fc, (ft < 0.65) ? foamBright : foamMist, fBg);
                    } else if (xNorm < wave2FrontNorm) {
                        // SHALLOW TURQUOISE SWASH ZONE
                        double depth = Math.Clamp((xNorm - waveFrontNorm) / Math.Max(0.05, wave2FrontNorm - waveFrontNorm), 0.0, 1.0);
                        int wClr = BlendRgb(shallowTeal, oceanMid, depth * 0.75);
                        double foamSwirl = Math.Sin((yNorm * 14.0) + (xNorm * 22.0) - (_oceanTime * 3.0));
                        if (foamSwirl > 0.72) {
                            SetSceneCell(canvas, r, c, '\u2591', foamMist, wClr);
                        } else {
                            SetSceneCell(canvas, r, c, '\u2248', BlendRgb(wClr, foamMist, 0.25), wClr);
                        }
                    } else if (xNorm < wave2FrontNorm + 0.022) {
                        // SECONDARY OFFSHORE BREAKING CREST
                        SetSceneCell(canvas, r, c, '\u2593', foamBright, oceanMid);
                    } else {
                        // DEEP OCEAN WATER (RIGHT)
                        double deepT = Math.Clamp((xNorm - wave2FrontNorm) / 0.40, 0.0, 1.0);
                        int dClr = BlendRgb(oceanMid, oceanDeep, deepT);
                        double swell = Math.Sin((xNorm * 24.0) - (_oceanTime * 2.5) + (yNorm * 5.0));
                        SetSceneCell(canvas, r, c, (swell > 0.6) ? '\u2248' : '\u2588', BlendRgb(dClr, shallowTeal, 0.22), dClr);
                    }
                }
            }

            // TINY SEASHELL ACCENTS ON DRY SAND
            int shellR1 = Math.Clamp((int)Math.Round(h * 0.22), 1, h - 2);
            int shellC1 = Math.Clamp((int)Math.Round(w * 0.26), 1, w - 2);
            int shellR2 = Math.Clamp((int)Math.Round(h * 0.82), 1, h - 2);
            int shellC2 = Math.Clamp((int)Math.Round(w * 0.14), 1, w - 2);
            SetSceneCell(canvas, shellR1, shellC1, '\u2740', shellCoral, drySandLight);
            SetSceneCell(canvas, shellR2, shellC2, '\u25CB', foamBright, drySandLight);

            // BLUE AND YELLOW FLIP-FLOP SANDAL SITTING ON LEFT DRY SAND
            double centerR = h * 0.56;
            double centerC = w * 0.14;
            double soleLenR = Math.Max(3.2, h * 0.18);
            double soleWidC = Math.Max(2.2, w * 0.042);
            double cosA = 0.94;
            double sinA = -0.34; // SLIGHT NATURAL ANGLE

            int minR = Math.Max(1, (int)Math.Floor(centerR - soleLenR - 2));
            int maxR = Math.Min(h - 2, (int)Math.Ceiling(centerR + soleLenR + 2));
            int minC = Math.Max(1, (int)Math.Floor(centerC - soleWidC - 3));
            int maxC = Math.Min(w - 2, (int)Math.Ceiling(centerC + soleWidC + 3));

            for (int r = minR; r <= maxR; r++) {
                for (int c = minC; c <= maxC; c++) {
                    double dy = r - centerR;
                    double dx = (c - centerC) * 0.58; // COMPENSATE TERMINAL CELL ASPECT RATIO
                    double ry = (dy * cosA) - (dx * sinA);
                    double rx = (dy * sinA) + (dx * cosA);

                    double u = rx / Math.Max(1.0, soleWidC * 0.62);
                    double v = ry / Math.Max(1.0, soleLenR);
                    // SLIGHTLY NARROWER HEEL AT BOTTOM (V > 0)
                    double widthProfile = (v > 0.0) ? (1.0 - (0.18 * v)) : (1.0 - (0.08 * Math.Abs(v)));
                    double dist2 = ((u / Math.Max(0.4, widthProfile)) * (u / Math.Max(0.4, widthProfile))) + (v * v);
                    if (dist2 <= 1.0) {
                        int soleFg = (dist2 > 0.72) ? sandalYellowShade : sandalYellow;
                        SetSceneCell(canvas, r, c, '\u2588', soleFg, soleFg);

                        // BLUE Y-STRAP (TOE POST NEAR UPPER CENTER + TWO DIAGONAL WINGS)
                        bool onToePost = (v >= -0.45 && v <= -0.15 && Math.Abs(u) <= 0.22);
                        bool onLeftWing = (v >= -0.18 && v <= 0.42 && Math.Abs(u + ((v + 0.18) * 1.15)) <= 0.26);
                        bool onRightWing = (v >= -0.18 && v <= 0.42 && Math.Abs(u - ((v + 0.18) * 1.15)) <= 0.26);
                        if (onToePost || onLeftWing || onRightWing) {
                            int strapClr = (v < 0.05) ? sandalBlueHi : sandalBlue;
                            SetSceneCell(canvas, r, c, '\u2588', strapClr, strapClr);
                        }
                    }
                }
            }

            // TREBLE WATER SPARKLES OVER RIGHT OCEAN HALF
            int sparkleCount = Math.Clamp(6 + (int)Math.Round(_oceanTrebleSmooth * 36.0), 6, _oceanSparkles.Length);
            for (int i = 0; i < sparkleCount; i++) {
                SeasonalParticle p = _oceanSparkles[i];
                double twinkle = Math.Sin((_oceanTime * 5.0) + p.Phase);
                if (twinkle < 0.15) {
                    continue;
                }
                int c = Math.Clamp((int)Math.Round(w * (0.52 + (p.X * 0.46))), 0, w - 1);
                int r = Math.Clamp((int)Math.Round(p.Y * (h - 1)), 0, h - 1);
                int bg = (canvas.CurrBg[(r * w) + c] >= 0) ? canvas.CurrBg[(r * w) + c] : oceanDeep;
                SetSceneCell(canvas, r, c, (twinkle > 0.65) ? '\u2726' : '\u00B7', sparkleWhite, bg);
            }
        }

        // =========================================================================
        // 5. AUTUMN PATHWAY: FOREST TRAIL WITH AUTUMN TREES & FALLING LEAVES
        // =========================================================================
        public void RenderAutumnPath(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 0 || h <= 0) {
                return;
            }

            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);
            _fallTime += dt;

            if (!_fallInitDone) {
                _fallInitDone = true;
                InitParticleRing(_fallLeaves, 0xFA11C0DEu, 5, AutumnLeafGlyphs.Length);
            }

            double bass = GetMetric(metrics, 2);
            double mid = GetMetric(metrics, 3);
            double treble = GetMetric(metrics, 4);
            double lerpRate = Math.Min(1.0, dt * 7.5);
            _fallWindSmooth += (bass - _fallWindSmooth) * lerpRate;
            _fallTrebleSmooth += (treble - _fallTrebleSmooth) * lerpRate;

            double windVel = 0.8 + (_fallWindSmooth * 8.5) + (Math.Sin(_fallTime * 1.1) * 0.7);
            LastFallWindVelocity = windVel;
            int activeLeaves = Math.Clamp(16 + (int)Math.Round(_fallTrebleSmooth * 124.0), 16, _fallLeaves.Length);
            LastActiveFallLeafCount = activeLeaves;

            int skyTop = GetIndexedColor(palette, DefaultAutumnPathPalette, 0);
            int mistGold = GetIndexedColor(palette, DefaultAutumnPathPalette, 1);
            int barkDark = GetIndexedColor(palette, DefaultAutumnPathPalette, 2);
            int barkWarm = GetIndexedColor(palette, DefaultAutumnPathPalette, 3);
            int pathSoil = GetIndexedColor(palette, DefaultAutumnPathPalette, 4);
            int pathShadow = GetIndexedColor(palette, DefaultAutumnPathPalette, 5);
            int canopyCrimson = GetIndexedColor(palette, DefaultAutumnPathPalette, 6);
            int canopyOrange = GetIndexedColor(palette, DefaultAutumnPathPalette, 7);
            int canopyAmber = GetIndexedColor(palette, DefaultAutumnPathPalette, 8);
            int canopyGold = GetIndexedColor(palette, DefaultAutumnPathPalette, 9);
            int canopyRusset = GetIndexedColor(palette, DefaultAutumnPathPalette, 10);
            int forestOlive = GetIndexedColor(palette, DefaultAutumnPathPalette, 11);
            int leafBright = GetIndexedColor(palette, DefaultAutumnPathPalette, 12);
            int sunbeamCream = GetIndexedColor(palette, DefaultAutumnPathPalette, 13);

            int horizonR = Math.Max(4, (int)Math.Round(h * 0.34));
            int vanishC = w / 2;
            canvas.ClearFrame();

            // SKY MIST + AUTUMN FOREST FLOOR + WINDING PERSPECTIVE PATHWAY
            for (int r = 0; r < h; r++) {
                if (r < horizonR) {
                    double st = (double)r / Math.Max(1, horizonR - 1);
                    int skyClr = BlendRgb(skyTop, BlendRgb(mistGold, sunbeamCream, mid * 0.45), st);
                    for (int c = 0; c < w; c++) {
                        double centerProx = Math.Max(0.0, 1.0 - (Math.Abs(c - vanishC) / Math.Max(4.0, w * 0.25)));
                        int beamClr = BlendRgb(skyClr, sunbeamCream, centerProx * 0.35 * st);
                        SetSceneCell(canvas, r, c, '\u2588', beamClr, beamClr);
                    }
                } else {
                    double depth = (double)(r - horizonR) / Math.Max(1, (h - 1) - horizonR);
                    double curveOffset = Math.Sin(depth * 2.4) * (w * 0.04);
                    double pathCenter = vanishC + curveOffset;
                    double pathHalfW = 1.5 + (depth * depth * (w * 0.20));

                    for (int c = 0; c < w; c++) {
                        double distFromPath = Math.Abs(c - pathCenter);
                        if (distFromPath <= pathHalfW) {
                            double edgeT = distFromPath / Math.Max(1.0, pathHalfW);
                            int dirt = BlendRgb(pathSoil, pathShadow, edgeT * 0.72);
                            int speckle = ((r * 29) + (c * 43)) % 17;
                            if (speckle == 0) {
                                SetSceneCell(canvas, r, c, '\u273F', canopyGold, dirt);
                            } else if (speckle == 7) {
                                SetSceneCell(canvas, r, c, '\u2022', canopyCrimson, dirt);
                            } else {
                                SetSceneCell(canvas, r, c, (speckle == 3) ? '\u2591' : '\u2588', BlendRgb(dirt, pathShadow, 0.25), dirt);
                            }
                        } else {
                            // LEAF-CARPETED FOREST FLOOR FLANKING PATHWAY
                            int floorHash = ((r * 13) + (c * 23)) % 6;
                            int fg = (floorHash == 0) ? canopyCrimson : ((floorHash == 2) ? canopyOrange : ((floorHash == 4) ? canopyGold : canopyRusset));
                            int bg = (floorHash == 5) ? forestOlive : pathShadow;
                            char ch = (floorHash < 2) ? '\u2593' : '\u2592';
                            SetSceneCell(canvas, r, c, ch, fg, bg);
                        }
                    }
                }
            }

            // FLANKING AUTUMN TREES WITH CANOPY OVERARCHING THE TRAIL
            int[] treeCols = new int[] {
                (int)Math.Round(w * 0.38), (int)Math.Round(w * 0.62),
                (int)Math.Round(w * 0.24), (int)Math.Round(w * 0.76),
                (int)Math.Round(w * 0.09), (int)Math.Round(w * 0.91)
            };
            double[] treeScales = new double[] { 0.45, 0.45, 0.72, 0.72, 1.0, 1.0 };
            int[] canopyChoices = new int[] { canopyGold, canopyOrange, canopyCrimson, canopyAmber, canopyRusset, canopyOrange };

            for (int t = 0; t < treeCols.Length; t++) {
                int tc = treeCols[t];
                double scale = treeScales[t];
                int trunkBaseR = Math.Clamp(horizonR + (int)Math.Round(scale * (h - horizonR) * 0.86), horizonR + 2, Math.Max(horizonR + 2, h - 1));
                int trunkTopR = Math.Max(1, (int)Math.Round(horizonR * (1.0 - (scale * 0.65))));
                int halfThick = (scale >= 0.95 && w >= 100) ? 2 : ((scale >= 0.7) ? 1 : 0);

                // TRUNK + BRANCHES
                for (int r = trunkTopR; r <= trunkBaseR; r++) {
                    for (int dc = -halfThick; dc <= halfThick; dc++) {
                        int c = Math.Clamp(tc + dc, 0, w - 1);
                        int tClr = (dc == halfThick && t % 2 == 0) ? barkWarm : barkDark;
                        SetSceneCell(canvas, r, c, '\u2588', tClr, barkDark);
                    }
                }
                int branchDir = (t % 2 == 0) ? 1 : -1;
                DrawLineCells(canvas, tc, trunkTopR + 2, tc + (branchDir * (4 + (int)(scale * 5))), Math.Max(0, trunkTopR - 1), (branchDir > 0) ? '/' : '\\', barkWarm, skyTop);

                // DENSE AUTUMN CANOPY CLUSTER
                double crownRadR = 2.0 + (scale * Math.Max(2.2, h * 0.14));
                double crownRadC = 4.5 + (scale * Math.Max(5.0, w * 0.10));
                int crownR = Math.Max(1, trunkTopR);
                int cMin = Math.Max(0, (int)Math.Floor(tc - crownRadC));
                int cMax = Math.Min(w - 1, (int)Math.Ceiling(tc + crownRadC));
                int rMin = Math.Max(0, (int)Math.Floor(crownR - crownRadR));
                int rMax = Math.Min(h - 1, (int)Math.Ceiling(crownR + crownRadR));
                int baseLeafClr = canopyChoices[t];
                int specBoost = (GetSpectrumSample(spectrum, t * 5) > 0.5) ? leafBright : canopyGold;

                for (int r = rMin; r <= rMax; r++) {
                    double dr = (r - crownR) / Math.Max(0.5, crownRadR);
                    for (int c = cMin; c <= cMax; c++) {
                        double dc = (c - tc) / Math.Max(0.5, crownRadC);
                        double d2 = (dr * dr) + (dc * dc);
                        if (d2 <= 1.0) {
                            int tex = ((r * 17) + (c * 13) + t) & 3;
                            int lFg = (tex == 0) ? specBoost : ((tex == 1) ? canopyCrimson : ((tex == 2) ? baseLeafClr : canopyAmber));
                            char lCh = (d2 > 0.72) ? ((tex == 0) ? '\u2592' : '\u2593') : '\u2588';
                            SetSceneCell(canvas, r, c, lCh, lFg, baseLeafClr);
                        }
                    }
                }
            }

            // FALLING AUTUMN LEAVES SWIRLING TO THE FOREST FLOOR
            for (int i = 0; i < activeLeaves; i++) {
                SeasonalParticle p = _fallLeaves[i];
                double pxNorm = p.X + ((_fallTime * (windVel * 0.022)) + (Math.Sin((_fallTime * p.Speed) + p.Phase) * 0.03));
                double pyNorm = p.Y + (_fallTime * p.Vy * 0.055);
                double wx = pxNorm - Math.Floor(pxNorm);
                double wy = pyNorm - Math.Floor(pyNorm);
                int c = Math.Clamp((int)Math.Floor(wx * w), 0, w - 1);
                int r = Math.Clamp((int)Math.Floor(wy * h), 0, h - 1);
                int bg = (canvas.CurrBg[(r * w) + c] >= 0) ? canvas.CurrBg[(r * w) + c] : skyTop;
                int lClr = GetIndexedColor(palette, DefaultAutumnPathPalette, 6 + (p.ColorSlot % 4));
                if ((i & 3) == 0) {
                    lClr = leafBright;
                }
                SetSceneCell(canvas, r, c, AutumnLeafGlyphs[p.GlyphSlot], lClr, bg);
            }
        }

        // =========================================================================
        // 6. AUTUMN BIKE RIDE: CHILDREN RIDING BIKES ON LATE-AFTERNOON SUBURBAN STREET
        // =========================================================================
        public void RenderAutumnBikeRide(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 0 || h <= 0) {
                return;
            }

            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);
            _bikeTime += dt;

            if (!_bikeInitDone) {
                _bikeInitDone = true;
                InitParticleRing(_bikeLeaves, 0xB1CE2026u, 4, AutumnLeafGlyphs.Length);
            }

            double bass = GetMetric(metrics, 2);
            double mid = GetMetric(metrics, 3);
            double treble = GetMetric(metrics, 4);
            double lerpRate = Math.Min(1.0, dt * 8.0);
            _bikeBassSmooth += (bass - _bikeBassSmooth) * lerpRate;
            _bikeTrebleSmooth += (treble - _bikeTrebleSmooth) * lerpRate;

            double rideSpeed = 9.0 + (_bikeBassSmooth * 18.0) + (mid * 5.0);
            _bikeScrollOffset += dt * rideSpeed;
            LastBikeScrollOffset = _bikeScrollOffset;

            int activeLeaves = Math.Clamp(14 + (int)Math.Round(_bikeTrebleSmooth * 96.0), 14, _bikeLeaves.Length);
            LastBikeLeafCount = activeLeaves;

            int skyUpper = GetIndexedColor(palette, DefaultAutumnBikePalette, 0);
            int skyMid = GetIndexedColor(palette, DefaultAutumnBikePalette, 1);
            int skyHor = GetIndexedColor(palette, DefaultAutumnBikePalette, 2);
            int sunClr = GetIndexedColor(palette, DefaultAutumnBikePalette, 3);
            int houseSil = GetIndexedColor(palette, DefaultAutumnBikePalette, 4);
            int houseRoof = GetIndexedColor(palette, DefaultAutumnBikePalette, 5);
            int warmWindow = GetIndexedColor(palette, DefaultAutumnBikePalette, 6);
            int asphalt = GetIndexedColor(palette, DefaultAutumnBikePalette, 7);
            int stripeClr = GetIndexedColor(palette, DefaultAutumnBikePalette, 8);
            int sidewalk = GetIndexedColor(palette, DefaultAutumnBikePalette, 9);
            int riderSil = GetIndexedColor(palette, DefaultAutumnBikePalette, 10);
            int rimHi = GetIndexedColor(palette, DefaultAutumnBikePalette, 11);

            int horizonR = Math.Clamp((int)Math.Round(h * 0.54), 3, Math.Max(3, h - 5));
            int sidewalkBotR = Math.Clamp(horizonR + 2, 4, Math.Max(4, h - 3));
            int streetCenterR = Math.Clamp((sidewalkBotR + h) / 2, sidewalkBotR + 1, Math.Max(sidewalkBotR + 1, h - 2));

            canvas.ClearFrame();

            // LATE-AFTERNOON SKY GRADIENT + SUN + SIDEWALK + SUBURBAN ASPHALT STREET
            int sunR = Math.Max(2, (int)Math.Round(h * 0.24));
            int sunC = Math.Min(w - 6, (int)Math.Round(w * 0.78));
            int bgScroll = (int)Math.Floor(_bikeScrollOffset * 0.45);
            int fgScroll = (int)Math.Floor(_bikeScrollOffset);

            for (int r = 0; r < h; r++) {
                if (r < horizonR) {
                    double st = (double)r / Math.Max(1, horizonR - 1);
                    int skyClr = (st < 0.55)
                        ? BlendRgb(skyUpper, skyMid, st / 0.55)
                        : BlendRgb(skyMid, skyHor, (st - 0.55) / 0.45);
                    for (int c = 0; c < w; c++) {
                        SetSceneCell(canvas, r, c, '\u2588', skyClr, skyClr);
                    }
                } else if (r < sidewalkBotR) {
                    int curbFg = (r == sidewalkBotR - 1) ? BlendRgb(sidewalk, asphalt, 0.45) : sidewalk;
                    char curbCh = (r == sidewalkBotR - 1) ? '\u2584' : '\u2588';
                    for (int c = 0; c < w; c++) {
                        SetSceneCell(canvas, r, c, curbCh, curbFg, sidewalk);
                    }
                } else {
                    for (int c = 0; c < w; c++) {
                        bool onStripe = (r == streetCenterR) && (((c + fgScroll) % 14) < 7);
                        if (onStripe) {
                            SetSceneCell(canvas, r, c, '\u2500', stripeClr, asphalt);
                        } else {
                            int grain = ((r * 19 + c + fgScroll) % 13 == 0) ? 1 : 0;
                            SetSceneCell(canvas, r, c, (grain == 1) ? '\u2591' : '\u2588', BlendRgb(asphalt, sidewalk, 0.25), asphalt);
                        }
                    }
                }
            }

            // LOW AFTERNOON SUN
            DrawFilledDisc(canvas, sunR, sunC, Math.Max(1.3, h * 0.08), Math.Max(2.6, w * 0.032), '\u2588', sunClr, sunClr, rimHi);

            // SCROLLING SUBURBAN HOUSES & TREES ALONG HORIZON
            int blockPeriod = 34;
            int minBlock = (bgScroll / blockPeriod) - 1;
            int maxBlock = ((bgScroll + w) / blockPeriod) + 1;
            for (int b = minBlock; b <= maxBlock; b++) {
                int houseLeft = (b * blockPeriod) - bgScroll + 3;
                int houseW = 14 + ((Math.Abs(b) % 2) * 3);
                int houseH = Math.Clamp((int)Math.Round(h * 0.16) + (Math.Abs(b) % 3), 3, 7);
                int wallTopR = horizonR - houseH;
                int wallBotR = horizonR - 1;
                int roofPeakR = Math.Max(1, wallTopR - 2);

                // GABLED ROOF
                for (int r = roofPeakR; r < wallTopR; r++) {
                    int inset = (wallTopR - r) * 2;
                    for (int c = houseLeft + inset - 1; c <= houseLeft + houseW - inset + 1; c++) {
                        if (c >= 0 && c < w) {
                            SetSceneCell(canvas, r, c, '\u2588', houseRoof, houseRoof);
                        }
                    }
                }
                // WALL + GLOWING WARM WINDOWS
                for (int r = wallTopR; r <= wallBotR; r++) {
                    for (int c = houseLeft; c <= houseLeft + houseW; c++) {
                        if (c < 0 || c >= w) {
                            continue;
                        }
                        bool isWin = (r == wallTopR + 1 || r == wallTopR + 2) &&
                                     ((c >= houseLeft + 2 && c <= houseLeft + 4) || (c >= houseLeft + houseW - 4 && c <= houseLeft + houseW - 2));
                        if (isWin) {
                            SetSceneCell(canvas, r, c, '\u2588', warmWindow, warmWindow);
                        } else {
                            SetSceneCell(canvas, r, c, '\u2588', houseSil, houseSil);
                        }
                    }
                }
                // SUBURBAN AUTUMN TREE SILHOUETTE NEXT TO HOUSE
                int treeC = houseLeft + houseW + 7;
                if (treeC >= -4 && treeC < w + 4) {
                    DrawLineCells(canvas, treeC, wallTopR, treeC, wallBotR, '\u2588', houseSil, houseSil);
                    DrawFilledDisc(canvas, wallTopR - 1, treeC, 1.8, 3.8, '\u2593', BlendRgb(houseRoof, rimHi, 0.35), skyHor, rimHi);
                }
            }

            // SILHOUETTED CHILDREN RIDING BICYCLES RIGHTWARD ON STREET
            int bikeCount = (w >= 130) ? 3 : 2;
            int[] bikeOffsets = (bikeCount == 3)
                ? new int[] { (int)Math.Round(w * 0.24), (int)Math.Round(w * 0.50), (int)Math.Round(w * 0.74) }
                : new int[] { (int)Math.Round(w * 0.30), (int)Math.Round(w * 0.66) };

            char[] spokeChars = new char[] { '-', '/', '|', '\\' };
            int spokeTick = (int)Math.Floor(_bikeScrollOffset * 1.4);

            int minGroundR = Math.Min(h - 1, sidewalkBotR + 1);
            int maxGroundR = Math.Max(minGroundR, h - 1);

            for (int bIdx = 0; bIdx < bikeCount; bIdx++) {
                int bikeCenter = bikeOffsets[bIdx] + (int)Math.Round(Math.Sin((_bikeTime * 1.8) + (bIdx * 1.6)) * 2.0);
                int groundR = Math.Clamp(streetCenterR + ((bIdx % 2 == 0) ? 1 : -1) + (h > 30 ? 2 : 0), minGroundR, maxGroundR);
                int wheelSep = (w >= 110) ? 6 : 5;
                int rearC = bikeCenter - wheelSep;
                int frontC = bikeCenter + wheelSep;
                int wheelR = groundR - 1;
                char spoke = spokeChars[(spokeTick + bIdx) & 3];

                // WHEELS (WITH SPINNING SPOKES)
                foreach (int wc in new int[] { rearC, frontC }) {
                    DrawFilledDisc(canvas, wheelR, wc, 1.25, 2.2, '\u2588', riderSil, asphalt, BlendRgb(riderSil, rimHi, 0.3));
                    if (wheelR >= 0 && wheelR < h && wc >= 0 && wc < w) {
                        SetSceneCell(canvas, wheelR, wc, spoke, rimHi, riderSil);
                    }
                }

                // TRIANGULAR BIKE FRAME + HANDLEBARS + SEAT
                int crankR = wheelR;
                int crankC = bikeCenter - 1;
                int seatR = wheelR - 2;
                int seatC = bikeCenter - 2;
                int stemTopR = wheelR - 3;
                int stemTopC = frontC - 1;
                DrawLineCells(canvas, rearC, wheelR, crankC, crankR, '\u2500', riderSil, asphalt);
                DrawLineCells(canvas, crankC, crankR, seatC, seatR, '\\', riderSil, asphalt);
                DrawLineCells(canvas, rearC, wheelR, seatC, seatR, '/', riderSil, asphalt);
                DrawLineCells(canvas, crankC, crankR, stemTopC, stemTopR + 1, '/', riderSil, asphalt);
                DrawLineCells(canvas, seatC, seatR, stemTopC, stemTopR + 1, '\u2500', rimHi, asphalt);
                DrawLineCells(canvas, frontC, wheelR, stemTopC, stemTopR, '\\', riderSil, asphalt);

                // PEDALING CHILD SILHOUETTE (PEDALING LEG + TORSO + ARMS + HELMETED HEAD + SCARF)
                double pedalSin = Math.Sin((_bikeScrollOffset * 0.9) + (bIdx * 2.1));
                int footR = crankR + ((pedalSin >= 0.0) ? 1 : 0);
                int footC = crankC + ((pedalSin >= 0.0) ? 1 : -1);
                DrawLineCells(canvas, seatC, seatR, footC, footR, '/', riderSil, asphalt);

                int shoulderR = Math.Max(2, seatR - 2);
                int shoulderC = seatC + 1;
                DrawLineCells(canvas, seatC, seatR, shoulderC, shoulderR, '/', riderSil, asphalt);
                DrawLineCells(canvas, shoulderC, shoulderR, stemTopC, stemTopR, '\\', riderSil, asphalt);

                int headR = Math.Max(1, shoulderR - 1);
                int headC = shoulderC + 1;
                int headBg = (canvas.CurrBg[(headR * w) + headC] >= 0) ? canvas.CurrBg[(headR * w) + headC] : skyHor;
                SetSceneCell(canvas, headR, headC, '\u25CF', riderSil, headBg);
                if (headC + 1 < w) {
                    SetSceneCell(canvas, headR, headC + 1, '\u2592', rimHi, headBg);
                }
                // FLUTTERING SCARF TAIL BEHIND CHILD
                int scarfFlip = ((int)Math.Floor(_bikeTime * 7.0) + bIdx) & 1;
                if (shoulderC - 2 >= 0) {
                    int sBg = (canvas.CurrBg[(shoulderR * w) + shoulderC - 1] >= 0) ? canvas.CurrBg[(shoulderR * w) + shoulderC - 1] : skyHor;
                    SetSceneCell(canvas, shoulderR, shoulderC - 1, '\u2500', rimHi, sBg);
                    SetSceneCell(canvas, shoulderR + (scarfFlip == 0 ? 0 : -1), shoulderC - 2, '\u2592', GetIndexedColor(palette, DefaultAutumnBikePalette, 12), sBg);
                }
            }

            // FALLING AUTUMN LEAVES BLOWING ACROSS AFTERNOON SKY & STREET
            for (int i = 0; i < activeLeaves; i++) {
                SeasonalParticle p = _bikeLeaves[i];
                double pxNorm = p.X - ((_bikeTime * (0.04 + (_bikeBassSmooth * 0.09))) + (Math.Sin((_bikeTime * p.Speed) + p.Phase) * 0.02));
                double pyNorm = p.Y + (_bikeTime * p.Vy * 0.06);
                double wx = pxNorm - Math.Floor(pxNorm);
                double wy = pyNorm - Math.Floor(pyNorm);
                int c = Math.Clamp((int)Math.Floor(wx * w), 0, w - 1);
                int r = Math.Clamp((int)Math.Floor(wy * h), 0, h - 1);
                int bg = (canvas.CurrBg[(r * w) + c] >= 0) ? canvas.CurrBg[(r * w) + c] : skyMid;
                int lClr = GetIndexedColor(palette, DefaultAutumnBikePalette, 12 + (p.ColorSlot % 2));
                SetSceneCell(canvas, r, c, AutumnLeafGlyphs[p.GlyphSlot], lClr, bg);
            }
        }
    }
}
