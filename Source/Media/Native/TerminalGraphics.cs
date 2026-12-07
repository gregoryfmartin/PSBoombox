using System;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
using System.Threading;

namespace PSBoombox {
    internal static class Win32ConsoleNative {
        internal const int STD_INPUT_HANDLE = -10;
        internal const int STD_OUTPUT_HANDLE = -11;
        internal static readonly IntPtr InvalidHandle = new IntPtr(-1);

        [StructLayout(LayoutKind.Explicit, Size = 20)]
        internal struct ConsoleInputRecord {
            [FieldOffset(0)]  public ushort EventType;
            [FieldOffset(4)]  public int bKeyDown;
            [FieldOffset(8)]  public ushort wRepeatCount;
            [FieldOffset(10)] public ushort wVirtualKeyCode;
            [FieldOffset(12)] public ushort wVirtualScanCode;
            [FieldOffset(14)] public char UnicodeChar;
            [FieldOffset(16)] public uint dwControlKeyState;
        }

        [DllImport("kernel32.dll", SetLastError = true)]
        internal static extern IntPtr GetStdHandle(int nStdHandle);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        internal static extern bool WriteConsoleW(
            IntPtr hConsoleOutput,
            char[] lpBuffer,
            uint nNumberOfCharsToWrite,
            out uint lpNumberOfCharsWritten,
            IntPtr lpReserved
        );

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        internal static extern bool GetConsoleMode(IntPtr hConsoleHandle, out uint lpMode);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        internal static extern bool SetConsoleMode(IntPtr hConsoleHandle, uint dwMode);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        internal static extern bool FlushConsoleInputBuffer(IntPtr hConsoleInput);

        [DllImport("kernel32.dll", SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        internal static extern bool GetNumberOfConsoleInputEvents(IntPtr hConsoleInput, out uint lpcNumberOfEvents);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        internal static extern bool ReadConsoleInputW(
            IntPtr hConsoleInput,
            [Out] ConsoleInputRecord[] lpBuffer,
            uint nLength,
            out uint lpNumberOfEventsRead
        );
    }

    public sealed class TerminalGraphicsCapabilities {
        public string Protocol { get; set; }
        public int CellWidthPx { get; set; }
        public int CellHeightPx { get; set; }
        public bool SupportsKgp { get; set; }
        public bool SupportsSixel { get; set; }
        public string RawProbeResponse { get; set; }
    }

    public sealed class NativeTerminalGraphics {
        private const string ProbeSequence = "\x1b_Gi=31,s=1,v=1,a=q,t=d,f=24;AAAA\x1b\\\x1b[16t\x1b[c";

        private static readonly string[] KnownTrueColorTermPrograms = new string[] {
            "iTerm.app",
            "WezTerm",
            "ghostty",
            "kitty",
            "vscode",
            "Alacritty",
            "Hyper",
            "WarpTerminal"
        };

        public static bool DetectUse256ColorFallback() {
            if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) {
                return false;
            }

            string colorTerm = Environment.GetEnvironmentVariable("COLORTERM") ?? string.Empty;
            if (colorTerm.IndexOf("truecolor", StringComparison.OrdinalIgnoreCase) >= 0 ||
                colorTerm.IndexOf("24bit", StringComparison.OrdinalIgnoreCase) >= 0) {
                return false;
            }

            string termProgram = Environment.GetEnvironmentVariable("TERM_PROGRAM") ?? string.Empty;
            if (string.Equals(termProgram, "Apple_Terminal", StringComparison.OrdinalIgnoreCase)) {
                return true;
            }

            for (int i = 0; i < KnownTrueColorTermPrograms.Length; i++) {
                if (string.Equals(termProgram, KnownTrueColorTermPrograms[i], StringComparison.OrdinalIgnoreCase)) {
                    return false;
                }
            }

            return true;
        }

        public static TerminalGraphicsCapabilities ParseProbeResponse(string raw) {
            TerminalGraphicsCapabilities caps = new TerminalGraphicsCapabilities {
                Protocol = "HalfBlock",
                CellWidthPx = 8,
                CellHeightPx = 16,
                SupportsKgp = false,
                SupportsSixel = false,
                RawProbeResponse = raw ?? string.Empty
            };

            if (string.IsNullOrEmpty(raw)) {
                return caps;
            }

            if (raw.Contains("\x1b_Gi=31") && raw.Contains("OK")) {
                caps.SupportsKgp = true;
            }

            Match cellMatch = Regex.Match(raw, @"\x1b\[6;(\d+);(\d+)t");
            if (cellMatch.Success) {
                int ch;
                int cw;
                if (int.TryParse(cellMatch.Groups[1].Value, out ch) && ch >= 6 && ch <= 96) {
                    caps.CellHeightPx = ch;
                }
                if (int.TryParse(cellMatch.Groups[2].Value, out cw) && cw >= 4 && cw <= 64) {
                    caps.CellWidthPx = cw;
                }
            }

            Match daMatch = Regex.Match(raw, @"\x1b\[\?([0-9;]+)c");
            if (daMatch.Success) {
                string[] attrs = daMatch.Groups[1].Value.Split(';');
                for (int i = 0; i < attrs.Length; i++) {
                    if (attrs[i] == "4") {
                        caps.SupportsSixel = true;
                        break;
                    }
                }
            }

            if (caps.SupportsKgp) {
                caps.Protocol = "KittyGraphics";
            } else if (caps.SupportsSixel) {
                caps.Protocol = "Sixel";
            } else {
                caps.Protocol = "HalfBlock";
            }

            return caps;
        }

        public static TerminalGraphicsCapabilities ProbeCapabilities() {
            TerminalGraphicsCapabilities fallback = new TerminalGraphicsCapabilities {
                Protocol = "HalfBlock",
                CellWidthPx = 8,
                CellHeightPx = 16,
                SupportsKgp = false,
                SupportsSixel = false,
                RawProbeResponse = string.Empty
            };

            try {
                if (Console.IsInputRedirected || Console.IsOutputRedirected) {
                    return fallback;
                }

                if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows)) {
                    return ProbeCapabilitiesWindows(fallback);
                }

                return ProbeCapabilitiesUnix(fallback);
            } catch {
                return fallback;
            }
        }

        private static TerminalGraphicsCapabilities ProbeCapabilitiesWindows(TerminalGraphicsCapabilities fallback) {
            IntPtr hOut = Win32ConsoleNative.GetStdHandle(Win32ConsoleNative.STD_OUTPUT_HANDLE);
            IntPtr hIn = Win32ConsoleNative.GetStdHandle(Win32ConsoleNative.STD_INPUT_HANDLE);
            if (hOut == IntPtr.Zero || hOut == Win32ConsoleNative.InvalidHandle ||
                hIn == IntPtr.Zero || hIn == Win32ConsoleNative.InvalidHandle) {
                return fallback;
            }

            uint origOutMode = 0;
            uint origInMode = 0;
            bool hasOutMode = Win32ConsoleNative.GetConsoleMode(hOut, out origOutMode);
            bool hasInMode = Win32ConsoleNative.GetConsoleMode(hIn, out origInMode);

            try {
                if (hasOutMode) {
                    Win32ConsoleNative.SetConsoleMode(hOut, origOutMode | 0x0004u);
                }
                if (hasInMode) {
                    uint newIn = (origInMode | 0x0200u) & ~(0x0001u | 0x0002u | 0x0004u);
                    Win32ConsoleNative.SetConsoleMode(hIn, newIn);
                }

                Win32ConsoleNative.FlushConsoleInputBuffer(hIn);

                char[] buf = ProbeSequence.ToCharArray();
                uint written;
                Win32ConsoleNative.WriteConsoleW(hOut, buf, (uint)buf.Length, out written, IntPtr.Zero);

                StringBuilder sb = new StringBuilder(256);
                Win32ConsoleNative.ConsoleInputRecord[] records = new Win32ConsoleNative.ConsoleInputRecord[64];
                long deadlineTicks = DateTime.UtcNow.AddMilliseconds(250).Ticks;
                bool sawDa1 = false;

                while (DateTime.UtcNow.Ticks < deadlineTicks && !sawDa1) {
                    uint pending = 0;
                    if (Win32ConsoleNative.GetNumberOfConsoleInputEvents(hIn, out pending) && pending > 0) {
                        uint toRead = Math.Min(pending, (uint)records.Length);
                        uint numRead = 0;
                        if (Win32ConsoleNative.ReadConsoleInputW(hIn, records, toRead, out numRead) && numRead > 0) {
                            for (uint i = 0; i < numRead; i++) {
                                if (records[i].EventType == 1 && records[i].bKeyDown != 0 && records[i].UnicodeChar != '\0') {
                                    char ch = records[i].UnicodeChar;
                                    sb.Append(ch);
                                    if (ch == 'c' && sb.ToString().Contains("\x1b[?")) {
                                        sawDa1 = true;
                                    }
                                }
                            }
                        }
                    } else {
                        Thread.Sleep(5);
                    }
                }

                return ParseProbeResponse(sb.ToString());
            } finally {
                if (hasOutMode) {
                    Win32ConsoleNative.SetConsoleMode(hOut, origOutMode);
                }
                if (hasInMode) {
                    Win32ConsoleNative.SetConsoleMode(hIn, origInMode);
                }
            }
        }

        private static TerminalGraphicsCapabilities ProbeCapabilitiesUnix(TerminalGraphicsCapabilities fallback) {
            string savedMode;
            if (!RunStty(new string[] { "-g" }, out savedMode)) {
                return fallback;
            }
            savedMode = savedMode.Trim();
            if (string.IsNullOrEmpty(savedMode)) {
                return fallback;
            }

            try {
                string ignored;
                if (!RunStty(new string[] { "raw", "-echo", "min", "0", "time", "2" }, out ignored)) {
                    return fallback;
                }

                Stream outStream = Console.OpenStandardOutput();
                byte[] probeBytes = Encoding.ASCII.GetBytes(ProbeSequence);
                outStream.Write(probeBytes, 0, probeBytes.Length);
                outStream.Flush();

                Stream inStream = Console.OpenStandardInput();
                byte[] readBuf = new byte[256];
                StringBuilder sb = new StringBuilder(256);
                Stopwatch sw = Stopwatch.StartNew();
                bool sawDa1 = false;

                while (sw.ElapsedMilliseconds < 250 && !sawDa1) {
                    int n = inStream.Read(readBuf, 0, readBuf.Length);
                    if (n > 0) {
                        for (int i = 0; i < n; i++) {
                            char ch = (char)readBuf[i];
                            sb.Append(ch);
                            if (ch == 'c' && sb.ToString().Contains("\x1b[?")) {
                                sawDa1 = true;
                            }
                        }
                    } else {
                        if (sw.ElapsedMilliseconds >= 180) {
                            break;
                        }
                        Thread.Sleep(5);
                    }
                }

                return ParseProbeResponse(sb.ToString());
            } finally {
                string restoreIgnored;
                RunStty(new string[] { savedMode }, out restoreIgnored);
            }
        }

        private static bool RunStty(string[] args, out string stdout) {
            stdout = string.Empty;
            try {
                ProcessStartInfo psi = new ProcessStartInfo {
                    FileName = "stty",
                    UseShellExecute = false,
                    RedirectStandardInput = false,
                    RedirectStandardOutput = true,
                    RedirectStandardError = true,
                    CreateNoWindow = true
                };
                for (int i = 0; i < args.Length; i++) {
                    psi.ArgumentList.Add(args[i]);
                }
                using (Process proc = Process.Start(psi)) {
                    if (proc == null) {
                        return false;
                    }
                    stdout = proc.StandardOutput.ReadToEnd();
                    if (!proc.WaitForExit(1000)) {
                        try { proc.Kill(); } catch { }
                        return false;
                    }
                    return proc.ExitCode == 0;
                }
            } catch {
                return false;
            }
        }
    }
}
