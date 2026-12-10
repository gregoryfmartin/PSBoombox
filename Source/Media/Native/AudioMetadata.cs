using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

namespace PSBoombox {
    public sealed class AudioTrackMetadata {
        public string Title { get; set; }
        public string Artist { get; set; }
        public string Album { get; set; }
        public string Genre { get; set; }
        public int TrackNumber { get; set; }
        public int Year { get; set; }
        public bool HasMetadata { get; set; }
    }

    public static class NativeAudioMetadata {
        [StructLayout(LayoutKind.Sequential)]
        private struct PROPERTYKEY {
            public Guid fmtid;
            public uint pid;
        }

        [StructLayout(LayoutKind.Explicit, Size = 24)]
        private struct ShellPropVariant {
            [FieldOffset(0)]
            public ushort vt;

            [FieldOffset(8)]
            public IntPtr ptrVal;

            [FieldOffset(8)]
            public uint uintVal;

            [FieldOffset(8)]
            public int intVal;

            [FieldOffset(8)]
            public ushort ushortVal;

            [FieldOffset(8)]
            public short shortVal;

            [FieldOffset(8)]
            public uint vecCount;

            [FieldOffset(16)]
            public IntPtr vecPtr;
        }

        [ComImport]
        [Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99")]
        [InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
        private interface IPropertyStore {
            [PreserveSig]
            int GetCount(out uint cProps);

            [PreserveSig]
            int GetAt(uint iProp, out PROPERTYKEY pkey);

            [PreserveSig]
            int GetValue(ref PROPERTYKEY key, out ShellPropVariant pv);

            [PreserveSig]
            int SetValue(ref PROPERTYKEY key, ref ShellPropVariant propvar);

            [PreserveSig]
            int Commit();
        }

        [DllImport("shell32.dll", CharSet = CharSet.Unicode, PreserveSig = true)]
        private static extern int SHGetPropertyStoreFromParsingName(
            string pszPath,
            IntPtr pbc,
            uint flags,
            ref Guid riid,
            out IPropertyStore ppv
        );

        [DllImport("ole32.dll", PreserveSig = true)]
        private static extern int PropVariantClear(ref ShellPropVariant pvar);

        private static readonly Guid IidPropertyStore = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
        private static PROPERTYKEY PkeyTitle = new PROPERTYKEY { fmtid = new Guid("F29F85E0-4FF9-1068-AB91-08002B27B3D9"), pid = 2 };
        private static PROPERTYKEY PkeyArtist = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 2 };
        private static PROPERTYKEY PkeyAlbumArtist = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 13 };
        private static PROPERTYKEY PkeyAlbumTitle = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 4 };
        private static PROPERTYKEY PkeyYear = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 5 };
        private static PROPERTYKEY PkeyTrackNumber = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 7 };
        private static PROPERTYKEY PkeyGenre = new PROPERTYKEY { fmtid = new Guid("56A3372E-CE9C-11D2-9F0E-006097C686F6"), pid = 11 };

        private static readonly Guid AsfHeaderGuid = new Guid("75B22630-668E-11CF-A6D9-00AA0062CE6C");
        private static readonly Guid AsfContentDescriptionGuid = new Guid("75B22633-668E-11CF-A6D9-00AA0062CE6C");
        private static readonly Guid AsfExtendedContentDescriptionGuid = new Guid("D2D0A440-E307-11D2-97F0-00A0C95EA850");

        private const uint FourCcMoov = 0x6D6F6F76u; // moov
        private const uint FourCcUdta = 0x75647461u; // udta
        private const uint FourCcMeta = 0x6D657461u; // meta
        private const uint FourCcHdlr = 0x68646C72u; // hdlr
        private const uint FourCcIlst = 0x696C7374u; // ilst
        private const uint FourCcData = 0x64617461u; // data
        private const uint FourCcNam  = 0xA96E616Du; // ©nam
        private const uint FourCcArt  = 0xA9415254u; // ©ART
        private const uint FourCcAart = 0x61415254u; // aART
        private const uint FourCcAlb  = 0xA9616C62u; // ©alb
        private const uint FourCcDay  = 0xA9646179u; // ©day
        private const uint FourCcGen  = 0xA967656Eu; // ©gen
        private const uint FourCcGnre = 0x676E7265u; // gnre
        private const uint FourCcTrkn = 0x74726B6Eu; // trkn

        private const uint EbmlIdSegment    = 0x18538067u;
        private const uint EbmlIdSeekHead   = 0x114D9B74u;
        private const uint EbmlIdSeek       = 0x4DBBu;
        private const uint EbmlIdSeekId     = 0x53ABu;
        private const uint EbmlIdSeekPos    = 0x53ACu;
        private const uint EbmlIdTags       = 0x1254C367u;
        private const uint EbmlIdTag        = 0x7373u;
        private const uint EbmlIdSimpleTag  = 0x67C8u;
        private const uint EbmlIdTagName    = 0x45A3u;
        private const uint EbmlIdTagString  = 0x4487u;
        private const uint EbmlIdCluster    = 0x1F43B675u;

        private static readonly string[] Id3v1Genres = new string[] {
            "Blues", "Classic Rock", "Country", "Dance", "Disco", "Funk", "Grunge", "Hip-Hop",
            "Jazz", "Metal", "New Age", "Oldies", "Other", "Pop", "R&B", "Rap",
            "Reggae", "Rock", "Techno", "Industrial", "Alternative", "Ska", "Death Metal", "Pranks",
            "Soundtrack", "Euro-Techno", "Ambient", "Trip-Hop", "Vocal", "Jazz+Funk", "Fusion", "Trance",
            "Classical", "Instrumental", "Acid", "House", "Game", "Sound Clip", "Gospel", "Noise",
            "AlternRock", "Bass", "Soul", "Punk", "Space", "Meditative", "Instrumental Pop", "Instrumental Rock",
            "Ethnic", "Gothic", "Darkwave", "Techno-Industrial", "Electronic", "Pop-Folk", "Eurodance", "Dream",
            "Southern Rock", "Comedy", "Cult", "Gangsta", "Top 40", "Christian Rap", "Pop/Funk", "Jungle",
            "Native American", "Cabaret", "New Wave", "Psychedelic", "Rave", "Showtunes", "Trailer", "Lo-Fi",
            "Tribal", "Acid Punk", "Acid Jazz", "Polka", "Retro", "Musical", "Rock & Roll", "Hard Rock",
            "Folk", "Folk-Rock", "National Folk", "Swing", "Fast Fusion", "Bebop", "Latin", "Revival",
            "Celtic", "Bluegrass", "Avantgarde", "Gothic Rock", "Progressive Rock", "Psychedelic Rock", "Symphonic Rock", "Slow Rock",
            "Big Band", "Chorus", "Easy Listening", "Acoustic", "Humour", "Speech", "Chanson", "Opera",
            "Chamber Music", "Sonata", "Symphony", "Booty Bass", "Primus", "Porn Groove", "Satire", "Slow Jam",
            "Club", "Tango", "Samba", "Folklore", "Ballad", "Power Ballad", "Rhythmic Soul", "Freestyle",
            "Duet", "Punk Rock", "Drum Solo", "A capella", "Euro-House", "Dance Hall", "Goa", "Drum & Bass",
            "Club-House", "Hardcore", "Terror", "Indie", "BritPop", "Negerpunk", "Polsk Punk", "Beat",
            "Christian Gangsta Rap", "Heavy Metal", "Black Metal", "Crossover", "Contemporary Christian", "Christian Rock", "Merengue", "Salsa",
            "Thrash Metal", "Anime", "JPop", "Synthpop"
        };

        public static AudioTrackMetadata Read(string filePath) {
            AudioTrackMetadata meta = new AudioTrackMetadata {
                Title = string.Empty,
                Artist = string.Empty,
                Album = string.Empty,
                Genre = string.Empty,
                TrackNumber = 0,
                Year = 0,
                HasMetadata = false
            };

            if (string.IsNullOrWhiteSpace(filePath)) {
                return meta;
            }

            string trimmedPath = filePath.Trim();
            if (trimmedPath.StartsWith("http://", StringComparison.OrdinalIgnoreCase) ||
                trimmedPath.StartsWith("https://", StringComparison.OrdinalIgnoreCase) ||
                !File.Exists(trimmedPath)) {
                return meta;
            }

            string ext = Path.GetExtension(trimmedPath).ToLowerInvariant();

            // RUN PURE-C# BINARY READERS FIRST ACROSS ALL 3 OSES FOR ALL 8 NATIVE FORMATS
            if (ext == ".mp3" || ext == ".aac") {
                TryReadId3(trimmedPath, meta);
            } else if (ext == ".flac") {
                TryReadFlac(trimmedPath, meta);
            } else if (ext == ".wav") {
                TryReadWav(trimmedPath, meta);
            } else if (ext == ".m4a") {
                TryReadMp4(trimmedPath, meta);
            } else if (ext == ".wma") {
                TryReadAsf(trimmedPath, meta);
            } else if (ext == ".mka" || ext == ".weba") {
                TryReadMatroska(trimmedPath, meta);
            } else if (ext == ".ogg" || ext == ".oga" || ext == ".opus") {
                TryReadOgg(trimmedPath, meta);
            }

            // WINDOWS-ONLY SECONDARY FALLBACK WHEN PURE-C# LEAVES CORE FIELDS EMPTY
            if (RuntimeInformation.IsOSPlatform(OSPlatform.Windows) &&
                (string.IsNullOrEmpty(meta.Title) || string.IsNullOrEmpty(meta.Artist) || string.IsNullOrEmpty(meta.Album))) {
                TryReadFromShellPropertyStore(trimmedPath, meta);
            }

            meta.Title = CleanTagValue(meta.Title);
            meta.Artist = CleanTagValue(meta.Artist);
            meta.Album = CleanTagValue(meta.Album);
            meta.Genre = CleanTagValue(meta.Genre);
            meta.HasMetadata = (!string.IsNullOrEmpty(meta.Title) || !string.IsNullOrEmpty(meta.Artist) || !string.IsNullOrEmpty(meta.Album));
            return meta;
        }

        private static string CleanTagValue(string val) {
            if (string.IsNullOrEmpty(val)) {
                return string.Empty;
            }
            StringBuilder sb = new StringBuilder(val.Length);
            bool prevSpace = false;
            for (int i = 0; i < val.Length; i++) {
                char c = val[i];
                if (c == '\0' || c == '\uFEFF') {
                    continue;
                }
                if (c == '\r' || c == '\n' || c == '\t') {
                    if (!prevSpace) {
                        sb.Append(' ');
                        prevSpace = true;
                    }
                    continue;
                }
                if (c < 0x20 || (c >= 0x7F && c <= 0x9F)) {
                    continue;
                }
                sb.Append(c);
                prevSpace = (c == ' ');
            }
            return sb.ToString().Trim();
        }

        private static int ParseLeadingInt(string text) {
            if (string.IsNullOrWhiteSpace(text)) {
                return 0;
            }
            int slashIdx = text.IndexOf('/');
            string token = (slashIdx > 0) ? text.Substring(0, slashIdx) : text;
            int dashIdx = token.IndexOf('-');
            if (dashIdx == 4) {
                token = token.Substring(0, 4);
            }
            int parsed;
            return int.TryParse(token.Trim(), out parsed) ? Math.Max(0, parsed) : 0;
        }

        private static string LookupId3v1Genre(int index) {
            if (index >= 0 && index < Id3v1Genres.Length) {
                return Id3v1Genres[index];
            }
            return string.Empty;
        }

        private static string NormalizeId3Genre(string raw) {
            string cleaned = CleanTagValue(raw);
            if (string.IsNullOrEmpty(cleaned)) {
                return string.Empty;
            }
            if (cleaned.Length >= 3 && cleaned[0] == '(') {
                int closeIdx = cleaned.IndexOf(')');
                if (closeIdx > 1) {
                    string remainder = cleaned.Substring(closeIdx + 1).Trim();
                    if (!string.IsNullOrEmpty(remainder)) {
                        return remainder;
                    }
                    int code;
                    if (int.TryParse(cleaned.Substring(1, closeIdx - 1), out code)) {
                        string mapped = LookupId3v1Genre(code);
                        if (!string.IsNullOrEmpty(mapped)) {
                            return mapped;
                        }
                    }
                }
            } else {
                int pureCode;
                if (int.TryParse(cleaned, out pureCode)) {
                    string mapped = LookupId3v1Genre(pureCode);
                    if (!string.IsNullOrEmpty(mapped)) {
                        return mapped;
                    }
                }
            }
            return cleaned;
        }

        private static byte[] RemoveUnsynchronization(byte[] src, int offset, int length) {
            List<byte> output = new List<byte>(length);
            int end = offset + length;
            for (int i = offset; i < end; i++) {
                byte b = src[i];
                output.Add(b);
                if (b == 0xFF && (i + 1) < end && src[i + 1] == 0x00) {
                    i++;
                }
            }
            return output.ToArray();
        }

        private static void TryReadId3(string filePath, AudioTrackMetadata meta) {
            try {
                using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    ParseId3v2FromStream(fs, 0L, fs.Length, meta);

                    if ((string.IsNullOrEmpty(meta.Title) || string.IsNullOrEmpty(meta.Artist) ||
                         string.IsNullOrEmpty(meta.Album) || string.IsNullOrEmpty(meta.Genre) ||
                         meta.TrackNumber == 0 || meta.Year == 0) && fs.Length >= 128) {
                        fs.Seek(-128, SeekOrigin.End);
                        byte[] id3v1 = new byte[128];
                        if (fs.Read(id3v1, 0, 128) == 128 && id3v1[0] == (byte)'T' && id3v1[1] == (byte)'A' && id3v1[2] == (byte)'G') {
                            Encoding latin1 = Encoding.GetEncoding(28591);
                            if (string.IsNullOrEmpty(meta.Title)) meta.Title = CleanTagValue(latin1.GetString(id3v1, 3, 30));
                            if (string.IsNullOrEmpty(meta.Artist)) meta.Artist = CleanTagValue(latin1.GetString(id3v1, 33, 30));
                            if (string.IsNullOrEmpty(meta.Album)) meta.Album = CleanTagValue(latin1.GetString(id3v1, 63, 30));
                            if (meta.Year == 0) meta.Year = ParseLeadingInt(latin1.GetString(id3v1, 93, 4));
                            if (meta.TrackNumber == 0 && id3v1[125] == 0 && id3v1[126] != 0) {
                                meta.TrackNumber = id3v1[126];
                            }
                            if (string.IsNullOrEmpty(meta.Genre)) {
                                string g = LookupId3v1Genre(id3v1[127]);
                                if (!string.IsNullOrEmpty(g)) {
                                    meta.Genre = g;
                                }
                            }
                        }
                    }
                }
            } catch {
                // IGNORE MALFORMED ID3
            }
        }

        private static void ParseId3v2FromStream(Stream stream, long startOffset, long maxLength, AudioTrackMetadata meta) {
            if (maxLength < 10) {
                return;
            }
            stream.Seek(startOffset, SeekOrigin.Begin);
            byte[] hdr = new byte[10];
            if (stream.Read(hdr, 0, 10) != 10 || hdr[0] != 0x49 || hdr[1] != 0x44 || hdr[2] != 0x33) {
                return;
            }

            int verMajor = hdr[3];
            if (verMajor < 2 || verMajor > 4) {
                return;
            }
            byte hdrFlags = hdr[5];
            bool globalUnsync = (hdrFlags & 0x80) != 0;
            bool hasExtHeader = (hdrFlags & 0x40) != 0;

            int tagSize = ((hdr[6] & 0x7F) << 21) | ((hdr[7] & 0x7F) << 14) | ((hdr[8] & 0x7F) << 7) | (hdr[9] & 0x7F);
            long available = maxLength - 10;
            if (tagSize <= 0 || tagSize > 8388608) {
                return;
            }
            int toRead = (int)Math.Min(tagSize, available);
            if (toRead <= 0) {
                return;
            }

            byte[] tagBytes = new byte[toRead];
            int totalRead = ReadExact(stream, tagBytes, toRead);
            if (totalRead <= 0) {
                return;
            }

            // ID3v2.2 / v2.3 UNSYNC APPLIES TO THE ENTIRE TAG BODY AFTER THE 10-BYTE HEADER
            if (globalUnsync && verMajor <= 3) {
                tagBytes = RemoveUnsynchronization(tagBytes, 0, totalRead);
                totalRead = tagBytes.Length;
            }

            int pos = 0;
            if (hasExtHeader && totalRead >= 4) {
                int extSize = (verMajor == 4)
                    ? (((tagBytes[0] & 0x7F) << 21) | ((tagBytes[1] & 0x7F) << 14) | ((tagBytes[2] & 0x7F) << 7) | (tagBytes[3] & 0x7F))
                    : ((tagBytes[0] << 24) | (tagBytes[1] << 16) | (tagBytes[2] << 8) | tagBytes[3]);
                int skip = (verMajor == 4) ? Math.Max(4, extSize) : (4 + Math.Max(0, extSize));
                if (skip > 0 && skip <= totalRead) {
                    pos = skip;
                }
            }

            int frameHeaderLen = (verMajor == 2) ? 6 : 10;
            string albumArtistFallback = string.Empty;

            while (pos + frameHeaderLen <= totalRead) {
                if (tagBytes[pos] == 0) {
                    break;
                }

                string frameId;
                int frameSize;
                byte frameFlag2 = 0;

                if (verMajor == 2) {
                    frameId = Encoding.ASCII.GetString(tagBytes, pos, 3);
                    frameSize = (tagBytes[pos + 3] << 16) | (tagBytes[pos + 4] << 8) | tagBytes[pos + 5];
                } else {
                    frameId = Encoding.ASCII.GetString(tagBytes, pos, 4);
                    if (verMajor == 4) {
                        bool isSynchsafe = ((tagBytes[pos + 4] | tagBytes[pos + 5] | tagBytes[pos + 6] | tagBytes[pos + 7]) & 0x80) == 0;
                        frameSize = isSynchsafe
                            ? (((tagBytes[pos + 4] & 0x7F) << 21) | ((tagBytes[pos + 5] & 0x7F) << 14) | ((tagBytes[pos + 6] & 0x7F) << 7) | (tagBytes[pos + 7] & 0x7F))
                            : ((tagBytes[pos + 4] << 24) | (tagBytes[pos + 5] << 16) | (tagBytes[pos + 6] << 8) | tagBytes[pos + 7]);
                    } else {
                        frameSize = (tagBytes[pos + 4] << 24) | (tagBytes[pos + 5] << 16) | (tagBytes[pos + 6] << 8) | tagBytes[pos + 7];
                    }
                    frameFlag2 = tagBytes[pos + 9];
                }

                pos += frameHeaderLen;
                if (frameSize <= 0 || pos + frameSize > totalRead) {
                    break;
                }

                bool skipFrame = false;
                byte[] frameBuf = tagBytes;
                int frameOffset = pos;
                int frameLen = frameSize;

                if (verMajor == 3) {
                    // SKIP COMPRESSED (0x80) OR ENCRYPTED (0x40) FRAMES
                    if ((frameFlag2 & 0xC0) != 0) {
                        skipFrame = true;
                    } else if ((frameFlag2 & 0x20) != 0 && frameLen > 1) {
                        // GROUPING IDENTITY BYTE
                        frameOffset += 1;
                        frameLen -= 1;
                    }
                } else if (verMajor == 4) {
                    // SKIP COMPRESSED (0x08) OR ENCRYPTED (0x04) FRAMES
                    if ((frameFlag2 & 0x0C) != 0) {
                        skipFrame = true;
                    } else {
                        bool frameUnsync = globalUnsync || ((frameFlag2 & 0x02) != 0);
                        bool hasDataLenIndicator = (frameFlag2 & 0x01) != 0;
                        bool hasGroupId = (frameFlag2 & 0x40) != 0;

                        if (frameUnsync) {
                            frameBuf = RemoveUnsynchronization(tagBytes, frameOffset, frameLen);
                            frameOffset = 0;
                            frameLen = frameBuf.Length;
                        }
                        if (hasGroupId && frameLen > 1) {
                            frameOffset += 1;
                            frameLen -= 1;
                        }
                        if (hasDataLenIndicator && frameLen > 4) {
                            frameOffset += 4;
                            frameLen -= 4;
                        }
                    }
                }

                if (!skipFrame) {
                    bool isKnownTextFrame =
                        frameId == "TIT2" || frameId == "TT2" ||
                        frameId == "TPE1" || frameId == "TP1" ||
                        frameId == "TPE2" || frameId == "TP2" ||
                        frameId == "TALB" || frameId == "TAL" ||
                        frameId == "TCON" || frameId == "TCO" ||
                        frameId == "TRCK" || frameId == "TRK" ||
                        frameId == "TYER" || frameId == "TDRC" || frameId == "TYE";

                    if (isKnownTextFrame) {
                        string decoded = DecodeId3TextFrame(frameBuf, frameOffset, frameLen);
                        if (!string.IsNullOrEmpty(decoded)) {
                            if (frameId == "TIT2" || frameId == "TT2") {
                                if (string.IsNullOrEmpty(meta.Title)) meta.Title = decoded;
                            } else if (frameId == "TPE1" || frameId == "TP1") {
                                if (string.IsNullOrEmpty(meta.Artist)) meta.Artist = decoded;
                            } else if (frameId == "TPE2" || frameId == "TP2") {
                                if (string.IsNullOrEmpty(albumArtistFallback)) albumArtistFallback = decoded;
                            } else if (frameId == "TALB" || frameId == "TAL") {
                                if (string.IsNullOrEmpty(meta.Album)) meta.Album = decoded;
                            } else if (frameId == "TCON" || frameId == "TCO") {
                                if (string.IsNullOrEmpty(meta.Genre)) meta.Genre = NormalizeId3Genre(decoded);
                            } else if (frameId == "TRCK" || frameId == "TRK") {
                                if (meta.TrackNumber == 0) meta.TrackNumber = ParseLeadingInt(decoded);
                            } else if (frameId == "TYER" || frameId == "TDRC" || frameId == "TYE") {
                                if (meta.Year == 0) meta.Year = ParseLeadingInt(decoded);
                            }
                        }
                    }
                }

                pos += frameSize;
            }

            if (string.IsNullOrEmpty(meta.Artist) && !string.IsNullOrEmpty(albumArtistFallback)) {
                meta.Artist = albumArtistFallback;
            }
        }

        private static string DecodeId3TextFrame(byte[] buf, int offset, int length) {
            if (length <= 1) {
                return string.Empty;
            }
            byte enc = buf[offset];
            int textOffset = offset + 1;
            int textLen = length - 1;
            Encoding decoder;

            if (enc == 0) {
                decoder = Encoding.GetEncoding(28591);
            } else if (enc == 1) {
                if (textLen >= 2 && buf[textOffset] == 0xFE && buf[textOffset + 1] == 0xFF) {
                    decoder = Encoding.BigEndianUnicode;
                    textOffset += 2;
                    textLen -= 2;
                } else if (textLen >= 2 && buf[textOffset] == 0xFF && buf[textOffset + 1] == 0xFE) {
                    decoder = Encoding.Unicode;
                    textOffset += 2;
                    textLen -= 2;
                } else {
                    decoder = Encoding.Unicode;
                }
                textLen &= ~1;
            } else if (enc == 2) {
                decoder = Encoding.BigEndianUnicode;
                textLen &= ~1;
            } else {
                decoder = Encoding.UTF8;
            }

            if (textLen <= 0) {
                return string.Empty;
            }

            string rawText = decoder.GetString(buf, textOffset, textLen);
            if (rawText.IndexOf('\0') < 0) {
                return CleanTagValue(rawText);
            }

            // JOIN ID3v2.4 NULL-SEPARATED MULTI-VALUE STRINGS WITH ", "
            string[] rawParts = rawText.Split('\0');
            List<string> cleanedParts = new List<string>(rawParts.Length);
            for (int i = 0; i < rawParts.Length; i++) {
                string part = CleanTagValue(rawParts[i]);
                if (!string.IsNullOrEmpty(part)) {
                    cleanedParts.Add(part);
                }
            }
            return (cleanedParts.Count > 0) ? string.Join(", ", cleanedParts) : string.Empty;
        }

        private static void TryReadFlac(string filePath, AudioTrackMetadata meta) {
            try {
                using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    byte[] magic = new byte[4];
                    if (fs.Read(magic, 0, 4) != 4 || magic[0] != (byte)'f' || magic[1] != (byte)'L' || magic[2] != (byte)'a' || magic[3] != (byte)'C') {
                        return;
                    }
                    byte[] blkHdr = new byte[4];
                    bool isLast = false;
                    while (!isLast && fs.Read(blkHdr, 0, 4) == 4) {
                        isLast = (blkHdr[0] & 0x80) != 0;
                        int blockType = blkHdr[0] & 0x7F;
                        int blockLen = (blkHdr[1] << 16) | (blkHdr[2] << 8) | blkHdr[3];
                        if (blockLen < 0 || blockLen > 4194304) {
                            break;
                        }
                        if (blockType == 4 && blockLen >= 8) {
                            byte[] commentBuf = new byte[blockLen];
                            if (ReadExact(fs, commentBuf, blockLen) != blockLen) {
                                break;
                            }
                            ParseVorbisCommentBlock(commentBuf, 0, blockLen, meta);
                            break;
                        } else {
                            fs.Seek(blockLen, SeekOrigin.Current);
                        }
                    }
                }
            } catch {
                // IGNORE MALFORMED FLAC VORBIS COMMENTS
            }
        }

        private static void ParseVorbisCommentBlock(byte[] commentBuf, int offset, int length, AudioTrackMetadata meta) {
            if (commentBuf == null || offset < 0 || length < 8 || (offset + length) > commentBuf.Length) {
                return;
            }

            int blockEnd = offset + length;
            uint vendorLen = BitConverter.ToUInt32(commentBuf, offset);
            long pLong = (long)offset + 4L + vendorLen;
            if (pLong + 4L > blockEnd) {
                return;
            }

            int p = (int)pLong;
            uint commentCount = BitConverter.ToUInt32(commentBuf, p);
            p += 4;
            string albumArtistFallback = string.Empty;

            for (uint c = 0; c < commentCount && (p + 4) <= blockEnd; c++) {
                uint itemLenU = BitConverter.ToUInt32(commentBuf, p);
                p += 4;
                if (itemLenU == 0 || itemLenU > (uint)(blockEnd - p)) {
                    break;
                }

                int itemLen = (int)itemLenU;
                string entry = Encoding.UTF8.GetString(commentBuf, p, itemLen);
                p += itemLen;
                int eq = entry.IndexOf('=');
                if (eq <= 0) {
                    continue;
                }

                string k = entry.Substring(0, eq).Trim().ToUpperInvariant();
                string v = CleanTagValue(entry.Substring(eq + 1));
                if (string.IsNullOrEmpty(v)) {
                    continue;
                }

                if (k == "TITLE" && string.IsNullOrEmpty(meta.Title)) meta.Title = v;
                else if (k == "ARTIST" && string.IsNullOrEmpty(meta.Artist)) meta.Artist = v;
                else if (k == "ALBUMARTIST" && string.IsNullOrEmpty(albumArtistFallback)) albumArtistFallback = v;
                else if (k == "ALBUM" && string.IsNullOrEmpty(meta.Album)) meta.Album = v;
                else if (k == "GENRE" && string.IsNullOrEmpty(meta.Genre)) meta.Genre = v;
                else if (k == "TRACKNUMBER" && meta.TrackNumber == 0) meta.TrackNumber = ParseLeadingInt(v);
                else if ((k == "DATE" || k == "YEAR") && meta.Year == 0) meta.Year = ParseLeadingInt(v);
            }

            if (string.IsNullOrEmpty(meta.Artist) && !string.IsNullOrEmpty(albumArtistFallback)) {
                meta.Artist = albumArtistFallback;
            }
        }

        private static bool PacketStartsWithAscii(byte[] packet, byte prefixByte, string asciiSuffix) {
            int start = (prefixByte != 0) ? 1 : 0;
            if (packet == null || packet.Length < start + asciiSuffix.Length) {
                return false;
            }
            if (prefixByte != 0 && packet[0] != prefixByte) {
                return false;
            }
            for (int i = 0; i < asciiSuffix.Length; i++) {
                if (packet[start + i] != (byte)asciiSuffix[i]) {
                    return false;
                }
            }
            return true;
        }

        private static void TryReadOgg(string filePath, AudioTrackMetadata meta) {
            try {
                using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    byte[] pageHdr = new byte[27];
                    byte[] segTable = new byte[255];
                    byte[] segBuf = new byte[255];
                    int totalRead = 0;
                    const int maxTotalBytes = 262144;
                    const int maxPacketBytes = 1048576;

                    using (MemoryStream packetStream = new MemoryStream()) {
                        for (int page = 0; page < 16 && totalRead < maxTotalBytes; page++) {
                            int hdrRead = ReadExact(fs, pageHdr, 27);
                            if (hdrRead != 27) {
                                break;
                            }
                            totalRead += 27;

                            if (pageHdr[0] != (byte)'O' || pageHdr[1] != (byte)'g' || pageHdr[2] != (byte)'g' || pageHdr[3] != (byte)'S') {
                                break;
                            }

                            int segCount = pageHdr[26];
                            if (segCount > 0) {
                                if (ReadExact(fs, segTable, segCount) != segCount) {
                                    break;
                                }
                                totalRead += segCount;
                            }

                            for (int s = 0; s < segCount; s++) {
                                int segLen = segTable[s];
                                if (segLen > 0) {
                                    if ((totalRead + segLen) > maxTotalBytes) {
                                        return;
                                    }
                                    if (ReadExact(fs, segBuf, segLen) != segLen) {
                                        return;
                                    }
                                    totalRead += segLen;
                                    if ((packetStream.Length + segLen) > maxPacketBytes) {
                                        return;
                                    }
                                    packetStream.Write(segBuf, 0, segLen);
                                }

                                if (segLen < 255) {
                                    byte[] pkt = packetStream.ToArray();
                                    packetStream.SetLength(0);

                                    if (PacketStartsWithAscii(pkt, 0x03, "vorbis")) {
                                        ParseVorbisCommentBlock(pkt, 7, pkt.Length - 7, meta);
                                        return;
                                    }
                                    if (PacketStartsWithAscii(pkt, 0x00, "OpusTags")) {
                                        ParseVorbisCommentBlock(pkt, 8, pkt.Length - 8, meta);
                                        return;
                                    }
                                }
                            }
                        }
                    }
                }
            } catch {
                // IGNORE MALFORMED OGG VORBIS / OPUS HEADERS
            }
        }

        private static void TryReadWav(string filePath, AudioTrackMetadata meta) {
            try {
                using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    byte[] riff = new byte[12];
                    if (fs.Read(riff, 0, 12) != 12) {
                        return;
                    }
                    if (riff[0] != (byte)'R' || riff[1] != (byte)'I' || riff[2] != (byte)'F' || riff[3] != (byte)'F' ||
                        riff[8] != (byte)'W' || riff[9] != (byte)'A' || riff[10] != (byte)'V' || riff[11] != (byte)'E') {
                        return;
                    }

                    long id3ChunkStart = -1;
                    long id3ChunkSize = 0;
                    byte[] hdr = new byte[8];

                    while (fs.Position + 8 <= fs.Length && fs.Read(hdr, 0, 8) == 8) {
                        string chunkId = Encoding.ASCII.GetString(hdr, 0, 4);
                        uint chunkSize = BitConverter.ToUInt32(hdr, 4);
                        long chunkDataStart = fs.Position;
                        long nextPos = chunkDataStart + chunkSize + (chunkSize & 1u);

                        if (chunkId == "LIST" && chunkSize >= 4 && chunkSize <= 1048576) {
                            long listEnd = Math.Min(fs.Length, chunkDataStart + chunkSize);
                            byte[] listType = new byte[4];
                            if (fs.Read(listType, 0, 4) == 4 && Encoding.ASCII.GetString(listType, 0, 4) == "INFO") {
                                while (fs.Position + 8 <= listEnd) {
                                    if (fs.Read(hdr, 0, 8) != 8) break;
                                    string subId = Encoding.ASCII.GetString(hdr, 0, 4);
                                    uint subSize = BitConverter.ToUInt32(hdr, 4);
                                    long subDataStart = fs.Position;
                                    long subNext = subDataStart + subSize + (subSize & 1u);
                                    if (subSize > 0 && subSize <= 65536 && subDataStart + subSize <= listEnd) {
                                        byte[] valBuf = new byte[subSize];
                                        if (ReadExact(fs, valBuf, (int)subSize) == (int)subSize) {
                                            string val = DecodeWavInfoString(valBuf);
                                            if (subId == "INAM" && string.IsNullOrEmpty(meta.Title)) meta.Title = val;
                                            else if (subId == "IART" && string.IsNullOrEmpty(meta.Artist)) meta.Artist = val;
                                            else if (subId == "IPRD" && string.IsNullOrEmpty(meta.Album)) meta.Album = val;
                                            else if (subId == "IGNR" && string.IsNullOrEmpty(meta.Genre)) meta.Genre = val;
                                            else if (subId == "ICRD" && meta.Year == 0) meta.Year = ParseLeadingInt(val);
                                            else if ((subId == "ITRK" || subId == "IPRT") && meta.TrackNumber == 0) meta.TrackNumber = ParseLeadingInt(val);
                                        }
                                    }
                                    if (subNext < subDataStart || subNext > nextPos) break;
                                    fs.Seek(subNext, SeekOrigin.Begin);
                                }
                            }
                        } else if ((chunkId == "id3 " || chunkId == "ID3 ") && chunkSize >= 10 && chunkSize <= 8388608 && id3ChunkStart < 0) {
                            id3ChunkStart = chunkDataStart;
                            id3ChunkSize = Math.Min(chunkSize, fs.Length - chunkDataStart);
                        }

                        if (nextPos < chunkDataStart || nextPos > fs.Length) break;
                        fs.Seek(nextPos, SeekOrigin.Begin);
                    }

                    // FALL BACK TO RIFF ID3 CHUNK FOR ANY FIELDS LEFT EMPTY BY LIST/INFO
                    if (id3ChunkStart >= 0 && id3ChunkSize >= 10) {
                        ParseId3v2FromStream(fs, id3ChunkStart, id3ChunkSize, meta);
                    }
                }
            } catch {
                // IGNORE MALFORMED WAV LIST/INFO OR RIFF ID3
            }
        }

        private static string DecodeWavInfoString(byte[] rawBytes) {
            if (rawBytes == null || rawBytes.Length == 0) {
                return string.Empty;
            }
            int len = rawBytes.Length;
            while (len > 0 && rawBytes[len - 1] == 0) {
                len--;
            }
            if (len <= 0) {
                return string.Empty;
            }
            try {
                UTF8Encoding strictUtf8 = new UTF8Encoding(false, true);
                return CleanTagValue(strictUtf8.GetString(rawBytes, 0, len));
            } catch {
                try {
                    return CleanTagValue(Encoding.GetEncoding(1252).GetString(rawBytes, 0, len));
                } catch {
                    return CleanTagValue(Encoding.GetEncoding(28591).GetString(rawBytes, 0, len));
                }
            }
        }

        private static void TryReadMp4(string filePath, AudioTrackMetadata meta) {
            try {
                using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    long moovStart;
                    long moovEnd;
                    if (!FindMp4Box(fs, 0L, fs.Length, FourCcMoov, out moovStart, out moovEnd)) {
                        return;
                    }

                    long udtaStart;
                    long udtaEnd;
                    if (!FindMp4Box(fs, moovStart, moovEnd, FourCcUdta, out udtaStart, out udtaEnd)) {
                        return;
                    }

                    long metaStart;
                    long metaEnd;
                    if (!FindMp4Box(fs, udtaStart, udtaEnd, FourCcMeta, out metaStart, out metaEnd)) {
                        return;
                    }

                    // ISO FULLBOX META HAS 4-BYTE VERSION + FLAGS BEFORE CHILD BOXES
                    long metaChildrenStart = metaStart + 4L;
                    if (metaEnd - metaStart >= 8L) {
                        fs.Seek(metaStart + 4L, SeekOrigin.Begin);
                        byte[] peek = new byte[4];
                        if (fs.Read(peek, 0, 4) == 4) {
                            uint peekFourCc = ReadUInt32BE(peek, 0);
                            if (peekFourCc == FourCcHdlr || peekFourCc == FourCcIlst) {
                                metaChildrenStart = metaStart;
                            }
                        }
                    }

                    long ilstStart;
                    long ilstEnd;
                    if (!FindMp4Box(fs, metaChildrenStart, metaEnd, FourCcIlst, out ilstStart, out ilstEnd)) {
                        return;
                    }

                    string albumArtistFallback = string.Empty;
                    long pos = ilstStart;
                    int safety = 0;

                    while (pos + 8L <= ilstEnd && safety < 512) {
                        safety++;
                        uint atomType;
                        long contentStart;
                        long boxEnd;
                        if (!ReadMp4BoxHeader(fs, pos, ilstEnd, out atomType, out contentStart, out boxEnd)) {
                            break;
                        }

                        if (atomType == FourCcNam || atomType == FourCcArt || atomType == FourCcAart ||
                            atomType == FourCcAlb || atomType == FourCcDay || atomType == FourCcGen ||
                            atomType == FourCcGnre || atomType == FourCcTrkn) {
                            long dataStart;
                            long dataEnd;
                            if (FindMp4Box(fs, contentStart, boxEnd, FourCcData, out dataStart, out dataEnd)) {
                                long payloadLenLong = dataEnd - (dataStart + 8L);
                                if (payloadLenLong > 0 && payloadLenLong <= 65536) {
                                    fs.Seek(dataStart, SeekOrigin.Begin);
                                    byte[] dataHdr = new byte[8];
                                    if (fs.Read(dataHdr, 0, 8) == 8) {
                                        uint typeInd = ReadUInt32BE(dataHdr, 0) & 0x00FFFFFFu;
                                        int payloadLen = (int)payloadLenLong;
                                        byte[] payload = new byte[payloadLen];
                                        if (ReadExact(fs, payload, payloadLen) == payloadLen) {
                                            if (atomType == FourCcTrkn) {
                                                if (meta.TrackNumber == 0) {
                                                    if (typeInd == 1u) {
                                                        meta.TrackNumber = ParseLeadingInt(Encoding.UTF8.GetString(payload));
                                                    } else if (payloadLen >= 4) {
                                                        meta.TrackNumber = (payload[2] << 8) | payload[3];
                                                    }
                                                }
                                            } else if (atomType == FourCcGnre) {
                                                if (string.IsNullOrEmpty(meta.Genre)) {
                                                    if (typeInd == 1u) {
                                                        meta.Genre = CleanTagValue(Encoding.UTF8.GetString(payload));
                                                    } else if (payloadLen >= 2) {
                                                        int code = (payload[0] << 8) | payload[1];
                                                        string g = LookupId3v1Genre(code - 1);
                                                        if (!string.IsNullOrEmpty(g)) {
                                                            meta.Genre = g;
                                                        }
                                                    }
                                                }
                                            } else {
                                                string text = (typeInd == 2u)
                                                    ? CleanTagValue(Encoding.BigEndianUnicode.GetString(payload, 0, payloadLen & ~1))
                                                    : CleanTagValue(Encoding.UTF8.GetString(payload));
                                                if (!string.IsNullOrEmpty(text)) {
                                                    if (atomType == FourCcNam && string.IsNullOrEmpty(meta.Title)) meta.Title = text;
                                                    else if (atomType == FourCcArt && string.IsNullOrEmpty(meta.Artist)) meta.Artist = text;
                                                    else if (atomType == FourCcAart && string.IsNullOrEmpty(albumArtistFallback)) albumArtistFallback = text;
                                                    else if (atomType == FourCcAlb && string.IsNullOrEmpty(meta.Album)) meta.Album = text;
                                                    else if (atomType == FourCcDay && meta.Year == 0) meta.Year = ParseLeadingInt(text);
                                                    else if (atomType == FourCcGen && string.IsNullOrEmpty(meta.Genre)) meta.Genre = text;
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        if (boxEnd <= pos) {
                            break;
                        }
                        pos = boxEnd;
                    }

                    if (string.IsNullOrEmpty(meta.Artist) && !string.IsNullOrEmpty(albumArtistFallback)) {
                        meta.Artist = albumArtistFallback;
                    }
                }
            } catch {
                // IGNORE MALFORMED MP4/M4A
            }
        }

        private static bool FindMp4Box(Stream fs, long rangeStart, long rangeEnd, uint targetFourCc, out long contentStart, out long boxEnd) {
            contentStart = 0;
            boxEnd = 0;
            long pos = rangeStart;
            int safety = 0;

            while (pos + 8L <= rangeEnd && safety < 2048) {
                safety++;
                uint boxType;
                long cStart;
                long bEnd;
                if (!ReadMp4BoxHeader(fs, pos, rangeEnd, out boxType, out cStart, out bEnd)) {
                    return false;
                }
                if (boxType == targetFourCc) {
                    contentStart = cStart;
                    boxEnd = bEnd;
                    return true;
                }
                if (bEnd <= pos) {
                    return false;
                }
                pos = bEnd;
            }
            return false;
        }

        private static bool ReadMp4BoxHeader(Stream fs, long boxPos, long containerEnd, out uint boxType, out long contentStart, out long boxEnd) {
            boxType = 0;
            contentStart = 0;
            boxEnd = 0;

            if (boxPos < 0 || boxPos + 8L > containerEnd) {
                return false;
            }
            fs.Seek(boxPos, SeekOrigin.Begin);
            byte[] hdr = new byte[8];
            if (fs.Read(hdr, 0, 8) != 8) {
                return false;
            }

            uint size32 = ReadUInt32BE(hdr, 0);
            boxType = ReadUInt32BE(hdr, 4);
            long headerLen = 8L;
            long totalSize;

            if (size32 == 1u) {
                if (boxPos + 16L > containerEnd) {
                    return false;
                }
                byte[] ext = new byte[8];
                if (fs.Read(ext, 0, 8) != 8) {
                    return false;
                }
                ulong size64 = ReadUInt64BE(ext, 0);
                if (size64 < 16UL || size64 > (ulong)(containerEnd - boxPos)) {
                    return false;
                }
                headerLen = 16L;
                totalSize = (long)size64;
            } else if (size32 == 0u) {
                totalSize = containerEnd - boxPos;
            } else {
                if (size32 < 8u) {
                    return false;
                }
                totalSize = size32;
            }

            contentStart = boxPos + headerLen;
            boxEnd = Math.Min(containerEnd, boxPos + totalSize);
            return boxEnd >= contentStart;
        }

        private static void TryReadAsf(string filePath, AudioTrackMetadata meta) {
            try {
                using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    byte[] topHdr = new byte[30];
                    if (fs.Read(topHdr, 0, 30) != 30) {
                        return;
                    }
                    Guid topGuid = ReadGuid(topHdr, 0);
                    if (topGuid != AsfHeaderGuid) {
                        return;
                    }

                    ulong headerSize = BitConverter.ToUInt64(topHdr, 16);
                    uint childCount = BitConverter.ToUInt32(topHdr, 24);
                    long headerEnd = (headerSize <= (ulong)fs.Length) ? (long)headerSize : fs.Length;
                    if (headerEnd < 30L) {
                        return;
                    }

                    string albumArtistFallback = string.Empty;
                    int trackFromWmTrack = 0;
                    byte[] objHdr = new byte[24];
                    uint maxChildren = Math.Min(childCount, 256u);

                    for (uint i = 0; i < maxChildren && fs.Position + 24L <= headerEnd; i++) {
                        long objStart = fs.Position;
                        if (fs.Read(objHdr, 0, 24) != 24) {
                            break;
                        }
                        Guid objGuid = ReadGuid(objHdr, 0);
                        ulong objSizeU = BitConverter.ToUInt64(objHdr, 16);
                        if (objSizeU < 24UL || objSizeU > (ulong)(headerEnd - objStart)) {
                            break;
                        }
                        long objEnd = objStart + (long)objSizeU;
                        long payloadLen = objEnd - (objStart + 24L);

                        if (objGuid == AsfContentDescriptionGuid && payloadLen >= 10L && payloadLen <= 1048576L) {
                            byte[] buf = new byte[(int)payloadLen];
                            if (ReadExact(fs, buf, buf.Length) == buf.Length) {
                                int titleLen = BitConverter.ToUInt16(buf, 0);
                                int authorLen = BitConverter.ToUInt16(buf, 2);
                                int p = 10;
                                if (titleLen > 0 && p + titleLen <= buf.Length) {
                                    string t = CleanTagValue(Encoding.Unicode.GetString(buf, p, titleLen & ~1));
                                    if (!string.IsNullOrEmpty(t) && string.IsNullOrEmpty(meta.Title)) {
                                        meta.Title = t;
                                    }
                                }
                                p += titleLen;
                                if (authorLen > 0 && p + authorLen <= buf.Length) {
                                    string a = CleanTagValue(Encoding.Unicode.GetString(buf, p, authorLen & ~1));
                                    if (!string.IsNullOrEmpty(a) && string.IsNullOrEmpty(meta.Artist)) {
                                        meta.Artist = a;
                                    }
                                }
                            }
                        } else if (objGuid == AsfExtendedContentDescriptionGuid && payloadLen >= 2L && payloadLen <= 2097152L) {
                            byte[] buf = new byte[(int)payloadLen];
                            if (ReadExact(fs, buf, buf.Length) == buf.Length) {
                                ushort descCount = BitConverter.ToUInt16(buf, 0);
                                int p = 2;
                                for (int d = 0; d < descCount && p + 6 <= buf.Length; d++) {
                                    int nameLen = BitConverter.ToUInt16(buf, p);
                                    p += 2;
                                    if (p + nameLen + 4 > buf.Length) {
                                        break;
                                    }
                                    string name = CleanTagValue(Encoding.Unicode.GetString(buf, p, nameLen & ~1));
                                    p += nameLen;
                                    ushort valType = BitConverter.ToUInt16(buf, p);
                                    p += 2;
                                    int valLen = BitConverter.ToUInt16(buf, p);
                                    p += 2;
                                    if (p + valLen > buf.Length) {
                                        break;
                                    }

                                    string strVal = string.Empty;
                                    int intVal = 0;
                                    if (valType == 0 && valLen >= 2) {
                                        strVal = CleanTagValue(Encoding.Unicode.GetString(buf, p, valLen & ~1));
                                        intVal = ParseLeadingInt(strVal);
                                    } else if (valType == 3 && valLen >= 4) {
                                        intVal = (int)Math.Min(int.MaxValue, BitConverter.ToUInt32(buf, p));
                                        strVal = intVal.ToString();
                                    } else if (valType == 4 && valLen >= 8) {
                                        ulong qv = BitConverter.ToUInt64(buf, p);
                                        intVal = (qv <= (ulong)int.MaxValue) ? (int)qv : 0;
                                        strVal = intVal.ToString();
                                    } else if (valType == 5 && valLen >= 2) {
                                        intVal = BitConverter.ToUInt16(buf, p);
                                        strVal = intVal.ToString();
                                    }
                                    p += valLen;

                                    if (string.Equals(name, "WM/AlbumTitle", StringComparison.OrdinalIgnoreCase)) {
                                        if (string.IsNullOrEmpty(meta.Album) && !string.IsNullOrEmpty(strVal)) meta.Album = strVal;
                                    } else if (string.Equals(name, "WM/AlbumArtist", StringComparison.OrdinalIgnoreCase)) {
                                        if (string.IsNullOrEmpty(albumArtistFallback) && !string.IsNullOrEmpty(strVal)) albumArtistFallback = strVal;
                                    } else if (string.Equals(name, "WM/Genre", StringComparison.OrdinalIgnoreCase)) {
                                        if (string.IsNullOrEmpty(meta.Genre) && !string.IsNullOrEmpty(strVal)) meta.Genre = strVal;
                                    } else if (string.Equals(name, "WM/Year", StringComparison.OrdinalIgnoreCase)) {
                                        if (meta.Year == 0 && intVal > 0) meta.Year = intVal;
                                    } else if (string.Equals(name, "WM/TrackNumber", StringComparison.OrdinalIgnoreCase)) {
                                        if (meta.TrackNumber == 0 && intVal > 0) meta.TrackNumber = intVal;
                                    } else if (string.Equals(name, "WM/Track", StringComparison.OrdinalIgnoreCase)) {
                                        if (trackFromWmTrack == 0 && intVal > 0) trackFromWmTrack = intVal;
                                    } else if (string.Equals(name, "Title", StringComparison.OrdinalIgnoreCase)) {
                                        if (string.IsNullOrEmpty(meta.Title) && !string.IsNullOrEmpty(strVal)) meta.Title = strVal;
                                    } else if (string.Equals(name, "Author", StringComparison.OrdinalIgnoreCase)) {
                                        if (string.IsNullOrEmpty(meta.Artist) && !string.IsNullOrEmpty(strVal)) meta.Artist = strVal;
                                    }
                                }
                            }
                        }

                        fs.Seek(objEnd, SeekOrigin.Begin);
                    }

                    if (string.IsNullOrEmpty(meta.Artist) && !string.IsNullOrEmpty(albumArtistFallback)) {
                        meta.Artist = albumArtistFallback;
                    }
                    if (meta.TrackNumber == 0 && trackFromWmTrack > 0) {
                        meta.TrackNumber = trackFromWmTrack;
                    }
                }
            } catch {
                // IGNORE MALFORMED ASF/WMA
            }
        }

        private static void TryReadMatroska(string filePath, AudioTrackMetadata meta) {
            try {
                using (FileStream fs = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.ReadWrite)) {
                    long segmentDataStart = -1;
                    long segmentEnd = -1;
                    int topSafety = 0;

                    while (fs.Position < fs.Length && topSafety < 64) {
                        topSafety++;
                        uint elemId;
                        long elemSize;
                        bool unknownSize;
                        if (!ReadEbmlElementHeader(fs, fs.Length, out elemId, out elemSize, out unknownSize)) {
                            return;
                        }
                        long dataStart = fs.Position;
                        long elemEnd = unknownSize ? fs.Length : Math.Min(fs.Length, dataStart + elemSize);

                        if (elemId == EbmlIdSegment) {
                            segmentDataStart = dataStart;
                            segmentEnd = elemEnd;
                            break;
                        }
                        if (unknownSize || elemEnd <= dataStart) {
                            return;
                        }
                        fs.Seek(elemEnd, SeekOrigin.Begin);
                    }

                    if (segmentDataStart < 0) {
                        return;
                    }

                    long pos = segmentDataStart;
                    int childSafety = 0;
                    bool parsedTags = false;

                    while (pos < segmentEnd && childSafety < 4096) {
                        childSafety++;
                        fs.Seek(pos, SeekOrigin.Begin);
                        uint childId;
                        long childSize;
                        bool childUnknown;
                        if (!ReadEbmlElementHeader(fs, segmentEnd, out childId, out childSize, out childUnknown)) {
                            break;
                        }
                        long childDataStart = fs.Position;
                        long childEnd = childUnknown ? segmentEnd : Math.Min(segmentEnd, childDataStart + childSize);

                        if (childId == EbmlIdTags) {
                            ParseMatroskaTags(fs, childDataStart, childEnd, meta);
                            parsedTags = true;
                            break;
                        } else if (childId == EbmlIdSeekHead) {
                            long tagsRelPos = FindTagsInMatroskaSeekHead(fs, childDataStart, childEnd);
                            if (tagsRelPos >= 0) {
                                long tagsAbsPos = segmentDataStart + tagsRelPos;
                                if (tagsAbsPos >= segmentDataStart && tagsAbsPos < segmentEnd) {
                                    fs.Seek(tagsAbsPos, SeekOrigin.Begin);
                                    uint targetId;
                                    long targetSize;
                                    bool targetUnknown;
                                    if (ReadEbmlElementHeader(fs, segmentEnd, out targetId, out targetSize, out targetUnknown) && targetId == EbmlIdTags) {
                                        long tagsStart = fs.Position;
                                        long tagsEnd = targetUnknown ? segmentEnd : Math.Min(segmentEnd, tagsStart + targetSize);
                                        ParseMatroskaTags(fs, tagsStart, tagsEnd, meta);
                                        parsedTags = true;
                                        break;
                                    }
                                }
                            }
                        } else if (childId == EbmlIdCluster && childUnknown) {
                            break;
                        }

                        if (childUnknown || childEnd <= pos) {
                            break;
                        }
                        pos = childEnd;
                    }

                    if (parsedTags) {
                        return;
                    }
                }
            } catch {
                // IGNORE MALFORMED MATROSKA/WEBM EBML
            }
        }

        private static long FindTagsInMatroskaSeekHead(Stream fs, long start, long end) {
            long pos = start;
            int safety = 0;
            while (pos < end && safety < 256) {
                safety++;
                fs.Seek(pos, SeekOrigin.Begin);
                uint id;
                long size;
                bool unknown;
                if (!ReadEbmlElementHeader(fs, end, out id, out size, out unknown)) {
                    break;
                }
                long dataStart = fs.Position;
                long elemEnd = unknown ? end : Math.Min(end, dataStart + size);

                if (id == EbmlIdSeek) {
                    uint seekId = 0;
                    long seekPos = -1;
                    long innerPos = dataStart;
                    int innerSafety = 0;
                    while (innerPos < elemEnd && innerSafety < 32) {
                        innerSafety++;
                        fs.Seek(innerPos, SeekOrigin.Begin);
                        uint subId;
                        long subSize;
                        bool subUnknown;
                        if (!ReadEbmlElementHeader(fs, elemEnd, out subId, out subSize, out subUnknown)) {
                            break;
                        }
                        long subDataStart = fs.Position;
                        long subEnd = subUnknown ? elemEnd : Math.Min(elemEnd, subDataStart + subSize);

                        if (subId == EbmlIdSeekId && subSize >= 1 && subSize <= 4) {
                            seekId = (uint)ReadUIntBE(fs, (int)subSize);
                        } else if (subId == EbmlIdSeekPos && subSize >= 1 && subSize <= 8) {
                            ulong sp = ReadUIntBE(fs, (int)subSize);
                            if (sp <= (ulong)long.MaxValue) {
                                seekPos = (long)sp;
                            }
                        }

                        if (subUnknown || subEnd <= innerPos) {
                            break;
                        }
                        innerPos = subEnd;
                    }

                    if (seekId == EbmlIdTags && seekPos >= 0) {
                        return seekPos;
                    }
                }

                if (unknown || elemEnd <= pos) {
                    break;
                }
                pos = elemEnd;
            }
            return -1;
        }

        private static void ParseMatroskaTags(Stream fs, long start, long end, AudioTrackMetadata meta) {
            string albumArtistFallback = string.Empty;
            long pos = start;
            int safety = 0;

            while (pos < end && safety < 256) {
                safety++;
                fs.Seek(pos, SeekOrigin.Begin);
                uint id;
                long size;
                bool unknown;
                if (!ReadEbmlElementHeader(fs, end, out id, out size, out unknown)) {
                    break;
                }
                long dataStart = fs.Position;
                long elemEnd = unknown ? end : Math.Min(end, dataStart + size);

                if (id == EbmlIdTag) {
                    ParseMatroskaTagElement(fs, dataStart, elemEnd, meta, ref albumArtistFallback);
                }

                if (unknown || elemEnd <= pos) {
                    break;
                }
                pos = elemEnd;
            }

            if (string.IsNullOrEmpty(meta.Artist) && !string.IsNullOrEmpty(albumArtistFallback)) {
                meta.Artist = albumArtistFallback;
            }
        }

        private static void ParseMatroskaTagElement(Stream fs, long start, long end, AudioTrackMetadata meta, ref string albumArtistFallback) {
            long pos = start;
            int safety = 0;

            while (pos < end && safety < 256) {
                safety++;
                fs.Seek(pos, SeekOrigin.Begin);
                uint id;
                long size;
                bool unknown;
                if (!ReadEbmlElementHeader(fs, end, out id, out size, out unknown)) {
                    break;
                }
                long dataStart = fs.Position;
                long elemEnd = unknown ? end : Math.Min(end, dataStart + size);

                if (id == EbmlIdSimpleTag) {
                    string tagName = string.Empty;
                    string tagValue = string.Empty;
                    long innerPos = dataStart;
                    int innerSafety = 0;

                    while (innerPos < elemEnd && innerSafety < 64) {
                        innerSafety++;
                        fs.Seek(innerPos, SeekOrigin.Begin);
                        uint subId;
                        long subSize;
                        bool subUnknown;
                        if (!ReadEbmlElementHeader(fs, elemEnd, out subId, out subSize, out subUnknown)) {
                            break;
                        }
                        long subDataStart = fs.Position;
                        long subEnd = subUnknown ? elemEnd : Math.Min(elemEnd, subDataStart + subSize);

                        if ((subId == EbmlIdTagName || subId == EbmlIdTagString) && subSize > 0 && subSize <= 65536) {
                            byte[] strBuf = new byte[(int)subSize];
                            if (ReadExact(fs, strBuf, strBuf.Length) == strBuf.Length) {
                                string decoded = CleanTagValue(Encoding.UTF8.GetString(strBuf));
                                if (subId == EbmlIdTagName) {
                                    tagName = decoded;
                                } else {
                                    tagValue = decoded;
                                }
                            }
                        }

                        if (subUnknown || subEnd <= innerPos) {
                            break;
                        }
                        innerPos = subEnd;
                    }

                    if (!string.IsNullOrEmpty(tagName) && !string.IsNullOrEmpty(tagValue)) {
                        string k = tagName.Trim().ToUpperInvariant();
                        if (k == "TITLE" && string.IsNullOrEmpty(meta.Title)) meta.Title = tagValue;
                        else if (k == "ARTIST" && string.IsNullOrEmpty(meta.Artist)) meta.Artist = tagValue;
                        else if ((k == "ALBUM_ARTIST" || k == "ALBUMARTIST") && string.IsNullOrEmpty(albumArtistFallback)) albumArtistFallback = tagValue;
                        else if (k == "ALBUM" && string.IsNullOrEmpty(meta.Album)) meta.Album = tagValue;
                        else if (k == "GENRE" && string.IsNullOrEmpty(meta.Genre)) meta.Genre = tagValue;
                        else if ((k == "DATE_RELEASED" || k == "DATE" || k == "YEAR") && meta.Year == 0) meta.Year = ParseLeadingInt(tagValue);
                        else if ((k == "PART_NUMBER" || k == "TRACK" || k == "TRACKNUMBER") && meta.TrackNumber == 0) meta.TrackNumber = ParseLeadingInt(tagValue);
                    }
                }

                if (unknown || elemEnd <= pos) {
                    break;
                }
                pos = elemEnd;
            }
        }

        private static bool ReadEbmlElementHeader(Stream fs, long limit, out uint elemId, out long elemSize, out bool unknownSize) {
            elemId = 0;
            elemSize = 0;
            unknownSize = false;

            if (fs.Position >= limit) {
                return false;
            }

            int b0 = fs.ReadByte();
            if (b0 <= 0) {
                return false;
            }

            int idLen;
            if ((b0 & 0x80) != 0) idLen = 1;
            else if ((b0 & 0x40) != 0) idLen = 2;
            else if ((b0 & 0x20) != 0) idLen = 3;
            else if ((b0 & 0x10) != 0) idLen = 4;
            else return false;

            if (fs.Position + (idLen - 1) > limit) {
                return false;
            }

            uint id = (uint)b0;
            for (int i = 1; i < idLen; i++) {
                int bi = fs.ReadByte();
                if (bi < 0) {
                    return false;
                }
                id = (id << 8) | (uint)bi;
            }

            if (fs.Position >= limit) {
                return false;
            }

            int s0 = fs.ReadByte();
            if (s0 <= 0) {
                return false;
            }

            int sizeLen = 1;
            int mask = 0x80;
            while (sizeLen <= 8 && (s0 & mask) == 0) {
                mask >>= 1;
                sizeLen++;
            }
            if (sizeLen > 8 || fs.Position + (sizeLen - 1) > limit) {
                return false;
            }

            ulong sz = (ulong)(s0 & (mask - 1));
            for (int i = 1; i < sizeLen; i++) {
                int si = fs.ReadByte();
                if (si < 0) {
                    return false;
                }
                sz = (sz << 8) | (uint)si;
            }

            ulong allOnes = (1UL << (7 * sizeLen)) - 1UL;
            if (sz == allOnes) {
                unknownSize = true;
                elemSize = 0;
            } else {
                if (sz > (ulong)long.MaxValue) {
                    return false;
                }
                elemSize = (long)sz;
            }

            elemId = id;
            return true;
        }

        private static int ReadExact(Stream fs, byte[] buf, int count) {
            int total = 0;
            while (total < count) {
                int n = fs.Read(buf, total, count - total);
                if (n <= 0) {
                    break;
                }
                total += n;
            }
            return total;
        }

        private static uint ReadUInt32BE(byte[] buf, int offset) {
            return ((uint)buf[offset] << 24) |
                   ((uint)buf[offset + 1] << 16) |
                   ((uint)buf[offset + 2] << 8) |
                   (uint)buf[offset + 3];
        }

        private static ulong ReadUInt64BE(byte[] buf, int offset) {
            return ((ulong)ReadUInt32BE(buf, offset) << 32) | (ulong)ReadUInt32BE(buf, offset + 4);
        }

        private static ulong ReadUIntBE(Stream fs, int byteCount) {
            ulong val = 0;
            for (int i = 0; i < byteCount; i++) {
                int b = fs.ReadByte();
                if (b < 0) {
                    break;
                }
                val = (val << 8) | (uint)b;
            }
            return val;
        }

        private static Guid ReadGuid(byte[] buf, int offset) {
            byte[] g = new byte[16];
            Buffer.BlockCopy(buf, offset, g, 0, 16);
            return new Guid(g);
        }

        private static void TryReadFromShellPropertyStore(string filePath, AudioTrackMetadata meta) {
            IPropertyStore store = null;
            try {
                Guid riid = IidPropertyStore;
                int hr = SHGetPropertyStoreFromParsingName(filePath, IntPtr.Zero, 0u, ref riid, out store);
                if (hr < 0 || store == null) {
                    return;
                }

                string title = ReadPropString(store, ref PkeyTitle);
                string artist = ReadPropString(store, ref PkeyArtist);
                if (string.IsNullOrEmpty(artist)) {
                    artist = ReadPropString(store, ref PkeyAlbumArtist);
                }
                string album = ReadPropString(store, ref PkeyAlbumTitle);
                string genre = ReadPropString(store, ref PkeyGenre);
                int trackNo = ReadPropInt(store, ref PkeyTrackNumber);
                int year = ReadPropInt(store, ref PkeyYear);

                if (string.IsNullOrEmpty(meta.Title) && !string.IsNullOrEmpty(title)) meta.Title = title;
                if (string.IsNullOrEmpty(meta.Artist) && !string.IsNullOrEmpty(artist)) meta.Artist = artist;
                if (string.IsNullOrEmpty(meta.Album) && !string.IsNullOrEmpty(album)) meta.Album = album;
                if (string.IsNullOrEmpty(meta.Genre) && !string.IsNullOrEmpty(genre)) meta.Genre = genre;
                if (meta.TrackNumber <= 0 && trackNo > 0) meta.TrackNumber = trackNo;
                if (meta.Year <= 0 && year > 0) meta.Year = year;
            } catch {
                // IGNORE SHELL HANDLER FAILURES
            } finally {
                if (store != null) {
                    try { Marshal.ReleaseComObject(store); } catch { }
                }
            }
        }

        private static string ReadPropString(IPropertyStore store, ref PROPERTYKEY key) {
            ShellPropVariant pv = new ShellPropVariant();
            try {
                if (store.GetValue(ref key, out pv) < 0) {
                    return string.Empty;
                }
                if (pv.vt == 31 || pv.vt == 8) {
                    return (pv.ptrVal != IntPtr.Zero) ? CleanTagValue(Marshal.PtrToStringUni(pv.ptrVal)) : string.Empty;
                }
                if (pv.vt == 30) {
                    return (pv.ptrVal != IntPtr.Zero) ? CleanTagValue(Marshal.PtrToStringAnsi(pv.ptrVal)) : string.Empty;
                }
                if (pv.vt == 0x101F && pv.vecCount > 0 && pv.vecPtr != IntPtr.Zero) {
                    int count = (int)Math.Min(pv.vecCount, 64u);
                    List<string> parts = new List<string>(count);
                    for (int i = 0; i < count; i++) {
                        IntPtr itemPtr = Marshal.ReadIntPtr(pv.vecPtr, i * IntPtr.Size);
                        if (itemPtr != IntPtr.Zero) {
                            string itemStr = CleanTagValue(Marshal.PtrToStringUni(itemPtr));
                            if (!string.IsNullOrEmpty(itemStr)) {
                                parts.Add(itemStr);
                            }
                        }
                    }
                    return string.Join(", ", parts);
                }
                if (pv.vt == 19) return pv.uintVal.ToString();
                if (pv.vt == 3) return pv.intVal.ToString();
                return string.Empty;
            } catch {
                return string.Empty;
            } finally {
                try { PropVariantClear(ref pv); } catch { }
            }
        }

        private static int ReadPropInt(IPropertyStore store, ref PROPERTYKEY key) {
            ShellPropVariant pv = new ShellPropVariant();
            try {
                if (store.GetValue(ref key, out pv) < 0) {
                    return 0;
                }
                if (pv.vt == 19) return (int)pv.uintVal;
                if (pv.vt == 3) return Math.Max(0, pv.intVal);
                if (pv.vt == 18) return (int)pv.ushortVal;
                if (pv.vt == 2) return Math.Max(0, (int)pv.shortVal);
                if (pv.vt == 31 || pv.vt == 8) {
                    return ParseLeadingInt((pv.ptrVal != IntPtr.Zero) ? Marshal.PtrToStringUni(pv.ptrVal) : string.Empty);
                }
                return 0;
            } catch {
                return 0;
            } finally {
                try { PropVariantClear(ref pv); } catch { }
            }
        }
    }
}
