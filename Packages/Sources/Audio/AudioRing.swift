import CAudioRing

/// Swift face of the C SPSC ring buffer (see CAudioRing.h). One producer thread, one
/// consumer thread; `render` is real-time safe.
public final class AudioRing: @unchecked Sendable {
    let raw: OpaquePointer

    public init(capacityFrames: Int) {
        raw = ar_create(capacityFrames)
    }

    deinit { ar_destroy(raw) }

    @discardableResult
    public func write(_ samples: UnsafePointer<Int16>, frames: Int) -> Int {
        ar_write(raw, samples, frames)
    }

    /// Fills `left`/`right` (non-interleaved float); returns frames delivered, rest is the caller's silence.
    public func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, frames: Int, primeFrames: Int) -> Int {
        ar_render(raw, left, right, frames, primeFrames)
    }

    public func clear() { ar_clear(raw) }
    public var available: Int { ar_available(raw) }
    public var capacity: Int { ar_capacity(raw) }
    public var underruns: UInt64 { ar_underruns(raw) }
}
