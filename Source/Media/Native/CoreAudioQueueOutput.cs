using System;
using System.Collections.Concurrent;
using System.Runtime.InteropServices;
using System.Threading;

namespace PSBoombox {
    internal sealed class CoreAudioQueueOutput : IAudioOutput {
        private const string AudioToolboxLib = "/System/Library/Frameworks/AudioToolbox.framework/AudioToolbox";
        private const uint kAudioFormatLinearPCM = 0x6C70636Du; // 'lpcm'
        private const uint kAudioFormatFlagIsFloat = 1u;
        private const uint kAudioFormatFlagIsPacked = 8u;
        private const int BufferCount = 6;

        [StructLayout(LayoutKind.Sequential)]
        private struct AudioStreamBasicDescription {
            public double mSampleRate;
            public uint mFormatID;
            public uint mFormatFlags;
            public uint mBytesPerPacket;
            public uint mFramesPerPacket;
            public uint mBytesPerFrame;
            public uint mChannelsPerFrame;
            public uint mBitsPerChannel;
            public uint mReserved;
        }

        [StructLayout(LayoutKind.Sequential)]
        private struct AudioQueueBuffer {
            public uint mAudioDataBytesCapacity;
            public IntPtr mAudioData;
            public uint mAudioDataByteSize;
            public IntPtr mUserData;
            public uint mPacketDescriptionCapacity;
            public IntPtr mPacketDescriptions;
            public uint mPacketDescriptionCount;
        }

        [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
        private delegate void AudioQueueOutputCallback(IntPtr inUserData, IntPtr inAQ, IntPtr inBuffer);

        [DllImport(AudioToolboxLib)]
        private static extern int AudioQueueNewOutput(
            ref AudioStreamBasicDescription inFormat,
            AudioQueueOutputCallback inCallbackProc,
            IntPtr inUserData,
            IntPtr inCallbackRunLoop,
            IntPtr inCallbackRunLoopMode,
            uint inFlags,
            out IntPtr outAQ
        );

        [DllImport(AudioToolboxLib)]
        private static extern int AudioQueueAllocateBuffer(
            IntPtr inAQ,
            uint inBufferByteSize,
            out IntPtr outBuffer
        );

        [DllImport(AudioToolboxLib)]
        private static extern int AudioQueueEnqueueBuffer(
            IntPtr inAQ,
            IntPtr inBuffer,
            uint inNumPacketDescs,
            IntPtr inPacketDescs
        );

        [DllImport(AudioToolboxLib)]
        private static extern int AudioQueueStart(IntPtr inAQ, IntPtr inStartTime);

        [DllImport(AudioToolboxLib)]
        private static extern int AudioQueuePause(IntPtr inAQ);

        [DllImport(AudioToolboxLib)]
        private static extern int AudioQueueReset(IntPtr inAQ);

        [DllImport(AudioToolboxLib)]
        private static extern int AudioQueueStop(IntPtr inAQ, [MarshalAs(UnmanagedType.U1)] bool inImmediate);

        [DllImport(AudioToolboxLib)]
        private static extern int AudioQueueDispose(IntPtr inAQ, [MarshalAs(UnmanagedType.U1)] bool inImmediate);

        private sealed class QueueBufferSlot {
            public IntPtr BufferPtr;
            public IntPtr AudioDataPtr;
            public bool InFlight;
            public int FramesInBuffer;
        }

        private static readonly int AudioDataOffset = (int)Marshal.OffsetOf(typeof(AudioQueueBuffer), "mAudioData");
        private static readonly int AudioDataByteSizeOffset = (int)Marshal.OffsetOf(typeof(AudioQueueBuffer), "mAudioDataByteSize");

        private readonly AutoResetEvent _bufferEvent = new AutoResetEvent(false);
        private readonly ConcurrentQueue<IntPtr> _returnedBuffers = new ConcurrentQueue<IntPtr>();
        private AudioQueueOutputCallback _callbackDelegate;
        private IntPtr _queue = IntPtr.Zero;
        private QueueBufferSlot[] _slots;
        private int _sampleRate = 44100;
        private int _channels = 2;
        private int _framesPerBuffer = 735;
        private bool _disposed;

        public WaitHandle WaitEvent { get { return _bufferEvent; } }
        public bool IsOpen { get { return _queue != IntPtr.Zero; } }
        public bool IsBlockingWrite { get { return false; } }
        public int SampleRate { get { return _sampleRate; } }
        public int Channels { get { return _channels; } }
        public int FramesPerBuffer { get { return _framesPerBuffer; } }

        public bool HasFreeSlot {
            get {
                if (_slots == null || _queue == IntPtr.Zero) {
                    return false;
                }
                for (int i = 0; i < _slots.Length; i++) {
                    if (!_slots[i].InFlight) {
                        return true;
                    }
                }
                return false;
            }
        }

        public bool HasInFlightBuffers {
            get {
                if (_slots == null || _queue == IntPtr.Zero) {
                    return false;
                }
                for (int i = 0; i < _slots.Length; i++) {
                    if (_slots[i].InFlight) {
                        return true;
                    }
                }
                return false;
            }
        }

        private void OnAudioQueueOutput(IntPtr inUserData, IntPtr inAQ, IntPtr inBuffer) {
            // REAL-TIME COREAUDIO CALLBACK: ONLY ENQUEUE RETURNED BUFFER AND SIGNAL EVENT
            if (inBuffer != IntPtr.Zero) {
                _returnedBuffers.Enqueue(inBuffer);
            }
            if (!_disposed) {
                try {
                    _bufferEvent.Set();
                } catch {
                    // IGNORE RACE ON DISPOSE
                }
            }
        }

        public bool Open(int sampleRate, int channels, int framesPerBuffer, out string errorMsg) {
            errorMsg = string.Empty;
            Close();

            _sampleRate = Math.Max(8000, sampleRate);
            _channels = Math.Clamp(channels, 1, 2);
            _framesPerBuffer = Math.Max(256, framesPerBuffer);

            uint bytesPerFrame = (uint)(_channels * 4);
            AudioStreamBasicDescription asbd = new AudioStreamBasicDescription {
                mSampleRate = _sampleRate,
                mFormatID = kAudioFormatLinearPCM,
                mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
                mBytesPerPacket = bytesPerFrame,
                mFramesPerPacket = 1u,
                mBytesPerFrame = bytesPerFrame,
                mChannelsPerFrame = (uint)_channels,
                mBitsPerChannel = 32u,
                mReserved = 0u
            };

            // KEEP DELEGATE ROOTED ON INSTANCE FOR LIFETIME OF AUDIOQUEUE
            _callbackDelegate = OnAudioQueueOutput;

            IntPtr aq = IntPtr.Zero;
            int status = AudioQueueNewOutput(
                ref asbd,
                _callbackDelegate,
                IntPtr.Zero,
                IntPtr.Zero,
                IntPtr.Zero,
                0u,
                out aq
            );

            if (status != 0 || aq == IntPtr.Zero) {
                errorMsg = string.Format("AudioQueueNewOutput failed (OSStatus {0}).", status);
                return false;
            }

            _queue = aq;
            uint bufferBytes = (uint)(_framesPerBuffer * _channels * 4);
            _slots = new QueueBufferSlot[BufferCount];

            for (int i = 0; i < BufferCount; i++) {
                IntPtr bufPtr = IntPtr.Zero;
                int allocStatus = AudioQueueAllocateBuffer(_queue, bufferBytes, out bufPtr);
                if (allocStatus != 0 || bufPtr == IntPtr.Zero) {
                    errorMsg = string.Format("AudioQueueAllocateBuffer failed (OSStatus {0}).", allocStatus);
                    Close();
                    return false;
                }

                IntPtr dataPtr = Marshal.ReadIntPtr(bufPtr, AudioDataOffset);
                _slots[i] = new QueueBufferSlot {
                    BufferPtr = bufPtr,
                    AudioDataPtr = dataPtr,
                    InFlight = false,
                    FramesInBuffer = 0
                };
            }

            int startStatus = AudioQueueStart(_queue, IntPtr.Zero);
            if (startStatus != 0) {
                errorMsg = string.Format("AudioQueueStart failed (OSStatus {0}).", startStatus);
                Close();
                return false;
            }

            return true;
        }

        public bool Pause() {
            if (_queue == IntPtr.Zero) {
                return false;
            }
            return AudioQueuePause(_queue) == 0;
        }

        public bool Resume() {
            if (_queue == IntPtr.Zero) {
                return false;
            }
            return AudioQueueStart(_queue, IntPtr.Zero) == 0;
        }

        public void Reset() {
            if (_queue == IntPtr.Zero) {
                return;
            }
            AudioQueueReset(_queue);
            DrainReturnedQueue();
            if (_slots != null) {
                for (int i = 0; i < _slots.Length; i++) {
                    _slots[i].InFlight = false;
                    _slots[i].FramesInBuffer = 0;
                }
            }
        }

        public int ReclaimCompletedFrames(out int completedBlocks) {
            completedBlocks = 0;
            if (_slots == null || _queue == IntPtr.Zero) {
                return 0;
            }

            int completedFrames = 0;
            IntPtr returnedPtr;
            while (_returnedBuffers.TryDequeue(out returnedPtr)) {
                for (int i = 0; i < _slots.Length; i++) {
                    QueueBufferSlot slot = _slots[i];
                    if (slot.BufferPtr == returnedPtr && slot.InFlight) {
                        slot.InFlight = false;
                        completedFrames += slot.FramesInBuffer;
                        slot.FramesInBuffer = 0;
                        completedBlocks++;
                        break;
                    }
                }
            }

            return completedFrames;
        }

        public bool WriteBlock(float[] interleavedFloats, int frameCount) {
            if (_slots == null || _queue == IntPtr.Zero || interleavedFloats == null || frameCount <= 0) {
                return false;
            }

            QueueBufferSlot freeSlot = null;
            for (int i = 0; i < _slots.Length; i++) {
                if (!_slots[i].InFlight) {
                    freeSlot = _slots[i];
                    break;
                }
            }
            if (freeSlot == null) {
                return false;
            }

            int clampedFrames = Math.Min(frameCount, _framesPerBuffer);
            int sampleCount = clampedFrames * _channels;
            int byteSize = sampleCount * 4;

            Marshal.Copy(interleavedFloats, 0, freeSlot.AudioDataPtr, sampleCount);
            Marshal.WriteInt32(freeSlot.BufferPtr, AudioDataByteSizeOffset, byteSize);

            freeSlot.InFlight = true;
            freeSlot.FramesInBuffer = clampedFrames;

            int enqStatus = AudioQueueEnqueueBuffer(_queue, freeSlot.BufferPtr, 0u, IntPtr.Zero);
            if (enqStatus != 0) {
                freeSlot.InFlight = false;
                freeSlot.FramesInBuffer = 0;
                return false;
            }

            return true;
        }

        public void Drain() {
            // NON-BLOCKING RING DRAINS VIA RECLAIMCOMPLETEDFRAMES
        }

        private void DrainReturnedQueue() {
            IntPtr ignored;
            while (_returnedBuffers.TryDequeue(out ignored)) {
            }
        }

        public void Close() {
            if (_queue != IntPtr.Zero) {
                try { AudioQueueStop(_queue, true); } catch { }
                try { AudioQueueDispose(_queue, true); } catch { }
                _queue = IntPtr.Zero;
            }
            _slots = null;
            DrainReturnedQueue();
        }

        public void Dispose() {
            if (_disposed) {
                return;
            }
            _disposed = true;
            Close();
            _bufferEvent.Dispose();
        }
    }
}
