using System;
using System.Collections.Generic;

namespace PSBoombox {
    public sealed partial class NativeVisualizerRenderer {
        private struct TreeLight {
            public int Row;
            public int Col;
            public int ColorOffset;
            public double PhaseOffset;
            public double Speed;
            public int SpecBin;
        }

        private struct SnowParticle {
            public double X;
            public double Y;
            public double BaseVy;
            public double DriftPhase;
            public double DriftSpeed;
            public int Layer;
            public int GlyphIdx;
        }

        private static readonly char[] SnowGlyphs = new char[] {
            '.', '\u00B7', '*', '\u2022', '+'
        };

        private static readonly int[] DefaultChristmasPalette = new int[] {
            0x145A32, 0x1E8449, 0x2ECC71, 0x8B4513,
            0xFFD700, 0xFFF3B0, 0xFFFFFF, 0xA9DCFF,
            0xFF383C, 0xFFCC00, 0x0088FF, 0x00C0E8, 0xFF2D55, 0xFFF8E7
        };

        private int _xmasW;
        private int _xmasH;
        private int _xmasCenterCol;
        private int _xmasStarRow;
        private int _xmasTreeTopRow;
        private int _xmasTreeBottomRow;
        private int _xmasTrunkBottomRow;
        private int _xmasMaxHalfWidth;
        private int[] _xmasTreeHalfWidths = Array.Empty<int>();
        private TreeLight[] _xmasLights = Array.Empty<TreeLight>();
        private readonly SnowParticle[] _snowParticles = new SnowParticle[220];
        private double _snowDensitySmooth;
        private double _windGustSmooth;
        private double _xmasTime;
        private bool _snowInitDone;

        public int LastActiveSnowCount { get; private set; }
        public double LastWindVelocity { get; private set; }
        public double LastCabinLampIntensity { get; private set; }
        public double LastFireIntensity { get; private set; }
        public double LastRudolphNoseGlow { get; private set; }
        public double LastSleighX { get; private set; }

        private struct SceneStar {
            public int Row;
            public int Col;
            public double Phase;
            public double Speed;
        }

        private struct SmokeWisp {
            public double X;
            public double Y;
            public double Phase;
            public double RiseSpeed;
        }

        private struct FireSpark {
            public double X;
            public double Y;
            public double Vx;
            public double Vy;
            public double Phase;
            public double Life;
        }

        private struct StardustParticle {
            public double X;
            public double Y;
            public double Vx;
            public double Vy;
            public double Life;
            public int ColorChoice;
        }

        private static readonly int[] DefaultCabinPalette = new int[] {
            0x071022, 0x11223E, 0xFFFBE6, 0xD8D4B8, 0x46638A, 0xE8F4FF, 0x0D2B22,
            0x194D3B, 0xE6F2FA, 0x8CB2CF, 0x6E3F24, 0x3E2415, 0xFFE27A, 0xFF9F38
        };

        private static readonly int[] DefaultFireplacePalette = new int[] {
            0x3B3736, 0x5A5350, 0x7C746E, 0x6B3E26, 0x8E5636, 0x140C0A, 0x4E2A17,
            0x9E1B14, 0xE03616, 0xFF7B19, 0xFFD038, 0xFFF7D6, 0x1F7A3E, 0xD62839
        };

        private static readonly int[] DefaultRudolphPalette = new int[] {
            0x5E3C23, 0x8C5E3C, 0x6B3E20, 0x9A5B32, 0xCFA074, 0xF6E6D2, 0x120D0A,
            0xFF1E2D, 0xFFD6DC, 0xFF4D6A, 0xA8182E, 0xFFFFFF, 0x228B4E
        };

        private static readonly int[] DefaultSleighPalette = new int[] {
            0x060D21, 0x0F1E42, 0x1F3A68, 0xFFFCE8, 0xB8CDE6, 0x05070D,
            0x2D466E, 0xF0F7FF, 0xFFD859, 0x7DD3FC, 0xFF2A3B, 0x10253A
        };

        // WINTER CABIN CACHE
        private int _cabinW;
        private int _cabinH;
        private double _cabinTime;
        private double _cabinLampSmooth;
        private double _cabinSnowSmooth;
        private double _cabinWindSmooth;
        private int[] _cabinHillY = Array.Empty<int>();
        private readonly SceneStar[] _cabinStars = new SceneStar[70];
        private readonly SnowParticle[] _cabinSnow = new SnowParticle[120];
        private readonly SmokeWisp[] _cabinSmoke = new SmokeWisp[16];
        private bool _cabinInitDone;

        // FIREPLACE CACHE
        private int _fireW;
        private int _fireH;
        private double _fireTime;
        private double _fireBassSmooth;
        private double _fireTrebleSmooth;
        private readonly FireSpark[] _fireSparks = new FireSpark[80];
        private uint _fireRandState = 0x9E3779B9u;
        private bool _fireInitDone;

        // RUDOLPH CACHE
        private int _rudolphW;
        private int _rudolphH;
        private double _rudolphTime;
        private double _rudolphGlowSmooth;
        private double _rudolphTrebleSmooth;
        private readonly SceneStar[] _rudolphStars = new SceneStar[48];
        private readonly SnowParticle[] _rudolphSnow = new SnowParticle[80];
        private bool _rudolphInitDone;

        // SANTA'S SLEIGH CACHE
        private int _sleighW;
        private int _sleighH;
        private double _sleighTime;
        private double _sleighProgress;
        private double _sleighScroll;
        private double _sleighBassSmooth;
        private double _sleighTrebleSmooth;
        private readonly SceneStar[] _sleighStars = new SceneStar[75];
        private readonly StardustParticle[] _sleighTrail = new StardustParticle[90];
        private uint _sleighRandState = 0x12345679u;
        private int _sleighTrailNext;
        private bool _sleighInitDone;


        partial void ResetHolidayState() {
            _xmasTime = 0.0;
            _snowDensitySmooth = 0.0;
            _windGustSmooth = 0.0;
            _snowInitDone = false;
            LastActiveSnowCount = 0;
            LastWindVelocity = 0.0;

            _cabinTime = 0.0;
            _cabinLampSmooth = 0.0;
            _cabinSnowSmooth = 0.0;
            _cabinWindSmooth = 0.0;
            _cabinInitDone = false;
            LastCabinLampIntensity = 0.0;

            _fireTime = 0.0;
            _fireBassSmooth = 0.0;
            _fireTrebleSmooth = 0.0;
            _fireInitDone = false;
            LastFireIntensity = 0.0;

            _rudolphTime = 0.0;
            _rudolphGlowSmooth = 0.0;
            _rudolphTrebleSmooth = 0.0;
            _rudolphInitDone = false;
            LastRudolphNoseGlow = 0.0;

            _sleighTime = 0.0;
            _sleighProgress = 0.12;
            _sleighScroll = 0.0;
            _sleighBassSmooth = 0.0;
            _sleighTrebleSmooth = 0.0;
            _sleighTrailNext = 0;
            _sleighInitDone = false;
            LastSleighX = 0.0;
        }

        private static void SetHolidayCell(NativeVisualizerCanvas canvas, int row, int col, char glyph, int fgRgb, int bgRgb) {
            if (UseAsciiFallback) {
                switch (glyph) {
                    case '\u2588': glyph = (fgRgb == bgRgb) ? ' ' : '#'; break;
                    case '\u2593': glyph = '@'; break;
                    case '\u2592': glyph = '='; break;
                    case '\u2591': glyph = ':'; break;
                    case '\u2584': glyph = '_'; break;
                    case '\u2500': glyph = '-'; break;
                    case '\u2502': glyph = '|'; break;
                    case '\u2605': glyph = '*'; break;
                    case '\u2726': glyph = '+'; break;
                    case '\u2736': glyph = '*'; break;
                    case '\u25CF': glyph = 'o'; break;
                    case '\u2022': glyph = '*'; break;
                    case '\u00B7': glyph = '.'; break;
                    default:
                        if (glyph > '\u007F') {
                            glyph = '*';
                        }
                        break;
                }
            }
            canvas.SetCell(row, col, glyph, fgRgb, bgRgb);
        }

        private static int GetChristmasColor(int[] palette, int index) {
            if (palette != null && index >= 0 && index < palette.Length && palette[index] >= 0) {
                return palette[index];
            }
            if (index >= 0 && index < DefaultChristmasPalette.Length) {
                return DefaultChristmasPalette[index];
            }
            return 0xFFFFFF;
        }

        private static uint NextXmasRand(ref uint state) {
            state = (state * 1664525u) + 1013904223u;
            return state;
        }

        private void EnsureChristmasGeometry(int w, int h) {
            if (_xmasW == w && _xmasH == h && _snowInitDone) {
                return;
            }

            _xmasW = w;
            _xmasH = h;
            _xmasCenterCol = w / 2;
            _xmasStarRow = Math.Max(1, (int)Math.Round(h * 0.10));
            _xmasTreeTopRow = _xmasStarRow + 1;
            _xmasTrunkBottomRow = Math.Max(_xmasTreeTopRow + 4, h - 2);
            int trunkHeight = Math.Clamp(h / 10, 2, 4);
            _xmasTreeBottomRow = Math.Max(_xmasTreeTopRow + 3, _xmasTrunkBottomRow - trunkHeight);

            int treeRows = (_xmasTreeBottomRow - _xmasTreeTopRow) + 1;
            _xmasTreeHalfWidths = new int[treeRows];
            int maxHalfCap = Math.Max(4, Math.Min((w / 2) - 4, (int)(treeRows * 0.95)));
            int tierCount = (treeRows < 24) ? 4 : 5;
            double rowsPerTier = (double)treeRows / tierCount;
            int maxHalfWidth = 0;

            for (int r = 0; r < treeRows; r++) {
                int tier = Math.Min(tierCount - 1, (int)(r / rowsPerTier));
                double tierStartRow = tier * rowsPerTier;
                double localProgress = (rowsPerTier > 0.0) ? ((r - tierStartRow) / rowsPerTier) : 0.0;
                int tierBase = Math.Max(0, (int)Math.Round(((double)tier / tierCount) * (maxHalfCap * 0.62)));
                int tierSpan = Math.Max(2, (int)Math.Round((maxHalfCap * (0.38 + (tier * 0.05)))));
                int hw = (r == 0) ? 0 : Math.Clamp(tierBase + (int)Math.Round(localProgress * tierSpan), 1, maxHalfCap);
                _xmasTreeHalfWidths[r] = hw;
                if (hw > maxHalfWidth) {
                    maxHalfWidth = hw;
                }
            }

            _xmasMaxHalfWidth = maxHalfWidth;

            List<TreeLight> lights = new List<TreeLight>();
            uint lightSeed = 0x7E3E1234u;
            int colorIdx = 0;
            for (int r = _xmasTreeTopRow + 1; r <= _xmasTreeBottomRow; r++) {
                int treeIdx = r - _xmasTreeTopRow;
                if ((treeIdx % 2) != 1) {
                    continue;
                }
                int hw = _xmasTreeHalfWidths[treeIdx];
                if (hw < 2) {
                    continue;
                }
                int step = (hw >= 10) ? 4 : 3;
                int rowOffset = ((treeIdx / 2) % 2 == 0) ? 0 : 2;
                int minC = Math.Max(1, _xmasCenterCol - (hw - 1));
                int maxC = Math.Min(w - 2, _xmasCenterCol + (hw - 1));
                for (int c = minC + rowOffset; c <= maxC; c += step) {
                    uint rnd = NextXmasRand(ref lightSeed);
                    lights.Add(new TreeLight {
                        Row = r,
                        Col = c,
                        ColorOffset = (colorIdx++) % 6,
                        PhaseOffset = ((rnd & 0xFFFFu) / 65535.0) * (Math.PI * 2.0),
                        Speed = 2.4 + (((rnd >> 16) & 0xFFu) / 255.0) * 3.6,
                        SpecBin = (int)((rnd >> 24) & 0x1Fu)
                    });
                }
            }
            _xmasLights = lights.ToArray();

            uint snowSeed = 0x51A7C0DEu;
            for (int i = 0; i < _snowParticles.Length; i++) {
                uint r1 = NextXmasRand(ref snowSeed);
                uint r2 = NextXmasRand(ref snowSeed);
                uint r3 = NextXmasRand(ref snowSeed);
                double xNorm = (r1 & 0xFFFFu) / 65536.0;
                double yNorm = ((r1 >> 16) & 0xFFFFu) / 65536.0;
                double vyNorm = (r2 & 0xFFFFu) / 65535.0;
                double dpNorm = ((r2 >> 16) & 0xFFFFu) / 65535.0;
                double dsNorm = (r3 & 0xFFu) / 255.0;
                int layer = (((r3 >> 8) & 0xFFu) < 90u) ? 1 : 0;
                int glyphIdx = (int)((r3 >> 16) % (uint)SnowGlyphs.Length);

                _snowParticles[i] = new SnowParticle {
                    X = xNorm * Math.Max(1, w),
                    Y = yNorm * Math.Max(1, h),
                    BaseVy = 3.0 + (vyNorm * 5.5),
                    DriftPhase = dpNorm * (Math.PI * 2.0),
                    DriftSpeed = 1.4 + (dsNorm * 2.2),
                    Layer = layer,
                    GlyphIdx = glyphIdx
                };
            }

            _snowInitDone = true;
        }

        public void RenderChristmasTree(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }

            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 4 || h <= 4) {
                canvas.ClearFrame();
                return;
            }

            EnsureChristmasGeometry(w, h);

            double bass = (metrics != null && metrics.Length >= 3) ? Math.Clamp((double)metrics[2], 0.0, 1.0) : 0.0;
            double mid = (metrics != null && metrics.Length >= 4) ? Math.Clamp((double)metrics[3], 0.0, 1.0) : 0.0;
            double treble = (metrics != null && metrics.Length >= 5) ? Math.Clamp((double)metrics[4], 0.0, 1.0) : 0.0;
            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);

            _xmasTime += dt;

            // TREBLE CONTROLS SNOWFALL DENSITY; BASS CONTROLS WIND GUSTS
            _snowDensitySmooth += (treble - _snowDensitySmooth) * Math.Min(1.0, dt * 6.5);
            int minSnow = Math.Clamp((w * h) / 75, 16, 40);
            int maxSnow = Math.Min(_snowParticles.Length, Math.Max(minSnow + 40, (w * h) / 14));
            int activeSnowCount = Math.Clamp((int)Math.Round(minSnow + (_snowDensitySmooth * (maxSnow - minSnow))), minSnow, _snowParticles.Length);
            LastActiveSnowCount = activeSnowCount;

            _windGustSmooth += (bass - _windGustSmooth) * Math.Min(1.0, dt * 8.0);
            double windVel = (1.2 * Math.Sin(_xmasTime * 0.6)) + (_windGustSmooth * 26.0 * (0.65 + (0.35 * Math.Sin(_xmasTime * 1.1))));
            LastWindVelocity = windVel;

            for (int i = 0; i < activeSnowCount; i++) {
                SnowParticle p = _snowParticles[i];
                double layerScale = (p.Layer == 1) ? 1.25 : 0.78;
                double sway = Math.Sin((_xmasTime * p.DriftSpeed) + p.DriftPhase) * (1.4 + (_windGustSmooth * 3.0));
                p.X += ((windVel * layerScale) + sway) * dt;
                p.Y += (p.BaseVy * (1.0 + (_snowDensitySmooth * 0.65) + (_windGustSmooth * 0.35)) * layerScale) * dt;

                while (p.X < 0.0) {
                    p.X += w;
                }
                while (p.X >= w) {
                    p.X -= w;
                }
                if (p.Y >= h) {
                    p.Y -= h;
                    if (p.Y >= h) {
                        p.Y = p.Y % h;
                    }
                }
                if (p.Y < 0.0) {
                    p.Y += h;
                }
                _snowParticles[i] = p;
            }

            int darkFoliage = GetChristmasColor(palette, 0);
            int midFoliage = GetChristmasColor(palette, 1);
            int brightFoliage = GetChristmasColor(palette, 2);
            int trunkWood = GetChristmasColor(palette, 3);
            int starGold = GetChristmasColor(palette, 4);
            int starHighlight = GetChristmasColor(palette, 5);
            int snowPrimary = GetChristmasColor(palette, 6);
            int snowSecondary = GetChristmasColor(palette, 7);

            canvas.ClearFrame();

            // 1. BACKGROUND SNOW PARTICLES
            for (int i = 0; i < activeSnowCount; i++) {
                SnowParticle p = _snowParticles[i];
                if (p.Layer != 0) {
                    continue;
                }
                int sr = (int)p.Y;
                int sc = (int)p.X;
                if (sr >= 0 && sr < h && sc >= 0 && sc < w) {
                    char sg = SnowGlyphs[p.GlyphIdx];
                    int sClr = ((i & 1) == 0) ? snowSecondary : snowPrimary;
                    SetHolidayCell(canvas, sr, sc, sg, sClr, -1);
                }
            }

            // 2. SNOWY GROUND DRIFT AT BOTTOM
            int groundRow = h - 1;
            int driftSpread = Math.Max(4, _xmasMaxHalfWidth + 4);
            int driftLeft = Math.Max(0, _xmasCenterCol - driftSpread);
            int driftRight = Math.Min(w - 1, _xmasCenterCol + driftSpread);
            for (int c = 0; c < w; c++) {
                if (c >= driftLeft && c <= driftRight) {
                    char groundChar = ((c & 1) == 0) ? '\u2584' : '\u00B7';
                    int gClr = ((c % 3) == 0) ? snowPrimary : snowSecondary;
                    SetHolidayCell(canvas, groundRow, c, groundChar, gClr, -1);
                } else if ((c % 5) == 0) {
                    SetHolidayCell(canvas, groundRow, c, '\u00B7', snowSecondary, -1);
                }
            }

            // 3. TREE TRUNK
            int trunkHalf = Math.Max(1, Math.Max(3, (_xmasMaxHalfWidth / 4) | 1) / 2);
            for (int r = _xmasTreeBottomRow + 1; r <= _xmasTrunkBottomRow; r++) {
                if (r < 0 || r >= h) {
                    continue;
                }
                for (int c = _xmasCenterCol - trunkHalf; c <= _xmasCenterCol + trunkHalf; c++) {
                    if (c >= 0 && c < w) {
                        char tCh = (c == _xmasCenterCol) ? '\u2588' : '\u2593';
                        SetHolidayCell(canvas, r, c, tCh, trunkWood, -1);
                    }
                }
            }

            // 4. LAYERED EVERGREEN FOLIAGE
            for (int r = _xmasTreeTopRow; r <= _xmasTreeBottomRow; r++) {
                if (r < 0 || r >= h) {
                    continue;
                }
                int treeIdx = r - _xmasTreeTopRow;
                int hw = _xmasTreeHalfWidths[treeIdx];
                if (hw == 0) {
                    if (_xmasCenterCol >= 0 && _xmasCenterCol < w) {
                        SetHolidayCell(canvas, r, _xmasCenterCol, '^', brightFoliage, -1);
                    }
                    continue;
                }

                int leftCol = _xmasCenterCol - hw;
                int rightCol = _xmasCenterCol + hw;
                for (int c = leftCol; c <= rightCol; c++) {
                    if (c < 0 || c >= w) {
                        continue;
                    }
                    int dx = Math.Abs(c - _xmasCenterCol);
                    char needle;
                    int clr;
                    if (c == leftCol) {
                        needle = '/';
                        clr = brightFoliage;
                    } else if (c == rightCol) {
                        needle = '\\';
                        clr = brightFoliage;
                    } else {
                        int pat = (r * 7 + c * 3) & 3;
                        needle = (pat == 0) ? '\u2593' : ((pat == 1) ? '\u2592' : ((c < _xmasCenterCol) ? '/' : '\\'));
                        if (dx >= Math.Max(1, hw - 2)) {
                            clr = brightFoliage;
                        } else if (dx <= Math.Max(1, hw / 3)) {
                            clr = darkFoliage;
                        } else {
                            clr = midFoliage;
                        }
                    }
                    SetHolidayCell(canvas, r, c, needle, clr, -1);
                }
            }

            // 5. TWINKLING COLORED ORNAMENT LIGHTS
            int specLen = (spectrum != null) ? spectrum.Length : 0;
            for (int i = 0; i < _xmasLights.Length; i++) {
                TreeLight light = _xmasLights[i];
                if (light.Row < 0 || light.Row >= h || light.Col < 0 || light.Col >= w) {
                    continue;
                }
                double twinkle = 0.5 + (0.5 * Math.Sin((_xmasTime * light.Speed) + light.PhaseOffset));
                double specVal = 0.0;
                if (specLen > 0) {
                    int bIdx = Math.Clamp(light.SpecBin, 0, specLen - 1);
                    specVal = Math.Clamp((double)spectrum[bIdx], 0.0, 1.0);
                }
                double intensity = (twinkle * 0.55) + (specVal * 0.45) + (mid * 0.25);
                if (intensity < 0.22) {
                    continue;
                }

                int lightClr = GetChristmasColor(palette, 8 + light.ColorOffset);
                char lightGlyph;
                if (intensity >= 0.72) {
                    lightGlyph = ((i & 1) == 0) ? '\u2726' : '\u25CF';
                } else if (intensity >= 0.42) {
                    lightGlyph = ((i & 1) == 0) ? '\u25CF' : '*';
                } else {
                    lightGlyph = '\u00B7';
                }
                SetHolidayCell(canvas, light.Row, light.Col, lightGlyph, lightClr, -1);
            }

            // 6. TWINKLING GOLD STAR TOPPER
            if (_xmasStarRow >= 0 && _xmasStarRow < h && _xmasCenterCol >= 0 && _xmasCenterCol < w) {
                double starPulse = (0.5 + (0.5 * Math.Sin(_xmasTime * 5.2))) + (bass * 0.45) + (treble * 0.25);
                char starGlyph = (starPulse >= 0.85) ? '\u2605' : ((starPulse >= 0.45) ? '\u2726' : '\u2736');
                int starClr = (starPulse >= 0.90) ? starHighlight : starGold;
                SetHolidayCell(canvas, _xmasStarRow, _xmasCenterCol, starGlyph, starClr, -1);

                if (starPulse >= 0.55) {
                    int rayClr = (starPulse >= 0.95) ? starHighlight : starGold;
                    if (_xmasCenterCol - 1 >= 0) {
                        SetHolidayCell(canvas, _xmasStarRow, _xmasCenterCol - 1, '\u00B7', rayClr, -1);
                    }
                    if (_xmasCenterCol + 1 < w) {
                        SetHolidayCell(canvas, _xmasStarRow, _xmasCenterCol + 1, '\u00B7', rayClr, -1);
                    }
                    if (_xmasStarRow - 1 >= 0) {
                        SetHolidayCell(canvas, _xmasStarRow - 1, _xmasCenterCol, '\u00B7', rayClr, -1);
                    }
                }
            }

            // 7. FOREGROUND SNOW PARTICLES
            for (int i = 0; i < activeSnowCount; i++) {
                SnowParticle p = _snowParticles[i];
                if (p.Layer != 1) {
                    continue;
                }
                int sr = (int)p.Y;
                int sc = (int)p.X;
                if (sr == _xmasStarRow && sc == _xmasCenterCol) {
                    continue;
                }
                if (sr >= 0 && sr < h && sc >= 0 && sc < w) {
                    char sg = SnowGlyphs[p.GlyphIdx];
                    SetHolidayCell(canvas, sr, sc, sg, snowPrimary, -1);
                }
            }
        }

        private static int GetIndexedColor(int[] palette, int[] fallback, int index) {
            if (palette != null && index >= 0 && index < palette.Length && palette[index] >= 0) {
                return palette[index];
            }
            if (fallback != null && index >= 0 && index < fallback.Length) {
                return fallback[index];
            }
            return 0xFFFFFF;
        }

        private static int BlendRgb(int c1, int c2, double t) {
            double clamped = Math.Clamp(t, 0.0, 1.0);
            int r1 = (c1 >> 16) & 0xFF;
            int g1 = (c1 >> 8) & 0xFF;
            int b1 = c1 & 0xFF;
            int r2 = (c2 >> 16) & 0xFF;
            int g2 = (c2 >> 8) & 0xFF;
            int b2 = c2 & 0xFF;
            int r = (int)Math.Round(r1 + ((r2 - r1) * clamped));
            int g = (int)Math.Round(g1 + ((g2 - g1) * clamped));
            int b = (int)Math.Round(b1 + ((b2 - b1) * clamped));
            return (Math.Clamp(r, 0, 255) << 16) | (Math.Clamp(g, 0, 255) << 8) | Math.Clamp(b, 0, 255);
        }

        private void EnsureCabinGeometry(int w, int h) {
            if (_cabinW == w && _cabinH == h && _cabinInitDone) {
                return;
            }

            _cabinW = w;
            _cabinH = h;
            _cabinHillY = new int[w];
            int baseHill = Math.Max(6, (int)Math.Round(h * 0.62));
            for (int c = 0; c < w; c++) {
                double nx = (double)c / Math.Max(1, w);
                double wave = Math.Sin(nx * Math.PI * 2.2) * Math.Max(1.0, h * 0.06) + Math.Cos(nx * Math.PI * 5.0) * 0.75;
                _cabinHillY[c] = Math.Clamp((int)Math.Round(baseHill + wave), 4, h - 3);
            }

            uint seed = 0xCAB10123u;
            int skyH = Math.Max(4, baseHill - 2);
            for (int i = 0; i < _cabinStars.Length; i++) {
                uint r1 = NextXmasRand(ref seed);
                uint r2 = NextXmasRand(ref seed);
                _cabinStars[i] = new SceneStar {
                    Row = (int)(r1 % (uint)skyH),
                    Col = (int)((r1 >> 12) % (uint)Math.Max(1, w)),
                    Phase = ((r2 & 0xFFFFu) / 65535.0) * (Math.PI * 2.0),
                    Speed = 1.8 + (((r2 >> 16) & 0xFFu) / 255.0) * 3.0
                };
            }

            for (int i = 0; i < _cabinSnow.Length; i++) {
                uint r1 = NextXmasRand(ref seed);
                uint r2 = NextXmasRand(ref seed);
                uint r3 = NextXmasRand(ref seed);
                _cabinSnow[i] = new SnowParticle {
                    X = ((r1 & 0xFFFFu) / 65536.0) * Math.Max(1, w),
                    Y = (((r1 >> 16) & 0xFFFFu) / 65536.0) * Math.Max(1, h),
                    BaseVy = 2.0 + (((r2 & 0xFFFFu) / 65535.0) * 3.5),
                    DriftPhase = (((r2 >> 16) & 0xFFFFu) / 65535.0) * (Math.PI * 2.0),
                    DriftSpeed = 1.2 + (((r3 & 0xFFu) / 255.0) * 1.6),
                    Layer = (((r3 >> 8) & 0xFFu) < 90u) ? 1 : 0,
                    GlyphIdx = (int)((r3 >> 16) % (uint)SnowGlyphs.Length)
                };
            }

            for (int i = 0; i < _cabinSmoke.Length; i++) {
                double frac = (double)i / _cabinSmoke.Length;
                _cabinSmoke[i] = new SmokeWisp {
                    X = 0.0,
                    Y = frac,
                    Phase = frac * Math.PI * 2.0,
                    RiseSpeed = 0.18 + ((i % 3) * 0.04)
                };
            }

            _cabinInitDone = true;
        }

        public void RenderWinterCabin(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }
            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 8 || h <= 6) {
                canvas.ClearFrame();
                return;
            }

            EnsureCabinGeometry(w, h);

            double bass = (metrics != null && metrics.Length >= 3) ? Math.Clamp((double)metrics[2], 0.0, 1.0) : 0.0;
            double mid = (metrics != null && metrics.Length >= 4) ? Math.Clamp((double)metrics[3], 0.0, 1.0) : 0.0;
            double treble = (metrics != null && metrics.Length >= 5) ? Math.Clamp((double)metrics[4], 0.0, 1.0) : 0.0;
            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);

            _cabinTime += dt;
            _cabinLampSmooth += (mid - _cabinLampSmooth) * Math.Min(1.0, dt * 8.0);
            _cabinSnowSmooth += (treble - _cabinSnowSmooth) * Math.Min(1.0, dt * 6.0);
            _cabinWindSmooth += (bass - _cabinWindSmooth) * Math.Min(1.0, dt * 7.0);

            double lampIntensity = Math.Clamp(0.28 + (_cabinLampSmooth * 0.66) + (0.06 * Math.Sin(_cabinTime * 8.7)), 0.0, 1.0);
            LastCabinLampIntensity = lampIntensity;

            int skyDeep = GetIndexedColor(palette, DefaultCabinPalette, 0);
            int skyHorizon = GetIndexedColor(palette, DefaultCabinPalette, 1);
            int moonCore = GetIndexedColor(palette, DefaultCabinPalette, 2);
            int moonCrater = GetIndexedColor(palette, DefaultCabinPalette, 3);
            int moonHalo = GetIndexedColor(palette, DefaultCabinPalette, 4);
            int starClr = GetIndexedColor(palette, DefaultCabinPalette, 5);
            int forestDark = GetIndexedColor(palette, DefaultCabinPalette, 6);
            int forestMid = GetIndexedColor(palette, DefaultCabinPalette, 7);
            int snowPrimary = GetIndexedColor(palette, DefaultCabinPalette, 8);
            int snowShadow = GetIndexedColor(palette, DefaultCabinPalette, 9);
            int cabinTimber = GetIndexedColor(palette, DefaultCabinPalette, 10);
            int cabinTrim = GetIndexedColor(palette, DefaultCabinPalette, 11);
            int lampCore = BlendRgb(GetIndexedColor(palette, DefaultCabinPalette, 13), GetIndexedColor(palette, DefaultCabinPalette, 12), lampIntensity);
            int lampSpill = GetIndexedColor(palette, DefaultCabinPalette, 13);

            canvas.ClearFrame();

            // 1. NIGHT SKY GRADIENT & DISTANT SNOW TERRAIN BACKGROUND
            int skyBottom = Math.Max(4, (int)Math.Round(h * 0.62));
            for (int r = 0; r < h; r++) {
                double grad = Math.Clamp((double)r / Math.Max(1, skyBottom), 0.0, 1.0);
                int skyBg = BlendRgb(skyDeep, skyHorizon, grad);
                for (int c = 0; c < w; c++) {
                    if (r < _cabinHillY[c]) {
                        SetHolidayCell(canvas, r, c, ' ', skyBg, skyBg);
                    } else {
                        int depth = r - _cabinHillY[c];
                        int groundFg = (depth <= 1) ? snowPrimary : (((r + c) % 5 == 0) ? snowShadow : BlendRgb(snowPrimary, snowShadow, 0.35));
                        char snowTex = (depth == 0) ? '\u2584' : (((r * 11 + c * 7) % 19 == 0) ? '\u00B7' : '\u2588');
                        int groundBg = BlendRgb(skyHorizon, snowShadow, 0.65);
                        SetHolidayCell(canvas, r, c, snowTex, groundFg, groundBg);
                    }
                }
            }

            // 2. TWINKLING STARS IN NIGHT SKY
            for (int i = 0; i < _cabinStars.Length; i++) {
                SceneStar s = _cabinStars[i];
                if (s.Row < 0 || s.Row >= h || s.Col < 0 || s.Col >= w || s.Row >= _cabinHillY[s.Col]) {
                    continue;
                }
                double tw = 0.5 + (0.5 * Math.Sin((_cabinTime * s.Speed) + s.Phase)) + (_cabinSnowSmooth * 0.35);
                if (tw < 0.28) {
                    continue;
                }
                char glyph = (tw >= 0.90) ? '\u2726' : ((tw >= 0.60) ? '*' : '\u00B7');
                int sBg = BlendRgb(skyDeep, skyHorizon, Math.Clamp((double)s.Row / Math.Max(1, skyBottom), 0.0, 1.0));
                SetHolidayCell(canvas, s.Row, s.Col, glyph, (tw >= 0.78) ? starClr : BlendRgb(starClr, skyHorizon, 0.40), sBg);
            }

            // 3. FULL MOON WITH HALO & SUBTLE CRATERS (UPPER RIGHT)
            int moonCx = (int)Math.Round(w * 0.77);
            int moonCy = Math.Max(3, (int)Math.Round(h * 0.22));
            double moonRadius = Math.Clamp(h * 0.14, 2.2, 5.2);
            double haloRadius = moonRadius + 1.6 + (_cabinWindSmooth * 1.4);
            for (int r = Math.Max(0, moonCy - (int)Math.Ceiling(haloRadius)); r <= Math.Min(h - 1, moonCy + (int)Math.Ceiling(haloRadius)); r++) {
                double dy = (r - moonCy) * 2.0;
                for (int c = Math.Max(0, moonCx - (int)Math.Ceiling(haloRadius * 1.2)); c <= Math.Min(w - 1, moonCx + (int)Math.Ceiling(haloRadius * 1.2)); c++) {
                    if (r >= _cabinHillY[c]) {
                        continue;
                    }
                    double dx = c - moonCx;
                    double dist = Math.Sqrt((dx * dx) + (dy * dy)) * 0.5;
                    int sBg = BlendRgb(skyDeep, skyHorizon, Math.Clamp((double)r / Math.Max(1, skyBottom), 0.0, 1.0));
                    if (dist <= moonRadius) {
                        bool isCrater = (((c - moonCx) == -1 && (r - moonCy) == -1) || ((c - moonCx) == 2 && (r - moonCy) == 0));
                        SetHolidayCell(canvas, r, c, isCrater ? '\u2593' : '\u2588', isCrater ? moonCrater : moonCore, sBg);
                    } else if (dist <= haloRadius) {
                        double fade = 1.0 - ((dist - moonRadius) / Math.Max(0.5, haloRadius - moonRadius));
                        int haloTint = BlendRgb(sBg, moonHalo, fade * 0.75);
                        SetHolidayCell(canvas, r, c, fade > 0.5 ? '\u2592' : '\u2591', haloTint, sBg);
                    }
                }
            }

            // 4. DISTANT WOODS (SCATTERED EVERGREENS ON HORIZON FLANKS)
            int cabinCenter = (int)Math.Round(w * 0.36);
            int cabinHalfW = Math.Clamp(w / 14, 4, 9);
            for (int tc = 3; tc < w - 3; tc += Math.Max(4, w / 22)) {
                if (Math.Abs(tc - cabinCenter) <= (cabinHalfW + 4)) {
                    continue;
                }
                int baseR = _cabinHillY[tc];
                int treeH = Math.Clamp(3 + ((tc * 3) % 5), 3, Math.Max(4, h / 5));
                for (int tr = 0; tr < treeH; tr++) {
                    int row = baseR - treeH + tr;
                    if (row < 1 || row >= h) {
                        continue;
                    }
                    int hw = Math.Max(0, (tr * 2) / 3);
                    for (int dc = -hw; dc <= hw; dc++) {
                        int col = tc + dc;
                        if (col < 0 || col >= w) {
                            continue;
                        }
                        char ch = (tr == 0) ? '^' : ((dc == -hw) ? '/' : ((dc == hw) ? '\\' : '\u2593'));
                        int tClr = ((tr + tc) % 3 == 0) ? forestMid : forestDark;
                        int bg = (row < _cabinHillY[col]) ? BlendRgb(skyDeep, skyHorizon, Math.Clamp((double)row / Math.Max(1, skyBottom), 0.0, 1.0)) : snowShadow;
                        SetHolidayCell(canvas, row, col, ch, tClr, bg);
                    }
                }
            }

            // 5. DISTANT CABIN IN THE WOODS + CHIMNEY SMOKE + WARM WINDOW LAMPLIGHT
            int cabinBaseR = Math.Min(h - 3, _cabinHillY[Math.Clamp(cabinCenter, 0, w - 1)] + 1);
            int wallH = Math.Clamp(h / 7, 3, 5);
            int roofH = Math.Clamp(h / 9, 2, 4);
            int wallTopR = cabinBaseR - wallH + 1;
            int roofTopR = Math.Max(2, wallTopR - roofH);
            int cabinLeft = Math.Max(2, cabinCenter - cabinHalfW);
            int cabinRight = Math.Min(w - 3, cabinCenter + cabinHalfW);
            int winRowTop = wallTopR + (wallH >= 4 ? 1 : 0);
            int winRowBot = Math.Min(cabinBaseR - 1, winRowTop + (wallH >= 4 ? 1 : 0));
            int winColLeft = cabinCenter;
            int winColRight = Math.Min(cabinRight - 2, cabinCenter + Math.Max(1, cabinHalfW / 2));

            // CHIMNEY & RISING SMOKE
            int chimCol = Math.Min(cabinRight - 1, cabinCenter + Math.Max(2, cabinHalfW - 2));
            int chimTopR = Math.Max(1, roofTopR);
            for (int cr = chimTopR; cr <= wallTopR; cr++) {
                int sBg = BlendRgb(skyDeep, skyHorizon, Math.Clamp((double)cr / Math.Max(1, skyBottom), 0.0, 1.0));
                SetHolidayCell(canvas, cr, chimCol, '\u2588', cabinTrim, sBg);
            }
            for (int i = 0; i < _cabinSmoke.Length; i++) {
                SmokeWisp sm = _cabinSmoke[i];
                sm.Y += sm.RiseSpeed * dt;
                if (sm.Y > 1.0) {
                    sm.Y -= 1.0;
                }
                _cabinSmoke[i] = sm;
                int sr = chimTopR - 1 - (int)Math.Round(sm.Y * Math.Max(3.0, h * 0.24));
                double windOffset = sm.Y * (1.5 + (_cabinWindSmooth * 5.0)) + Math.Sin((_cabinTime * 2.1) + sm.Phase) * 0.9;
                int sc = chimCol + (int)Math.Round(windOffset);
                if (sr >= 0 && sr < chimTopR && sc >= 0 && sc < w) {
                    int sBg = BlendRgb(skyDeep, skyHorizon, Math.Clamp((double)sr / Math.Max(1, skyBottom), 0.0, 1.0));
                    int smokeClr = BlendRgb(starClr, skyHorizon, Math.Clamp(0.25 + (sm.Y * 0.65), 0.0, 1.0));
                    SetHolidayCell(canvas, sr, sc, (sm.Y < 0.45) ? '\u2592' : '\u2591', smokeClr, sBg);
                }
            }

            // ROOF WITH SNOW CAP
            for (int r = roofTopR; r < wallTopR; r++) {
                double frac = (double)(r - roofTopR) / Math.Max(1, wallTopR - roofTopR);
                int rHalf = Math.Max(1, (int)Math.Round((cabinHalfW + 1) * (0.25 + (frac * 0.85))));
                int rl = Math.Max(1, cabinCenter - rHalf);
                int rr = Math.Min(w - 2, cabinCenter + rHalf);
                for (int c = rl; c <= rr; c++) {
                    char rCh = (c == rl) ? '/' : ((c == rr) ? '\\' : '\u2588');
                    int rClr = (r == roofTopR || r == roofTopR + 1 || c == rl || c == rr) ? snowPrimary : cabinTrim;
                    SetHolidayCell(canvas, r, c, rCh, rClr, cabinTrim);
                }
            }

            // CABIN TIMBER WALLS, DOOR & GLOWING LAMPLIGHT WINDOW
            int doorCol = Math.Max(cabinLeft + 1, cabinCenter - Math.Max(2, cabinHalfW / 2));
            for (int r = wallTopR; r <= cabinBaseR; r++) {
                for (int c = cabinLeft; c <= cabinRight; c++) {
                    if (r >= winRowTop && r <= winRowBot && c >= winColLeft && c <= winColRight) {
                        bool mullion = (winColRight - winColLeft >= 2) && (c == (winColLeft + winColRight) / 2);
                        SetHolidayCell(canvas, r, c, mullion ? '\u2502' : '\u2588', mullion ? cabinTrim : lampCore, lampSpill);
                    } else if (c == doorCol && r >= wallTopR + 1) {
                        SetHolidayCell(canvas, r, c, '\u2593', cabinTrim, cabinTrim);
                    } else {
                        SetHolidayCell(canvas, r, c, ((r & 1) == 0) ? '\u2588' : '\u2593', cabinTimber, cabinTrim);
                    }
                }
            }

            // WARM LAMPLIGHT SPILL RADIATING ONTO THE SNOW OUTSIDE THE WINDOW
            int spillRadiusCols = Math.Max(3, (int)Math.Round(3.0 + (lampIntensity * 5.0)));
            int spillRows = Math.Max(2, (int)Math.Round(2.0 + (lampIntensity * 3.0)));
            int spillOriginC = (winColLeft + winColRight) / 2;
            for (int r = cabinBaseR + 1; r <= Math.Min(h - 1, cabinBaseR + spillRows); r++) {
                int dy = r - cabinBaseR;
                for (int c = Math.Max(0, spillOriginC - spillRadiusCols); c <= Math.Min(w - 1, spillOriginC + spillRadiusCols + 2); c++) {
                    double dx = (c - spillOriginC - (dy * 0.45));
                    double norm = Math.Sqrt((dx * dx) / (spillRadiusCols * spillRadiusCols) + (dy * dy) / (double)(spillRows * spillRows));
                    if (norm <= 1.0) {
                        double strength = (1.0 - norm) * (0.45 + (lampIntensity * 0.55));
                        int warmGround = BlendRgb(snowPrimary, lampSpill, Math.Clamp(strength, 0.0, 0.85));
                        int warmBg = BlendRgb(snowShadow, lampCore, Math.Clamp(strength * 0.75, 0.0, 0.80));
                        SetHolidayCell(canvas, r, c, (strength > 0.55) ? '\u2592' : '\u2591', warmGround, warmBg);
                    }
                }
            }

            // 6. GENTLE DRIFTING SNOW (TREBLE DENSITY + BASS SWAY)
            int minCabinSnow = Math.Clamp((w * h) / 110, 12, 24);
            int maxCabinSnow = Math.Min(_cabinSnow.Length, Math.Max(minCabinSnow + 24, (w * h) / 26));
            int activeCabinSnow = Math.Clamp((int)Math.Round(minCabinSnow + (_cabinSnowSmooth * (maxCabinSnow - minCabinSnow))), minCabinSnow, _cabinSnow.Length);
            double cabinWind = (0.8 * Math.Sin(_cabinTime * 0.5)) + (_cabinWindSmooth * 12.0);
            for (int i = 0; i < activeCabinSnow; i++) {
                SnowParticle p = _cabinSnow[i];
                double sway = Math.Sin((_cabinTime * p.DriftSpeed) + p.DriftPhase) * (0.9 + (_cabinWindSmooth * 2.0));
                p.X += (cabinWind + sway) * dt;
                p.Y += p.BaseVy * (1.0 + (_cabinSnowSmooth * 0.5)) * dt;
                while (p.X < 0.0) p.X += w;
                while (p.X >= w) p.X -= w;
                if (p.Y >= h) p.Y %= h;
                _cabinSnow[i] = p;

                int sr = (int)p.Y;
                int sc = (int)p.X;
                if (sr >= 0 && sr < h && sc >= 0 && sc < w) {
                    if (sr >= wallTopR && sr <= cabinBaseR && sc >= cabinLeft && sc <= cabinRight && p.Layer == 0) {
                        continue;
                    }
                    int sBg = (sr < _cabinHillY[sc]) ? BlendRgb(skyDeep, skyHorizon, Math.Clamp((double)sr / Math.Max(1, skyBottom), 0.0, 1.0)) : snowShadow;
                    SetHolidayCell(canvas, sr, sc, SnowGlyphs[p.GlyphIdx], (p.Layer == 1) ? snowPrimary : starClr, sBg);
                }
            }
        }

        private void EnsureFireplaceGeometry(int w, int h) {
            if (_fireW == w && _fireH == h && _fireInitDone) {
                return;
            }
            _fireW = w;
            _fireH = h;
            uint seed = 0xF1AE2026u;
            int boxLeft = Math.Max(4, (int)Math.Round(w * 0.16));
            int boxRight = Math.Min(w - 5, (int)Math.Round(w * 0.84));
            int boxWidth = Math.Max(6, boxRight - boxLeft);
            int boxBottom = Math.Max(8, h - 3);
            for (int i = 0; i < _fireSparks.Length; i++) {
                uint r1 = NextXmasRand(ref seed);
                uint r2 = NextXmasRand(ref seed);
                _fireSparks[i] = new FireSpark {
                    X = boxLeft + 2 + (((r1 & 0xFFFFu) / 65535.0) * Math.Max(2, boxWidth - 4)),
                    Y = boxBottom - (((r1 >> 16) & 0xFFFFu) / 65535.0) * Math.Max(3, h / 3),
                    Vx = ((((r2 & 0xFFu) / 255.0) - 0.5) * 6.0),
                    Vy = -(5.0 + (((r2 >> 8) & 0xFFu) / 255.0) * 9.0),
                    Phase = ((r2 >> 16) & 0xFFFFu) / 65535.0 * (Math.PI * 2.0),
                    Life = (i % 10) / 10.0
                };
            }
            _fireInitDone = true;
        }

        public void RenderFireplace(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }
            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 12 || h <= 8) {
                canvas.ClearFrame();
                return;
            }

            EnsureFireplaceGeometry(w, h);

            double bass = (metrics != null && metrics.Length >= 3) ? Math.Clamp((double)metrics[2], 0.0, 1.0) : 0.0;
            double mid = (metrics != null && metrics.Length >= 4) ? Math.Clamp((double)metrics[3], 0.0, 1.0) : 0.0;
            double treble = (metrics != null && metrics.Length >= 5) ? Math.Clamp((double)metrics[4], 0.0, 1.0) : 0.0;
            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);

            _fireTime += dt;
            _fireBassSmooth += (bass - _fireBassSmooth) * Math.Min(1.0, dt * 10.0);
            _fireTrebleSmooth += (treble - _fireTrebleSmooth) * Math.Min(1.0, dt * 8.0);

            double fireIntensity = Math.Clamp(0.25 + (_fireBassSmooth * 0.75), 0.0, 1.0);
            LastFireIntensity = fireIntensity;

            int stoneDark = GetIndexedColor(palette, DefaultFireplacePalette, 0);
            int stoneMid = GetIndexedColor(palette, DefaultFireplacePalette, 1);
            int stoneLight = GetIndexedColor(palette, DefaultFireplacePalette, 2);
            int mantelWood = GetIndexedColor(palette, DefaultFireplacePalette, 3);
            int mantelHi = GetIndexedColor(palette, DefaultFireplacePalette, 4);
            int fireboxBg = GetIndexedColor(palette, DefaultFireplacePalette, 5);
            int logWood = GetIndexedColor(palette, DefaultFireplacePalette, 6);
            int emberRed = GetIndexedColor(palette, DefaultFireplacePalette, 7);
            int flameCrimson = GetIndexedColor(palette, DefaultFireplacePalette, 8);
            int flameOrange = GetIndexedColor(palette, DefaultFireplacePalette, 9);
            int flameGold = GetIndexedColor(palette, DefaultFireplacePalette, 10);
            int flameWhite = GetIndexedColor(palette, DefaultFireplacePalette, 11);
            int garlandGreen = GetIndexedColor(palette, DefaultFireplacePalette, 12);
            int stockingRed = GetIndexedColor(palette, DefaultFireplacePalette, 13);

            int mantelRow = Math.Max(2, (int)Math.Round(h * 0.16));
            int boxTop = mantelRow + 2;
            int boxBottom = Math.Max(boxTop + 5, h - 3);
            int boxLeft = Math.Max(4, (int)Math.Round(w * 0.15));
            int boxRight = Math.Min(w - 5, (int)Math.Round(w * 0.85));
            int boxW = Math.Max(6, boxRight - boxLeft + 1);
            int boxH = Math.Max(4, boxBottom - boxTop + 1);

            canvas.ClearFrame();

            // 1. STONE SURROUND, MANTEL, HEARTH & GARLAND/STOCKINGS
            for (int r = 0; r < h; r++) {
                for (int c = 0; c < w; c++) {
                    bool insideBox = (r >= boxTop && r <= boxBottom && c >= boxLeft && c <= boxRight);
                    if (insideBox) {
                        SetHolidayCell(canvas, r, c, ' ', fireboxBg, fireboxBg);
                        continue;
                    }

                    if (r == mantelRow || r == mantelRow - 1) {
                        int mClr = (r == mantelRow - 1) ? mantelHi : mantelWood;
                        SetHolidayCell(canvas, r, c, '\u2588', mClr, mantelWood);
                        continue;
                    }

                    if (r >= h - 2) {
                        int hearthBase = BlendRgb(stoneMid, flameOrange, fireIntensity * 0.18);
                        bool seam = ((c + ((r - h) * 3)) % 6 == 0);
                        SetHolidayCell(canvas, r, c, seam ? '\u2500' : '\u2593', seam ? stoneDark : hearthBase, stoneDark);
                        continue;
                    }

                    int brickRow = r / 2;
                    int brickCol = (c + ((brickRow & 1) * 4)) / 7;
                    bool isMortar = ((r % 2 == 1) && ((c + brickRow) % 3 == 0)) || ((c + ((brickRow & 1) * 4)) % 7 == 0);
                    int stoneHash = ((brickRow * 31) + (brickCol * 17)) & 3;
                    int baseStone = (stoneHash == 0) ? stoneDark : ((stoneHash == 1) ? stoneLight : stoneMid);

                    int distEdge = Math.Min(
                        (r < boxTop) ? (boxTop - r) : ((r > boxBottom) ? (r - boxBottom) : 0),
                        (c < boxLeft) ? (boxLeft - c) : ((c > boxRight) ? (c - boxRight) : 0)
                    );
                    double fireGlow = (r >= boxTop - 2 && r <= boxBottom + 1 && distEdge <= 5)
                        ? (1.0 - (distEdge / 5.5)) * (0.25 + (fireIntensity * 0.45))
                        : 0.0;
                    int litStone = BlendRgb(baseStone, flameOrange, fireGlow);
                    SetHolidayCell(canvas, r, c, isMortar ? '\u2591' : '\u2593', isMortar ? stoneDark : litStone, stoneDark);
                }
            }

            // FESTIVE GARLAND DRAPING UNDER MANTEL + HANGING RED STOCKINGS ON SIDES
            for (int c = 2; c < w - 2; c++) {
                int dip = (int)Math.Round(Math.Sin(((double)c / Math.Max(1, w)) * Math.PI * 5.0) > 0.25 ? 1.0 : 0.0);
                int gr = mantelRow + 1 + ((c >= boxLeft && c <= boxRight) ? 0 : dip);
                if (gr < h - 2) {
                    bool berry = (c % 7 == 0);
                    int bgStone = (gr >= boxTop && c >= boxLeft && c <= boxRight) ? fireboxBg : stoneDark;
                    SetHolidayCell(canvas, gr, c, berry ? '\u25CF' : '\u2593', berry ? stockingRed : garlandGreen, bgStone);
                }
            }

            int[] stockCols = new int[] { Math.Max(2, boxLeft - 4), Math.Min(w - 4, boxRight + 3) };
            for (int sIdx = 0; sIdx < stockCols.Length; sIdx++) {
                int sc = stockCols[sIdx];
                if (mantelRow + 4 < h - 2 && sc + 1 < w) {
                    SetHolidayCell(canvas, mantelRow + 1, sc, '\u2588', flameWhite, stoneDark);
                    SetHolidayCell(canvas, mantelRow + 1, sc + 1, '\u2588', flameWhite, stoneDark);
                    SetHolidayCell(canvas, mantelRow + 2, sc, '\u2588', stockingRed, stoneDark);
                    SetHolidayCell(canvas, mantelRow + 2, sc + 1, '\u2588', stockingRed, stoneDark);
                    SetHolidayCell(canvas, mantelRow + 3, sc, '\u2588', stockingRed, stoneDark);
                    SetHolidayCell(canvas, mantelRow + 3, sc + 1, '\u2588', stockingRed, stoneDark);
                    SetHolidayCell(canvas, mantelRow + 4, sc, '\u2584', stockingRed, stoneDark);
                    SetHolidayCell(canvas, mantelRow + 4, sc + 1, '\u2584', stockingRed, stoneDark);
                    if (sc + 2 < w) {
                        SetHolidayCell(canvas, mantelRow + 4, sc + 2, '\u2584', stockingRed, stoneDark);
                    }
                }
            }

            // 2. PROCEDURAL 60 FPS ROARING FLAMES INSIDE FIREBOX
            int specLen = (spectrum != null) ? spectrum.Length : 0;
            for (int c = boxLeft; c <= boxRight; c++) {
                double nx = (double)(c - boxLeft) / Math.Max(1, boxW - 1);
                double centerWeight = Math.Max(0.15, Math.Sin(nx * Math.PI));
                double specVal = 0.0;
                if (specLen > 0) {
                    int sIdx = Math.Clamp((int)Math.Floor(nx * (specLen - 1) * 0.45), 0, specLen - 1);
                    specVal = Math.Clamp((double)spectrum[sIdx], 0.0, 1.0);
                }

                double flick1 = Math.Sin((nx * 14.0) - (_fireTime * 7.2));
                double flick2 = Math.Sin((nx * 23.0) + (_fireTime * 11.3));
                double flick3 = Math.Cos((nx * 37.0) - (_fireTime * 15.7));
                double turb = 0.5 + (0.22 * flick1) + (0.16 * flick2) + (0.12 * flick3);

                double flameHeightNorm = Math.Clamp(centerWeight * (0.38 + (fireIntensity * 0.44) + (specVal * 0.28) + (mid * 0.14)) * (0.68 + (turb * 0.55)), 0.12, 0.98);
                int flameTopR = Math.Max(boxTop, boxBottom - (int)Math.Round(flameHeightNorm * (boxH - 1)));

                for (int r = boxBottom; r >= flameTopR; r--) {
                    double hNorm = (double)(boxBottom - r) / Math.Max(1, boxBottom - flameTopR);
                    double temp = Math.Clamp((1.0 - (hNorm * 0.85)) * (0.65 + (centerWeight * 0.35)) + (flick2 * 0.08), 0.0, 1.0);
                    int fClr;
                    char fGlyph;
                    if (temp >= 0.82) {
                        fClr = flameWhite;
                        fGlyph = '\u2588';
                    } else if (temp >= 0.62) {
                        fClr = flameGold;
                        fGlyph = (hNorm < 0.5) ? '\u2588' : '\u2593';
                    } else if (temp >= 0.38) {
                        fClr = flameOrange;
                        fGlyph = (hNorm < 0.72) ? '\u2593' : '\u2592';
                    } else {
                        fClr = flameCrimson;
                        fGlyph = (r == flameTopR) ? '^' : '\u2591';
                    }
                    SetHolidayCell(canvas, r, c, fGlyph, fClr, fireboxBg);
                }
            }

            // 3. GLOWING EMBERS & FIREWOOD LOGS AT BASE OF FIREBOX
            int logLeft = boxLeft + Math.Max(2, boxW / 6);
            int logRight = boxRight - Math.Max(2, boxW / 6);
            int emberRow = boxBottom;
            int logRow = Math.Max(boxTop + 2, boxBottom - 1);
            for (int c = boxLeft; c <= boxRight; c++) {
                double pulse = 0.5 + (0.5 * Math.Sin((_fireTime * 4.5) + (c * 0.7)));
                int eClr = BlendRgb(emberRed, flameOrange, Math.Clamp((pulse * 0.5) + (fireIntensity * 0.5), 0.0, 1.0));
                SetHolidayCell(canvas, emberRow, c, ((c & 1) == 0) ? '\u2593' : '\u2592', eClr, fireboxBg);
                if (c >= logLeft && c <= logRight) {
                    SetHolidayCell(canvas, logRow, c, (c == logLeft) ? '/' : ((c == logRight) ? '\\' : '\u2584'), logWood, fireboxBg);
                }
            }

            // 4. RISING CRACKLING SPARKS (TREBLE DENSITY + SPEED)
            int activeSparks = Math.Clamp((int)Math.Round(12 + (_fireTrebleSmooth * 68.0)), 10, _fireSparks.Length);
            for (int i = 0; i < activeSparks; i++) {
                FireSpark sp = _fireSparks[i];
                double speedBoost = 1.0 + (_fireTrebleSmooth * 1.15) + (_fireBassSmooth * 0.45);
                sp.X += (sp.Vx + (Math.Sin((_fireTime * 5.0) + sp.Phase) * 2.5)) * dt;
                sp.Y += sp.Vy * speedBoost * dt;
                if (sp.Y < boxTop || sp.X <= boxLeft || sp.X >= boxRight) {
                    uint rnd = NextXmasRand(ref _fireRandState);
                    sp.X = boxLeft + 2 + (((rnd & 0xFFFFu) / 65535.0) * Math.Max(2, boxW - 4));
                    sp.Y = boxBottom - 1;
                }
                _fireSparks[i] = sp;

                int sr = (int)sp.Y;
                int sc = (int)sp.X;
                if (sr >= boxTop && sr <= boxBottom - 1 && sc >= boxLeft && sc <= boxRight) {
                    char sGlyph = ((i % 3) == 0) ? '\u2726' : (((i % 2) == 0) ? '*' : '\u00B7');
                    SetHolidayCell(canvas, sr, sc, sGlyph, ((i & 1) == 0) ? flameWhite : flameGold, fireboxBg);
                }
            }
        }

        private void EnsureRudolphGeometry(int w, int h) {
            if (_rudolphW == w && _rudolphH == h && _rudolphInitDone) {
                return;
            }
            _rudolphW = w;
            _rudolphH = h;
            uint seed = 0x20D01F01u;
            for (int i = 0; i < _rudolphStars.Length; i++) {
                uint r1 = NextXmasRand(ref seed);
                uint r2 = NextXmasRand(ref seed);
                _rudolphStars[i] = new SceneStar {
                    Row = (int)(r1 % (uint)Math.Max(1, h)),
                    Col = (int)((r1 >> 12) % (uint)Math.Max(1, w)),
                    Phase = ((r2 & 0xFFFFu) / 65535.0) * (Math.PI * 2.0),
                    Speed = 2.0 + (((r2 >> 16) & 0xFFu) / 255.0) * 3.0
                };
            }
            for (int i = 0; i < _rudolphSnow.Length; i++) {
                uint r1 = NextXmasRand(ref seed);
                uint r2 = NextXmasRand(ref seed);
                uint r3 = NextXmasRand(ref seed);
                _rudolphSnow[i] = new SnowParticle {
                    X = ((r1 & 0xFFFFu) / 65536.0) * Math.Max(1, w),
                    Y = (((r1 >> 16) & 0xFFFFu) / 65536.0) * Math.Max(1, h),
                    BaseVy = 2.4 + (((r2 & 0xFFFFu) / 65535.0) * 3.8),
                    DriftPhase = (((r2 >> 16) & 0xFFFFu) / 65535.0) * (Math.PI * 2.0),
                    DriftSpeed = 1.4 + (((r3 & 0xFFu) / 255.0) * 2.0),
                    Layer = (((r3 >> 8) & 0xFFu) < 100u) ? 1 : 0,
                    GlyphIdx = (int)((r3 >> 16) % (uint)SnowGlyphs.Length)
                };
            }
            _rudolphInitDone = true;
        }

        private static void DrawThickSegment(NativeVisualizerCanvas canvas, double x0, double y0, double x1, double y1, int color, char ch) {
            int steps = Math.Max(1, (int)Math.Ceiling(Math.Max(Math.Abs(x1 - x0), Math.Abs(y1 - y0) * 2.0)));
            int w = canvas.Width;
            int h = canvas.Height;
            for (int i = 0; i <= steps; i++) {
                double t = (double)i / steps;
                int c = (int)Math.Round(x0 + ((x1 - x0) * t));
                int r = (int)Math.Round(y0 + ((y1 - y0) * t));
                if (r >= 0 && r < h && c >= 0 && c < w) {
                    SetHolidayCell(canvas, r, c, ch, color, -1);
                    if (c + 1 < w) {
                        SetHolidayCell(canvas, r, c + 1, ch, color, -1);
                    }
                }
            }
        }

        public void RenderRudolph(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }
            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 12 || h <= 10) {
                canvas.ClearFrame();
                return;
            }

            EnsureRudolphGeometry(w, h);

            double bass = (metrics != null && metrics.Length >= 3) ? Math.Clamp((double)metrics[2], 0.0, 1.0) : 0.0;
            double mid = (metrics != null && metrics.Length >= 4) ? Math.Clamp((double)metrics[3], 0.0, 1.0) : 0.0;
            double treble = (metrics != null && metrics.Length >= 5) ? Math.Clamp((double)metrics[4], 0.0, 1.0) : 0.0;
            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);

            _rudolphTime += dt;
            double targetGlow = (bass * 0.55) + (mid * 0.45);
            _rudolphGlowSmooth += (targetGlow - _rudolphGlowSmooth) * Math.Min(1.0, dt * 9.0);
            _rudolphTrebleSmooth += (treble - _rudolphTrebleSmooth) * Math.Min(1.0, dt * 7.0);

            double twinkleWave = 0.5 + (0.5 * Math.Sin(_rudolphTime * 7.4));
            double noseGlow = Math.Clamp(0.22 + (_rudolphGlowSmooth * 0.66) + (twinkleWave * 0.12), 0.0, 1.0);
            LastRudolphNoseGlow = noseGlow;

            int antlerDark = GetIndexedColor(palette, DefaultRudolphPalette, 0);
            int antlerLight = GetIndexedColor(palette, DefaultRudolphPalette, 1);
            int furDark = GetIndexedColor(palette, DefaultRudolphPalette, 2);
            int furMid = GetIndexedColor(palette, DefaultRudolphPalette, 3);
            int furTan = GetIndexedColor(palette, DefaultRudolphPalette, 4);
            int furCream = GetIndexedColor(palette, DefaultRudolphPalette, 5);
            int eyeDark = GetIndexedColor(palette, DefaultRudolphPalette, 6);
            int noseRed = GetIndexedColor(palette, DefaultRudolphPalette, 7);
            int noseHighlight = GetIndexedColor(palette, DefaultRudolphPalette, 8);
            int noseInnerGlow = GetIndexedColor(palette, DefaultRudolphPalette, 9);
            int noseOuterGlow = GetIndexedColor(palette, DefaultRudolphPalette, 10);
            int snowClr = GetIndexedColor(palette, DefaultRudolphPalette, 11);
            int collarGreen = GetIndexedColor(palette, DefaultRudolphPalette, 12);

            canvas.ClearFrame();

            // 1. WINTER STARS & BACKGROUND SNOW
            for (int i = 0; i < _rudolphStars.Length; i++) {
                SceneStar s = _rudolphStars[i];
                double tw = 0.5 + (0.5 * Math.Sin((_rudolphTime * s.Speed) + s.Phase));
                if (tw >= 0.45 && s.Row >= 0 && s.Row < h && s.Col >= 0 && s.Col < w) {
                    SetHolidayCell(canvas, s.Row, s.Col, (tw >= 0.85) ? '\u2726' : '\u00B7', snowClr, -1);
                }
            }

            // 2. ASPECT-CORRECTED RUDOLPH PORTRAIT GEOMETRY
            double cx = (w - 1) * 0.5;
            double cy = h * 0.56;
            double headRx = Math.Clamp(Math.Min(w * 0.23, h * 0.60), 7.0, 26.0);
            double headRy = headRx * 0.50;

            // BRANCHING ANTLERS (LEFT & RIGHT)
            double browY = cy - (headRy * 0.72);
            DrawThickSegment(canvas, cx - (headRx * 0.42), browY, cx - (headRx * 1.10), browY - (headRy * 0.95), antlerDark, '\u2588');
            DrawThickSegment(canvas, cx - (headRx * 0.65), browY - (headRy * 0.32), cx - (headRx * 0.52), browY - (headRy * 0.92), antlerLight, '\u2593');
            DrawThickSegment(canvas, cx - (headRx * 0.86), browY - (headRy * 0.62), cx - (headRx * 1.28), browY - (headRy * 0.52), antlerLight, '\u2593');
            DrawThickSegment(canvas, cx - (headRx * 0.95), browY - (headRy * 0.75), cx - (headRx * 0.92), browY - (headRy * 1.15), antlerLight, '\u2593');

            DrawThickSegment(canvas, cx + (headRx * 0.42), browY, cx + (headRx * 1.10), browY - (headRy * 0.95), antlerDark, '\u2588');
            DrawThickSegment(canvas, cx + (headRx * 0.65), browY - (headRy * 0.32), cx + (headRx * 0.52), browY - (headRy * 0.92), antlerLight, '\u2593');
            DrawThickSegment(canvas, cx + (headRx * 0.86), browY - (headRy * 0.62), cx + (headRx * 1.28), browY - (headRy * 0.52), antlerLight, '\u2593');
            DrawThickSegment(canvas, cx + (headRx * 0.95), browY - (headRy * 0.75), cx + (headRx * 0.92), browY - (headRy * 1.15), antlerLight, '\u2593');

            // FESTIVE GREEN COLLAR & GOLD BELL BELOW HEAD
            int collarTopR = (int)Math.Round(cy + (headRy * 0.82));
            int collarBotR = Math.Min(h - 1, collarTopR + Math.Max(1, (int)Math.Round(headRy * 0.25)));
            int collarHalfW = (int)Math.Round(headRx * 0.58);
            for (int r = collarTopR; r <= collarBotR; r++) {
                if (r < 0 || r >= h) continue;
                for (int c = Math.Max(0, (int)cx - collarHalfW); c <= Math.Min(w - 1, (int)cx + collarHalfW); c++) {
                    bool isBell = (r == collarBotR && Math.Abs(c - (int)cx) <= 1);
                    SetHolidayCell(canvas, r, c, isBell ? '\u25CF' : '\u2588', isBell ? noseHighlight : collarGreen, isBell ? collarGreen : -1);
                }
            }

            // EARS LEFT & RIGHT
            double earRy = Math.Max(1.5, headRy * 0.26);
            double earRx = earRy * 2.2;
            for (int side = -1; side <= 1; side += 2) {
                double ex = cx + (side * headRx * 1.05);
                double ey = cy - (headRy * 0.34);
                for (int r = (int)Math.Floor(ey - earRy); r <= (int)Math.Ceiling(ey + earRy); r++) {
                    if (r < 0 || r >= h) continue;
                    for (int c = (int)Math.Floor(ex - earRx); c <= (int)Math.Ceiling(ex + earRx); c++) {
                        if (c < 0 || c >= w) continue;
                        double dist = ((c - ex) * (c - ex)) / (earRx * earRx) + ((r - ey) * (r - ey)) / (earRy * earRy);
                        if (dist <= 1.0) {
                            SetHolidayCell(canvas, r, c, (dist <= 0.38) ? '\u2592' : '\u2588', (dist <= 0.38) ? furCream : furMid, furDark);
                        }
                    }
                }
            }

            // HEAD & MUZZLE ELLIPSES
            double muzzleCy = cy + (headRy * 0.30);
            double muzzleRx = headRx * 0.62;
            double muzzleRy = headRy * 0.48;
            for (int r = Math.Max(0, (int)Math.Floor(cy - headRy)); r <= Math.Min(h - 1, (int)Math.Ceiling(cy + headRy)); r++) {
                for (int c = Math.Max(0, (int)Math.Floor(cx - headRx)); c <= Math.Min(w - 1, (int)Math.Ceiling(cx + headRx)); c++) {
                    double hd = ((c - cx) * (c - cx)) / (headRx * headRx) + ((r - cy) * (r - cy)) / (headRy * headRy);
                    if (hd <= 1.0) {
                        double md = ((c - cx) * (c - cx)) / (muzzleRx * muzzleRx) + ((r - muzzleCy) * (r - muzzleCy)) / (muzzleRy * muzzleRy);
                        int clr = (md <= 0.85) ? ((md <= 0.45) ? furCream : furTan) : ((hd >= 0.72) ? furDark : furMid);
                        SetHolidayCell(canvas, r, c, '\u2588', clr, furDark);
                    }
                }
            }

            // EXPRESSIVE BLINKING EYES WITH CATCHLIGHT
            double eyeY = cy - (headRy * 0.24);
            double eyeOffsetX = headRx * 0.40;
            bool isBlinking = ((_rudolphTime % 4.5) > 4.34);
            for (int side = -1; side <= 1; side += 2) {
                int ec = (int)Math.Round(cx + (side * eyeOffsetX));
                int er = (int)Math.Round(eyeY);
                if (er >= 0 && er < h && ec - 1 >= 0 && ec + 1 < w) {
                    if (isBlinking) {
                        SetHolidayCell(canvas, er, ec - 1, '\u2500', eyeDark, furMid);
                        SetHolidayCell(canvas, er, ec, '\u2500', eyeDark, furMid);
                        SetHolidayCell(canvas, er, ec + 1, '\u2500', eyeDark, furMid);
                    } else {
                        SetHolidayCell(canvas, er, ec - 1, '\u2588', eyeDark, eyeDark);
                        SetHolidayCell(canvas, er, ec, '\u2588', eyeDark, eyeDark);
                        SetHolidayCell(canvas, er, ec + 1, '\u2588', furCream, eyeDark);
                        if (er - 1 >= 0) {
                            SetHolidayCell(canvas, er - 1, ec, '\u2584', eyeDark, furMid);
                        }
                    }
                }
            }

            // GENTLE SMILE BELOW MUZZLE
            int smileR = (int)Math.Round(muzzleCy + (muzzleRy * 0.62));
            if (smileR >= 0 && smileR < h) {
                int smileW = Math.Max(2, (int)Math.Round(muzzleRx * 0.35));
                for (int dc = -smileW; dc <= smileW; dc++) {
                    int sc = (int)Math.Round(cx) + dc;
                    if (sc >= 0 && sc < w) {
                        char smCh = (dc == -smileW) ? '\\' : ((dc == smileW) ? '/' : '_');
                        SetHolidayCell(canvas, smileR, sc, smCh, furDark, furCream);
                    }
                }
            }

            // TWINKLING RADIATING RED NOSE (BASS + MID GLOW, TREBLE SPARKLES)
            double noseCy = muzzleCy - (muzzleRy * 0.14);
            double noseRx = Math.Max(2.2, headRx * 0.22);
            double noseRy = Math.Max(1.2, noseRx * 0.52);
            double glowRx = noseRx + (1.8 + (noseGlow * 4.5));
            double glowRy = noseRy + (0.9 + (noseGlow * 2.2));
            int liveNoseRed = BlendRgb(noseOuterGlow, noseRed, Math.Clamp(0.45 + (noseGlow * 0.55), 0.0, 1.0));
            int liveInnerGlow = BlendRgb(noseOuterGlow, noseInnerGlow, Math.Clamp(0.35 + (noseGlow * 0.65), 0.0, 1.0));

            for (int r = Math.Max(0, (int)Math.Floor(noseCy - glowRy)); r <= Math.Min(h - 1, (int)Math.Ceiling(noseCy + glowRy)); r++) {
                for (int c = Math.Max(0, (int)Math.Floor(cx - glowRx)); c <= Math.Min(w - 1, (int)Math.Ceiling(cx + glowRx)); c++) {
                    double nDist = ((c - cx) * (c - cx)) / (noseRx * noseRx) + ((r - noseCy) * (r - noseCy)) / (noseRy * noseRy);
                    double gDist = ((c - cx) * (c - cx)) / (glowRx * glowRx) + ((r - noseCy) * (r - noseCy)) / (glowRy * glowRy);
                    if (nDist <= 1.0) {
                        bool specular = (c <= (int)cx - 1 && r <= (int)Math.Round(noseCy));
                        SetHolidayCell(canvas, r, c, specular ? '\u2593' : '\u2588', specular ? noseHighlight : liveNoseRed, liveNoseRed);
                    } else if (gDist <= 1.0) {
                        double fade = 1.0 - gDist;
                        char gGlyph = (fade > 0.55) ? '\u2592' : ((fade > 0.25) ? '\u2591' : '\u00B7');
                        SetHolidayCell(canvas, r, c, gGlyph, (fade > 0.45) ? liveInnerGlow : noseOuterGlow, -1);
                    }
                }
            }

            // TWINKLING SPARKLE RAYS AROUND NOSE
            double rayExtend = 1.2 + (_rudolphTrebleSmooth * 2.5) + (noseGlow * 1.8);
            int noseCenterR = (int)Math.Round(noseCy);
            int noseCenterC = (int)Math.Round(cx);
            for (int ray = 0; ray < 8; ray++) {
                double ang = (ray * Math.PI * 0.25) + (_rudolphTime * 1.4);
                double rad = noseRx + 0.8 + ((ray % 2 == 0) ? rayExtend : (rayExtend * 0.55));
                int sc = noseCenterC + (int)Math.Round(Math.Cos(ang) * rad * 1.6);
                int sr = noseCenterR + (int)Math.Round(Math.Sin(ang) * rad * 0.65);
                double twinkle = 0.5 + (0.5 * Math.Sin((_rudolphTime * 9.0) + (ray * 1.1)));
                if (twinkle + noseGlow >= 0.72 && sr >= 0 && sr < h && sc >= 0 && sc < w) {
                    char spCh = ((ray & 1) == 0) ? ((noseGlow > 0.55) ? '\u2726' : '*') : '+';
                    SetHolidayCell(canvas, sr, sc, spCh, (twinkle > 0.65) ? noseHighlight : liveInnerGlow, -1);
                }
            }

            // 3. FOREGROUND GENTLE SNOW
            for (int i = 0; i < _rudolphSnow.Length; i++) {
                SnowParticle p = _rudolphSnow[i];
                double sway = Math.Sin((_rudolphTime * p.DriftSpeed) + p.DriftPhase) * 1.1;
                p.X += sway * dt;
                p.Y += p.BaseVy * (1.0 + (_rudolphTrebleSmooth * 0.55)) * dt;
                while (p.X < 0.0) p.X += w;
                while (p.X >= w) p.X -= w;
                if (p.Y >= h) p.Y %= h;
                _rudolphSnow[i] = p;

                int sr = (int)p.Y;
                int sc = (int)p.X;
                if (sr >= 0 && sr < h && sc >= 0 && sc < w) {
                    if (p.Layer == 0) {
                        double hd = ((sc - cx) * (sc - cx)) / (headRx * headRx) + ((sr - cy) * (sr - cy)) / (headRy * headRy);
                        if (hd <= 1.05) continue;
                    }
                    SetHolidayCell(canvas, sr, sc, SnowGlyphs[p.GlyphIdx], snowClr, -1);
                }
            }
        }

        private void EnsureSleighGeometry(int w, int h) {
            if (_sleighW == w && _sleighH == h && _sleighInitDone) {
                return;
            }
            _sleighW = w;
            _sleighH = h;
            uint seed = 0x5A1A2026u;
            int skyH = Math.Max(5, h - 5);
            for (int i = 0; i < _sleighStars.Length; i++) {
                uint r1 = NextXmasRand(ref seed);
                uint r2 = NextXmasRand(ref seed);
                _sleighStars[i] = new SceneStar {
                    Row = (int)(r1 % (uint)skyH),
                    Col = (int)((r1 >> 12) % (uint)Math.Max(1, w)),
                    Phase = ((r2 & 0xFFFFu) / 65535.0) * (Math.PI * 2.0),
                    Speed = 2.0 + (((r2 >> 16) & 0xFFu) / 255.0) * 3.5
                };
            }
            for (int i = 0; i < _sleighTrail.Length; i++) {
                _sleighTrail[i] = new StardustParticle { Life = 0.0 };
            }
            _sleighInitDone = true;
        }

        private static void StampSilhouetteMask(NativeVisualizerCanvas canvas, int originR, int originC, string[] lines, int silColor, int rimColor, int skyTop, int skyMid, int skyGlow) {
            int w = canvas.Width;
            int h = canvas.Height;
            for (int r = 0; r < lines.Length; r++) {
                int ar = originR + r;
                if (ar < 0 || ar >= h) {
                    continue;
                }
                int rowBg = GetSleighSkyBg(ar, h, skyTop, skyMid, skyGlow);
                string rowStr = lines[r];
                for (int c = 0; c < rowStr.Length; c++) {
                    char ch = rowStr[c];
                    if (ch == ' ') {
                        continue;
                    }
                    int ac = originC + c;
                    if (ac < 0 || ac >= w) {
                        continue;
                    }
                    if (ch == '#') {
                        SetHolidayCell(canvas, ar, ac, '\u2588', silColor, silColor);
                    } else if (ch == '.') {
                        SetHolidayCell(canvas, ar, ac, '\u2584', rimColor, silColor);
                    } else {
                        SetHolidayCell(canvas, ar, ac, ch, silColor, rowBg);
                    }
                }
            }
        }

        private static int GetSleighSkyBg(int r, int h, int skyTop, int skyMid, int skyGlow) {
            double t = (double)r / Math.Max(1, h - 1);
            return (t < 0.55) ? BlendRgb(skyTop, skyMid, t / 0.55) : BlendRgb(skyMid, skyGlow, (t - 0.55) / 0.45);
        }

        public void RenderSantaSleigh(NativeVisualizerCanvas canvas, float[] spectrum, float[] metrics, double deltaTime, int[] palette) {
            if (canvas == null) {
                return;
            }
            int w = canvas.Width;
            int h = canvas.Height;
            if (w <= 16 || h <= 10) {
                canvas.ClearFrame();
                return;
            }

            EnsureSleighGeometry(w, h);

            double bass = (metrics != null && metrics.Length >= 3) ? Math.Clamp((double)metrics[2], 0.0, 1.0) : 0.0;
            double mid = (metrics != null && metrics.Length >= 4) ? Math.Clamp((double)metrics[3], 0.0, 1.0) : 0.0;
            double treble = (metrics != null && metrics.Length >= 5) ? Math.Clamp((double)metrics[4], 0.0, 1.0) : 0.0;
            double dt = (deltaTime > 0.0) ? Math.Min(deltaTime, 0.1) : (1.0 / 60.0);

            _sleighTime += dt;
            _sleighBassSmooth += (bass - _sleighBassSmooth) * Math.Min(1.0, dt * 8.0);
            _sleighTrebleSmooth += (treble - _sleighTrebleSmooth) * Math.Min(1.0, dt * 7.0);

            int skyTop = GetIndexedColor(palette, DefaultSleighPalette, 0);
            int skyMid = GetIndexedColor(palette, DefaultSleighPalette, 1);
            int skyGlow = GetIndexedColor(palette, DefaultSleighPalette, 2);
            int moonCore = GetIndexedColor(palette, DefaultSleighPalette, 3);
            int moonHalo = GetIndexedColor(palette, DefaultSleighPalette, 4);
            int silCore = GetIndexedColor(palette, DefaultSleighPalette, 5);
            int silRim = GetIndexedColor(palette, DefaultSleighPalette, 6);
            int starClr = GetIndexedColor(palette, DefaultSleighPalette, 7);
            int dustGold = GetIndexedColor(palette, DefaultSleighPalette, 8);
            int dustCyan = GetIndexedColor(palette, DefaultSleighPalette, 9);
            int rudolphRed = GetIndexedColor(palette, DefaultSleighPalette, 10);
            int pineHorizon = GetIndexedColor(palette, DefaultSleighPalette, 11);

            canvas.ClearFrame();

            // 1. GRADIENT MOONLIT NIGHT SKY
            for (int r = 0; r < h; r++) {
                int rowBg = GetSleighSkyBg(r, h, skyTop, skyMid, skyGlow);
                for (int c = 0; c < w; c++) {
                    SetHolidayCell(canvas, r, c, ' ', rowBg, rowBg);
                }
            }

            // 2. TWINKLING STARS
            for (int i = 0; i < _sleighStars.Length; i++) {
                SceneStar s = _sleighStars[i];
                if (s.Row < 0 || s.Row >= h - 4 || s.Col < 0 || s.Col >= w) {
                    continue;
                }
                double tw = 0.5 + (0.5 * Math.Sin((_sleighTime * s.Speed) + s.Phase)) + (_sleighTrebleSmooth * 0.35);
                if (tw < 0.30) {
                    continue;
                }
                char glyph = (tw >= 0.90) ? '\u2726' : ((tw >= 0.58) ? '*' : '\u00B7');
                int rowBg = GetSleighSkyBg(s.Row, h, skyTop, skyMid, skyGlow);
                SetHolidayCell(canvas, s.Row, s.Col, glyph, starClr, rowBg);
            }

            // 3. LARGE FULL MOON SO SLEIGH SILHOUETTE PASSES ACROSS IT
            int moonCx = (int)Math.Round(w * 0.68);
            int moonCy = Math.Max(4, (int)Math.Round(h * 0.32));
            double moonR = Math.Clamp(h * 0.22, 3.0, 7.5);
            double haloR = moonR + 2.2 + (_sleighBassSmooth * 1.2);
            for (int r = Math.Max(0, moonCy - (int)Math.Ceiling(haloR)); r <= Math.Min(h - 4, moonCy + (int)Math.Ceiling(haloR)); r++) {
                double dy = (r - moonCy) * 2.0;
                int rowBg = GetSleighSkyBg(r, h, skyTop, skyMid, skyGlow);
                for (int c = Math.Max(0, moonCx - (int)Math.Ceiling(haloR * 1.25)); c <= Math.Min(w - 1, moonCx + (int)Math.Ceiling(haloR * 1.25)); c++) {
                    double dx = c - moonCx;
                    double dist = Math.Sqrt((dx * dx) + (dy * dy)) * 0.5;
                    if (dist <= moonR) {
                        SetHolidayCell(canvas, r, c, '\u2588', moonCore, moonCore);
                    } else if (dist <= haloR) {
                        double fade = 1.0 - ((dist - moonR) / Math.Max(0.5, haloR - moonR));
                        SetHolidayCell(canvas, r, c, (fade > 0.45) ? '\u2592' : '\u2591', BlendRgb(rowBg, moonHalo, fade * 0.8), rowBg);
                    }
                }
            }

            // 4. SCROLLING SNOWY PINE HORIZON ALONG BOTTOM 4 ROWS
            _sleighScroll += dt * (4.0 + (_sleighBassSmooth * 5.0));
            int scrollInt = (int)Math.Floor(_sleighScroll);
            for (int c = 0; c < w; c++) {
                int wc = c + scrollInt;
                int treeMod = ((wc % 9) + 9) % 9;
                int treeH = 1 + ((wc / 9) % 3);
                for (int tr = 0; tr <= treeH && tr < 4; tr++) {
                    int row = h - 1 - tr;
                    if (row < 0) continue;
                    bool isCrown = (tr == treeH) && (treeMod == 4);
                    bool isBody = (tr < treeH) && (Math.Abs(treeMod - 4) <= (treeH - tr));
                    if (isCrown || isBody || tr == 0) {
                        int rowBg = GetSleighSkyBg(row, h, skyTop, skyMid, skyGlow);
                        SetHolidayCell(canvas, row, c, isCrown ? '^' : '\u2588', pineHorizon, isCrown ? rowBg : pineHorizon);
                    }
                }
            }

            // 5. ADVANCE SANTA'S SLEIGH FLIGHT & SPAWN MAGIC STARDUST TRAIL
            _sleighProgress = (_sleighProgress + (dt * (0.10 + (_sleighBassSmooth * 0.08)))) % 1.0;
            int teamTotalSpan = 42;
            double sleighTailX = -teamTotalSpan + (_sleighProgress * (w + teamTotalSpan + 12));
            LastSleighX = sleighTailX;
            int sleighCol = (int)Math.Round(sleighTailX);
            int baseFlightRow = Math.Max(2, (int)Math.Round(h * 0.28 + (Math.Sin(_sleighTime * 2.2) * (1.2 + (_sleighBassSmooth * 1.5)))));

            int spawns = (_sleighTrebleSmooth > 0.35 || mid > 0.35) ? 3 : 2;
            for (int sp = 0; sp < spawns; sp++) {
                uint rnd = NextXmasRand(ref _sleighRandState);
                _sleighTrail[_sleighTrailNext] = new StardustParticle {
                    X = sleighTailX + 1.0 + ((rnd & 0x3u)),
                    Y = baseFlightRow + 2.0 + ((((rnd >> 4) & 0x7u) / 7.0) * 2.2),
                    Vx = -(3.5 + (((rnd >> 8) & 0xFFu) / 255.0) * 5.5),
                    Vy = ((((rnd >> 16) & 0xFFu) / 255.0) - 0.35) * 2.5,
                    Life = 1.0,
                    ColorChoice = (int)((rnd >> 24) & 1u)
                };
                _sleighTrailNext = (_sleighTrailNext + 1) % _sleighTrail.Length;
            }

            for (int i = 0; i < _sleighTrail.Length; i++) {
                StardustParticle st = _sleighTrail[i];
                if (st.Life <= 0.0) {
                    continue;
                }
                st.X += st.Vx * dt;
                st.Y += st.Vy * dt;
                st.Life -= dt * 0.85;
                _sleighTrail[i] = st;
                if (st.Life > 0.0) {
                    int sr = (int)st.Y;
                    int sc = (int)st.X;
                    if (sr >= 0 && sr < h - 3 && sc >= 0 && sc < w) {
                        char dCh = (st.Life > 0.72) ? '\u2726' : ((st.Life > 0.40) ? '*' : '\u00B7');
                        int baseDust = (st.ColorChoice == 0) ? dustGold : dustCyan;
                        int rowBg = GetSleighSkyBg(sr, h, skyTop, skyMid, skyGlow);
                        SetHolidayCell(canvas, sr, sc, dCh, BlendRgb(rowBg, baseDust, Math.Clamp(st.Life, 0.25, 1.0)), rowBg);
                    }
                }
            }

            // 6. SLEIGH SILHOUETTE + SANTA + REINS + 4 GALLOPING REINDEER SILHOUETTES
            string[] sleighLines = new string[] {
                "   ##     ",
                "  ####  # ",
                " ###### # ",
                ".########.",
                " \\______/ "
            };
            StampSilhouetteMask(canvas, baseFlightRow, sleighCol, sleighLines, silCore, silRim, skyTop, skyMid, skyGlow);

            bool strideA = ((int)(_sleighTime * 6.0) & 1) == 0;
            string[] deerFrameA = new string[] {
                "    Y ",
                "   ##.",
                " #### ",
                "/   \\"
            };
            string[] deerFrameB = new string[] {
                "    Y ",
                "   ##.",
                " #### ",
                "|   / "
            };
            string[] deerSprite = strideA ? deerFrameA : deerFrameB;

            // TAUT REINS CONNECTING SLEIGH TO LEAD REINDEER
            int reinRow = baseFlightRow + 2;
            if (reinRow >= 0 && reinRow < h) {
                int reinBg = GetSleighSkyBg(reinRow, h, skyTop, skyMid, skyGlow);
                for (int c = sleighCol + 10; c <= sleighCol + 35; c++) {
                    if (c >= 0 && c < w) {
                        SetHolidayCell(canvas, reinRow, c, '-', silRim, reinBg);
                    }
                }
            }

            int leadDeerCol = sleighCol + 32;
            for (int d = 0; d < 4; d++) {
                int dc = sleighCol + 12 + (d * 7);
                int dr = baseFlightRow + ((d & 1) == 0 ? 1 : 0);
                StampSilhouetteMask(canvas, dr, dc, deerSprite, silCore, silRim, skyTop, skyMid, skyGlow);
                leadDeerCol = dc;
            }

            // LEAD REINDEER TINY GLOWING RED NOSE
            int leadNoseRow = baseFlightRow + 1 + 1;
            int leadNoseCol = leadDeerCol + 6;
            if (leadNoseRow >= 0 && leadNoseRow < h && leadNoseCol >= 0 && leadNoseCol < w) {
                double noseTw = 0.5 + (0.5 * Math.Sin(_sleighTime * 9.0)) + _sleighBassSmooth;
                int noseBg = GetSleighSkyBg(leadNoseRow, h, skyTop, skyMid, skyGlow);
                SetHolidayCell(canvas, leadNoseRow, leadNoseCol, (noseTw > 1.0) ? '\u2726' : '\u25CF', rudolphRed, noseBg);
            }
        }
    }
}
