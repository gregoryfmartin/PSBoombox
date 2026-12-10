using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

namespace PSBoombox {
    public sealed class NativeVisualizerCanvas {
        private static readonly int[] XtermCubeLevels = new int[] { 0, 95, 135, 175, 215, 255 };

        public static bool Use256ColorFallback = false;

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
        private bool _lastUse256Color;
        private readonly char[] _consoleChunk = new char[16384];
        private byte[] _utf8Buffer = new byte[32768];
        private Stream _unixStdout;
        private readonly StringBuilder _sb = new StringBuilder(16384);
        private readonly Dictionary<int, string> _fgCache = new Dictionary<int, string>();
        private readonly Dictionary<int, string> _bgCache = new Dictionary<int, string>();

        public NativeVisualizerCanvas(int width, int height, int topRow, int leftCol) {
            Initialize(width, height, topRow, leftCol);
        }

        private static int NearestCubeIndex(int c) {
            if (c < 48) return 0;
            if (c < 115) return 1;
            if (c < 155) return 2;
            if (c < 195) return 3;
            if (c < 235) return 4;
            return 5;
        }

        public static int RgbToXterm256(int r, int g, int b) {
            int crIn = Math.Clamp(r, 0, 255);
            int cgIn = Math.Clamp(g, 0, 255);
            int cbIn = Math.Clamp(b, 0, 255);

            int ri = NearestCubeIndex(crIn);
            int gi = NearestCubeIndex(cgIn);
            int bi = NearestCubeIndex(cbIn);

            int cr = XtermCubeLevels[ri];
            int cg = XtermCubeLevels[gi];
            int cb = XtermCubeLevels[bi];
            int cubeIdx = 16 + (36 * ri) + (6 * gi) + bi;
            int drC = crIn - cr;
            int dgC = cgIn - cg;
            int dbC = cbIn - cb;
            int cubeDist = (drC * drC) + (dgC * dgC) + (dbC * dbC);

            double grayAvg = (crIn + cgIn + cbIn) / 3.0;
            int grayStep = Math.Clamp((int)Math.Round((grayAvg - 8.0) / 10.0), 0, 23);
            int gv = 8 + (10 * grayStep);
            int drG = crIn - gv;
            int dgG = cgIn - gv;
            int dbG = cbIn - gv;
            int grayDist = (drG * drG) + (dgG * dgG) + (dbG * dbG);

            return (grayDist < cubeDist) ? (232 + grayStep) : cubeIdx;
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

            _lastUse256Color = Use256ColorFallback;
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
            bool use256 = Use256ColorFallback;
            int cacheKey = use256 ? ((rgb & 0x00FFFFFF) | 0x01000000) : (rgb & 0x00FFFFFF);
            string cached;
            if (!_fgCache.TryGetValue(cacheKey, out cached)) {
                int r = (rgb >> 16) & 0xFF;
                int g = (rgb >> 8) & 0xFF;
                int b = rgb & 0xFF;
                if (use256) {
                    cached = "\u001b[38;5;" + RgbToXterm256(r, g, b) + "m";
                } else {
                    cached = "\u001b[38;2;" + r + ";" + g + ";" + b + "m";
                }
                _fgCache[cacheKey] = cached;
            }
            return cached;
        }

        private string GetBgAnsi(int rgb) {
            bool use256 = Use256ColorFallback;
            int cacheKey = use256 ? ((rgb & 0x00FFFFFF) | 0x01000000) : (rgb & 0x00FFFFFF);
            string cached;
            if (!_bgCache.TryGetValue(cacheKey, out cached)) {
                int r = (rgb >> 16) & 0xFF;
                int g = (rgb >> 8) & 0xFF;
                int b = rgb & 0xFF;
                if (use256) {
                    cached = "\u001b[48;5;" + RgbToXterm256(r, g, b) + "m";
                } else {
                    cached = "\u001b[48;2;" + r + ";" + g + ";" + b + "m";
                }
                _bgCache[cacheKey] = cached;
            }
            return cached;
        }

        public string BuildDiffAnsi(bool wrapSync, string trailingAnsi) {
            _sb.Clear();
            if (wrapSync) {
                _sb.Append("\u001b[?2026h");
            }

            if (_lastUse256Color != Use256ColorFallback) {
                _lastUse256Color = Use256ColorFallback;
                ForceFullRedraw = true;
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

            if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) {
                IntPtr hOut = Win32ConsoleNative.GetStdHandle(Win32ConsoleNative.STD_OUTPUT_HANDLE);
                if (hOut == IntPtr.Zero || hOut == Win32ConsoleNative.InvalidHandle) {
                    return false;
                }

                int offset = 0;
                int total = text.Length;

                while (offset < total) {
                    int chunkLen = Math.Min(_consoleChunk.Length, total - offset);
                    text.CopyTo(offset, _consoleChunk, 0, chunkLen);
                    uint written;
                    if (!Win32ConsoleNative.WriteConsoleW(hOut, _consoleChunk, (uint)chunkLen, out written, IntPtr.Zero) || written == 0) {
                        return false;
                    }
                    offset += (int)written;
                }

                return true;
            }

            if (Console.IsOutputRedirected) {
                return false;
            }

            try {
                if (_unixStdout == null) {
                    _unixStdout = Console.OpenStandardOutput();
                }
                int maxBytes = Encoding.UTF8.GetMaxByteCount(text.Length);
                if (_utf8Buffer.Length < maxBytes) {
                    _utf8Buffer = new byte[Math.Max(maxBytes, _utf8Buffer.Length * 2)];
                }
                int byteCount = Encoding.UTF8.GetBytes(text, 0, text.Length, _utf8Buffer, 0);
                _unixStdout.Write(_utf8Buffer, 0, byteCount);
                _unixStdout.Flush();
                return true;
            } catch {
                return false;
            }
        }
    }

    public sealed partial class NativeVisualizerRenderer {
        public static volatile bool UseAsciiFallback;

        private static readonly char[] SubBlocks = new char[] {
            '\u2581', '\u2582', '\u2583', '\u2584', '\u2585', '\u2586', '\u2587', '\u2588'
        };

        private static readonly char[] AsciiSubBlocks = new char[] {
            '.', ':', '-', '=', '+', '*', '#', '@'
        };

        private static readonly char[] DensityGlyphs = new char[] {
            ' ', '\u00B7', '\u2591', '\u2592', '\u2593', '\u2588'
        };

        private static readonly char[] AsciiDensityGlyphs = new char[] {
            ' ', '.', ':', '=', '#', '@'
        };

        private static char MapBrailleMaskToAscii(int mask) {
            bool top = (mask & 0x09) != 0;
            bool upMid = (mask & 0x12) != 0;
            bool loMid = (mask & 0x24) != 0;
            bool bot = (mask & 0xC0) != 0;

            if (top && bot) {
                return '|';
            }
            if (top && !upMid && !loMid) {
                return '\'';
            }
            if (bot && !upMid && !loMid) {
                return ',';
            }
            if (top && upMid) {
                return '^';
            }
            if (bot && loMid) {
                return '_';
            }
            if (upMid && loMid) {
                return '=';
            }
            return '-';
        }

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
            ResetHolidayState();
            ResetSeasonalState();
        }

        partial void ResetHolidayState();

        partial void ResetSeasonalState();

        private static void SetSceneCell(NativeVisualizerCanvas canvas, int row, int col, char glyph, int fgRgb, int bgRgb) {
            if (UseAsciiFallback) {
                switch (glyph) {
                    case '\u2588': glyph = (fgRgb == bgRgb) ? ' ' : '#'; break;
                    case '\u2593': glyph = '@'; break;
                    case '\u2592': glyph = '='; break;
                    case '\u2591': glyph = ':'; break;
                    case '\u2584': glyph = '_'; break;
                    case '\u2580': glyph = '^'; break;
                    case '\u2500': glyph = '-'; break;
                    case '\u2502': glyph = '|'; break;
                    case '\u2605': glyph = '*'; break;
                    case '\u2726': glyph = '+'; break;
                    case '\u2736': glyph = '*'; break;
                    case '\u25CF': glyph = 'o'; break;
                    case '\u25CB': glyph = 'o'; break;
                    case '\u25CE': glyph = 'O'; break;
                    case '\u2022': glyph = '*'; break;
                    case '\u00B7': glyph = '.'; break;
                    case '\u273F': glyph = '*'; break;
                    case '\u2740': glyph = '*'; break;
                    case '\u2741': glyph = '*'; break;
                    case '\u2248': glyph = '~'; break;
                    case '\u2571': glyph = '/'; break;
                    case '\u2572': glyph = '\\'; break;
                    default:
                        if (glyph > '\u007F') {
                            glyph = '*';
                        }
                        break;
                }
            }
            canvas.SetCell(row, col, glyph, fgRgb, bgRgb);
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

                char fullGlyph = UseAsciiFallback ? '#' : '\u2588';
                char peakGlyph = UseAsciiFallback ? '_' : '\u2581';
                char[] blockRamp = UseAsciiFallback ? AsciiSubBlocks : SubBlocks;

                for (int r = 0; r < fullRows; r++) {
                    int rowIdx = (h - 1) - r;
                    double heightT = (r + 0.5) / Math.Max(1, h);
                    int clr = PickPalette(palette, heightT);

                    for (int dx = 0; dx < barWidth; dx++) {
                        canvas.SetCell(rowIdx, colBase + dx, fullGlyph, clr, -1);
                    }
                }

                if (fullRows < h && subIdx >= 0) {
                    int topRow = (h - 1) - fullRows;
                    double heightT = (fullRows + 0.5) / Math.Max(1, h);
                    int clr = PickPalette(palette, heightT);
                    char tipGlyph = blockRamp[Math.Clamp(subIdx, 0, 7)];

                    for (int dx = 0; dx < barWidth; dx++) {
                        canvas.SetCell(topRow, colBase + dx, tipGlyph, clr, -1);
                    }
                }

                if (_peakLevels[b] > 0.03) {
                    int peakRow = Math.Clamp((h - 1) - (int)Math.Round(_peakLevels[b] * (h - 1)), 0, h - 1);

                    for (int dx = 0; dx < barWidth; dx++) {
                        canvas.SetCell(peakRow, colBase + dx, peakGlyph, safePeakColor, -1);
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
            char axisGlyph = UseAsciiFallback ? '-' : '\u2500';
            char fullGlyph = UseAsciiFallback ? '#' : '\u2588';
            char upTipGlyph = UseAsciiFallback ? '.' : '\u2584';
            char downTipGlyph = UseAsciiFallback ? '\'' : '\u2580';

            for (int c = 0; c < w; c++) {
                canvas.SetCell(midRow, c, axisGlyph, safeAxis, -1);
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
                            canvas.SetCell(upRow, colBase + dx, fullGlyph, clr, -1);
                        }
                        if (downRow < h) {
                            canvas.SetCell(downRow, colBase + dx, fullGlyph, clr, -1);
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
                            canvas.SetCell(upTip, colBase + dx, upTipGlyph, clr, -1);
                        }
                        if (downTip < h) {
                            canvas.SetCell(downTip, colBase + dx, downTipGlyph, clr, -1);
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

            char axisGlyph = UseAsciiFallback ? '-' : '\u2500';
            for (int r = 0; r < h; r++) {
                int rowBase = r * w;
                for (int c = 0; c < w; c++) {
                    int mask = _maskBuffer[rowBase + c];
                    if (mask != 0) {
                        char waveGlyph = UseAsciiFallback ? MapBrailleMaskToAscii(mask) : (char)(0x2800 + mask);
                        canvas.SetCell(r, c, waveGlyph, _colColors[c], -1);
                    } else if (r == midRow) {
                        canvas.SetCell(r, c, axisGlyph, safeAxis, -1);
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

            char[] densityRamp = UseAsciiFallback ? AsciiDensityGlyphs : DensityGlyphs;
            int total = w * h;
            double ringFreq = 10.0 + (bass * 6.0);
            double rayPhase = _phase * 0.45;
            double glyphScale = densityRamp.Length - 0.01;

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

                canvas.CurrChar[idx] = densityRamp[glyphIdx];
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

                    if (UseAsciiFallback) {
                        canvas.SetCell(r, c, ' ', -1, PickPalette(palette, Math.Max(topV, botV)));
                    } else {
                        canvas.SetCell(r, c, '\u2580', PickPalette(palette, topV), PickPalette(palette, botV));
                    }
                }
            }
        }
    }
}
