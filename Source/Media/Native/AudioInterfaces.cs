using System;
using System.Collections.Generic;
using System.Threading;

namespace PSBoombox {
    internal interface IAudioDecoder : IDisposable {
        int SampleRate { get; }
        int Channels { get; }
        int DurationMs { get; }
        bool EndOfStream { get; }

        bool Open(string pathOrUrl, int targetSampleRate, int targetChannels, out string errorMsg);
        bool TryReconfigureSampleRate(int sampleRate, out string errorMsg);
        int ReadFloatFrames(float[] destination, int frameCount);
        bool Seek(int targetMs);
        void Close();
    }

    internal interface IAudioOutput : IDisposable {
        WaitHandle WaitEvent { get; }
        bool IsOpen { get; }
        bool IsBlockingWrite { get; }
        bool HasFreeSlot { get; }
        bool HasInFlightBuffers { get; }
        int SampleRate { get; }
        int Channels { get; }
        int FramesPerBuffer { get; }

        bool Open(int sampleRate, int channels, int framesPerBuffer, out string errorMsg);
        void Close();
        bool Pause();
        bool Resume();
        void Reset();
        int ReclaimCompletedFrames(out int completedBlocks);
        bool WriteBlock(float[] interleavedFloats, int frameCount);
        void Drain();
    }

    internal interface IRadioAudioEncoder : IDisposable {
        bool Initialize(int bitrateKbps, out string errorMsg);
        List<byte[]> EncodePcmFrame(byte[] pcmBytes, int byteCount);
    }
}
