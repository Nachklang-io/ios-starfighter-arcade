import AVFoundation
import CAudioRing
import os

/// Plays the core's Int16 stereo stream through AVAudioEngine.
///
/// Threading: `write` is called from the emulation thread (producer), the source node's
/// render block runs on the real-time audio thread (consumer); they only share the
/// lock-free ring. Everything else is main-thread API.
public final class AudioOutput: @unchecked Sendable {
    public struct Statistics: Sendable, Equatable {
        public let bufferedFrames: Int
        public let capacityFrames: Int
        public let underruns: UInt64
    }

    private let engine = AVAudioEngine()
    private let ring: OpaquePointer
    private var sourceNode: AVAudioSourceNode?
    private var sampleRate: Double = 0
    private let lock = OSAllocatedUnfairLock()
    private var volume: Float = 1

    public init(capacityFrames: Int = 8192) {
        ring = ar_create(capacityFrames)
    }

    deinit {
        engine.stop()
        ar_destroy(ring)
    }

    /// (Re)builds the graph for the core's sample rate. The engine converts to the
    /// hardware rate itself. Call from the main thread before `start()`.
    public func configure(sampleRate: Double) {
        guard sampleRate > 0, sampleRate != self.sampleRate else { return }
        engine.stop()
        if let sourceNode { engine.detach(sourceNode) }

        self.sampleRate = sampleRate
        // ~3 frames at 60 fps of cushion before playback (re)starts.
        let prime = Int(sampleRate / 60 * 3)
        let ring = self.ring
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let node = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard buffers.count >= 2,
                  let left = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let right = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let frames = Int(frameCount)
            let read = ar_render(ring, left, right, frames, prime)
            if read < frames {
                (left + read).update(repeating: 0, count: frames - read)
                (right + read).update(repeating: 0, count: frames - read)
            }
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = volume
        sourceNode = node
    }

    public func start() throws {
        guard sourceNode != nil, !engine.isRunning else { return }
        ar_clear(ring)
        engine.prepare()
        try engine.start()
    }

    public func stop() {
        engine.stop()
        ar_clear(ring)
    }

    public var isRunning: Bool { engine.isRunning }

    public func setVolume(_ value: Float) {
        volume = max(0, min(1, value))
        engine.mainMixerNode.outputVolume = volume
    }

    /// Producer side; called on the emulation thread. Drops audio if the ring is full
    /// (that only happens while the output is stopped).
    public func write(_ samples: UnsafePointer<Int16>, frames: Int) {
        _ = ar_write(ring, samples, frames)
    }

    public var statistics: Statistics {
        Statistics(bufferedFrames: ar_available(ring), capacityFrames: ar_capacity(ring), underruns: ar_underruns(ring))
    }
}
