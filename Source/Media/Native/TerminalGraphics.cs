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

    internal static class UnixTerminalNative {
        internal const int STDIN_FILENO = 0;
        internal const int STDOUT_FILENO = 1;
        internal const int TCSANOW = 0;
        internal const short POLLIN = 0x0001;
        internal const int EINTR = 4;
        internal const int TermiosBufferSize = 128;

        [StructLayout(LayoutKind.Sequential)]
        internal struct PollFd {
            public int fd;
            public short events;
            public short revents;
        }

        private static class LinuxNative {
            [DllImport("libc", SetLastError = true)]
            internal static extern int isatty(int fd);

            [DllImport("libc", SetLastError = true)]
            internal static extern int tcgetattr(int fd, [Out] byte[] termios_p);

            [DllImport("libc", SetLastError = true)]
            internal static extern int tcsetattr(int fd, int optional_actions, [In] byte[] termios_p);

            [DllImport("libc", SetLastError = true)]
            internal static extern void cfmakeraw([In, Out] byte[] termios_p);

            [DllImport("libc", SetLastError = true)]
            internal static extern int poll(ref PollFd fds, UIntPtr nfds, int timeout);

            [DllImport("libc", SetLastError = true)]
            internal static extern IntPtr read(int fd, [Out] byte[] buf, UIntPtr count);
        }

        private static class MacOsNative {
            [DllImport("/usr/lib/libSystem.dylib", SetLastError = true)]
            internal static extern int isatty(int fd);

            [DllImport("/usr/lib/libSystem.dylib", SetLastError = true)]
            internal static extern int tcgetattr(int fd, [Out] byte[] termios_p);

            [DllImport("/usr/lib/libSystem.dylib", SetLastError = true)]
            internal static extern int tcsetattr(int fd, int optional_actions, [In] byte[] termios_p);

            [DllImport("/usr/lib/libSystem.dylib", SetLastError = true)]
            internal static extern void cfmakeraw([In, Out] byte[] termios_p);

            [DllImport("/usr/lib/libSystem.dylib", SetLastError = true)]
            internal static extern int poll(ref PollFd fds, uint nfds, int timeout);

            [DllImport("/usr/lib/libSystem.dylib", SetLastError = true)]
            internal static extern IntPtr read(int fd, [Out] byte[] buf, UIntPtr count);
        }

        internal static bool IsATty(int fd) {
            return RuntimeInformation.IsOSPlatform(OSPlatform.OSX)
                ? (MacOsNative.isatty(fd) == 1)
                : (LinuxNative.isatty(fd) == 1);
        }

        internal static bool TcGetAttr(int fd, byte[] termiosBuf) {
            return RuntimeInformation.IsOSPlatform(OSPlatform.OSX)
                ? (MacOsNative.tcgetattr(fd, termiosBuf) == 0)
                : (LinuxNative.tcgetattr(fd, termiosBuf) == 0);
        }

        internal static bool TcSetAttr(int fd, int optionalActions, byte[] termiosBuf) {
            return RuntimeInformation.IsOSPlatform(OSPlatform.OSX)
                ? (MacOsNative.tcsetattr(fd, optionalActions, termiosBuf) == 0)
                : (LinuxNative.tcsetattr(fd, optionalActions, termiosBuf) == 0);
        }

        internal static void CfMakeRaw(byte[] termiosBuf) {
            if (RuntimeInformation.IsOSPlatform(OSPlatform.OSX)) {
                MacOsNative.cfmakeraw(termiosBuf);
            } else {
                LinuxNative.cfmakeraw(termiosBuf);
            }
        }

        internal static int Poll(ref PollFd pfd, int timeoutMs) {
            return RuntimeInformation.IsOSPlatform(OSPlatform.OSX)
                ? MacOsNative.poll(ref pfd, 1u, timeoutMs)
                : LinuxNative.poll(ref pfd, (UIntPtr)1, timeoutMs);
        }

        internal static int Read(int fd, byte[] buf, int count) {
            IntPtr rc = RuntimeInformation.IsOSPlatform(OSPlatform.OSX)
                ? MacOsNative.read(fd, buf, (UIntPtr)count)
                : LinuxNative.read(fd, buf, (UIntPtr)count);
            return unchecked((int)rc.ToInt64());
        }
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

        public static bool DetectUseAsciiGlyphFallback() {
            return DetectUseAsciiGlyphFallbackForEnvironment(
                RuntimeInformation.IsOSPlatform(OSPlatform.Windows),
                Environment.GetEnvironmentVariable("TERM"),
                Environment.GetEnvironmentVariable("LC_ALL"),
                Environment.GetEnvironmentVariable("LC_CTYPE"),
                Environment.GetEnvironmentVariable("LANG")
            );
        }

        public static bool DetectUseAsciiGlyphFallbackForEnvironment(bool isWindows, string term, string lcAll, string lcCtype, string lang) {
            if (isWindows) {
                return false;
            }

            string t = (term ?? string.Empty).Trim().ToLowerInvariant();
            if (t == "linux" || t.StartsWith("linux-", StringComparison.Ordinal) ||
                t == "vt100" || t.StartsWith("vt100-", StringComparison.Ordinal) ||
                t == "vt102" || t == "vt220" || t.StartsWith("vt220-", StringComparison.Ordinal) ||
                t == "dumb" || t == "ansi" || t == "cons25") {
                return true;
            }

            string locale = !string.IsNullOrWhiteSpace(lcAll)
                ? lcAll.Trim()
                : (!string.IsNullOrWhiteSpace(lcCtype) ? lcCtype.Trim() : (lang ?? string.Empty).Trim());
            if (!string.IsNullOrEmpty(locale)) {
                if (string.Equals(locale, "C", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(locale, "POSIX", StringComparison.OrdinalIgnoreCase) ||
                    (locale.IndexOf("utf-8", StringComparison.OrdinalIgnoreCase) < 0 &&
                     locale.IndexOf("utf8", StringComparison.OrdinalIgnoreCase) < 0)) {
                    return true;
                }
            }

            return false;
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
            if (!UnixTerminalNative.IsATty(UnixTerminalNative.STDIN_FILENO) ||
                !UnixTerminalNative.IsATty(UnixTerminalNative.STDOUT_FILENO)) {
                return fallback;
            }

            byte[] origTermios = new byte[UnixTerminalNative.TermiosBufferSize];
            if (!UnixTerminalNative.TcGetAttr(UnixTerminalNative.STDIN_FILENO, origTermios)) {
                return fallback;
            }

            byte[] rawTermios = new byte[UnixTerminalNative.TermiosBufferSize];
            Buffer.BlockCopy(origTermios, 0, rawTermios, 0, UnixTerminalNative.TermiosBufferSize);
            UnixTerminalNative.CfMakeRaw(rawTermios);

            bool rawApplied = false;
            try {
                if (!UnixTerminalNative.TcSetAttr(UnixTerminalNative.STDIN_FILENO, UnixTerminalNative.TCSANOW, rawTermios)) {
                    return fallback;
                }
                rawApplied = true;

                byte[] readBuf = new byte[256];
                for (int drainIter = 0; drainIter < 16; drainIter++) {
                    UnixTerminalNative.PollFd drainPfd = new UnixTerminalNative.PollFd {
                        fd = UnixTerminalNative.STDIN_FILENO,
                        events = UnixTerminalNative.POLLIN
                    };
                    if (UnixTerminalNative.Poll(ref drainPfd, 0) > 0 &&
                        (drainPfd.revents & UnixTerminalNative.POLLIN) != 0) {
                        int drained = UnixTerminalNative.Read(UnixTerminalNative.STDIN_FILENO, readBuf, readBuf.Length);
                        if (drained <= 0) {
                            break;
                        }
                    } else {
                        break;
                    }
                }

                Stream outStream = Console.OpenStandardOutput();
                byte[] probeBytes = Encoding.ASCII.GetBytes(ProbeSequence);
                outStream.Write(probeBytes, 0, probeBytes.Length);
                outStream.Flush();

                const int ProbeTimeoutMs = 250;
                StringBuilder sb = new StringBuilder(256);
                Stopwatch sw = Stopwatch.StartNew();
                bool sawDa1 = false;

                while (!sawDa1) {
                    int remainingMs = ProbeTimeoutMs - (int)sw.ElapsedMilliseconds;
                    if (remainingMs <= 0) {
                        break;
                    }

                    UnixTerminalNative.PollFd pfd = new UnixTerminalNative.PollFd {
                        fd = UnixTerminalNative.STDIN_FILENO,
                        events = UnixTerminalNative.POLLIN
                    };
                    int pollRc = UnixTerminalNative.Poll(ref pfd, remainingMs);
                    if (pollRc < 0) {
                        if (Marshal.GetLastWin32Error() == UnixTerminalNative.EINTR) {
                            continue;
                        }
                        break;
                    }
                    if (pollRc == 0) {
                        break;
                    }
                    if ((pfd.revents & UnixTerminalNative.POLLIN) == 0) {
                        break;
                    }

                    int n = UnixTerminalNative.Read(UnixTerminalNative.STDIN_FILENO, readBuf, readBuf.Length);
                    if (n > 0) {
                        for (int i = 0; i < n; i++) {
                            sb.Append((char)readBuf[i]);
                        }
                        string current = sb.ToString();
                        int daIdx = current.IndexOf("\x1b[?", StringComparison.Ordinal);
                        if (daIdx >= 0 && current.IndexOf('c', daIdx + 3) >= 0) {
                            sawDa1 = true;
                        }
                    } else if (n < 0 && Marshal.GetLastWin32Error() == UnixTerminalNative.EINTR) {
                        continue;
                    } else {
                        break;
                    }
                }

                return ParseProbeResponse(sb.ToString());
            } finally {
                if (rawApplied) {
                    UnixTerminalNative.TcSetAttr(UnixTerminalNative.STDIN_FILENO, UnixTerminalNative.TCSANOW, origTermios);
                }
            }
        }
    }
}
