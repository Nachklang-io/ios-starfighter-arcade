import Audio
import Testing

struct AudioRingTests {
    private func stereo(_ frames: Int, value: Int16) -> [Int16] { [Int16](repeating: value, count: frames * 2) }

    private func render(_ ring: AudioRing, frames: Int, prime: Int) -> (read: Int, left: [Float]) {
        var left = [Float](repeating: -1, count: frames), right = [Float](repeating: -1, count: frames)
        let read = left.withUnsafeMutableBufferPointer { l in
            right.withUnsafeMutableBufferPointer { r in
                ring.render(left: l.baseAddress!, right: r.baseAddress!, frames: frames, primeFrames: prime)
            }
        }
        return (read, left)
    }

    @Test func staysSilentUntilPrimed() {
        let ring = AudioRing(capacityFrames: 1024)
        stereo(100, value: 1000).withUnsafeBufferPointer { _ = ring.write($0.baseAddress!, frames: 100) }
        #expect(render(ring, frames: 64, prime: 200).read == 0)
        #expect(ring.underruns == 0)
        stereo(150, value: 1000).withUnsafeBufferPointer { _ = ring.write($0.baseAddress!, frames: 150) }
        let r = render(ring, frames: 64, prime: 200)
        #expect(r.read == 64)
        #expect(abs(r.left[0] - 1000.0 / 32768) < 1e-6)
    }

    @Test func runningDryCountsOneUnderrunAndReprimes() {
        let ring = AudioRing(capacityFrames: 1024)
        stereo(300, value: 1).withUnsafeBufferPointer { _ = ring.write($0.baseAddress!, frames: 300) }
        #expect(render(ring, frames: 256, prime: 200).read == 256)
        #expect(render(ring, frames: 256, prime: 200).read == 44)
        #expect(ring.underruns == 1)
        #expect(render(ring, frames: 64, prime: 200).read == 0)  // waiting for cushion again
    }

    @Test func overflowIsDroppedNotWrapped() {
        let ring = AudioRing(capacityFrames: 128)
        let written = stereo(200, value: 5).withUnsafeBufferPointer { ring.write($0.baseAddress!, frames: 200) }
        #expect(written == 128)
        #expect(ring.available == 128)
    }

    @Test func wrapsAroundCorrectly() {
        let ring = AudioRing(capacityFrames: 100)
        for i in 0..<10 {
            stereo(70, value: Int16(i)).withUnsafeBufferPointer { _ = ring.write($0.baseAddress!, frames: 70) }
            let r = render(ring, frames: 70, prime: 0)
            #expect(r.read == 70)
            #expect(r.left.allSatisfy { abs($0 - Float(i) / 32768) < 1e-6 })
        }
    }
}
