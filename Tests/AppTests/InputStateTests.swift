import Emulator
import Input
import Testing

struct InputStateTests {
    @Test func sourcesAreMerged() {
        let input = InputState()
        input.set([.left], from: .touch)
        input.set([.b], from: .controller)
        #expect(input.buttons(port: 0) == [.left, .b])
        input.set([], from: .touch)
        #expect(input.buttons(port: 0) == [.b])
        #expect(input.buttons(port: 1) == [])
    }

    @Test func autofirePulsesFromTheFirstFrame() {
        let input = InputState()
        input.setAutofire(.b, halfPeriod: 2)
        input.set([.b, .left], from: .touch)
        let frames = (0..<8).map { _ in input.buttons(port: 0).contains(.b) }
        #expect(frames == [true, true, false, false, true, true, false, false])
        // Non-autofire buttons stay held.
        #expect(input.buttons(port: 0).contains(.left))
    }

    @Test func releasingRestartsTheCycle() {
        let input = InputState()
        input.setAutofire(.b, halfPeriod: 2)
        input.set([.b], from: .touch)
        _ = (0..<3).map { _ in input.buttons(port: 0) }
        input.set([], from: .touch)
        _ = input.buttons(port: 0)
        input.set([.b], from: .touch)
        #expect(input.buttons(port: 0).contains(.b))  // fresh press fires immediately
    }

    @Test func withoutAutofireHoldIsHold() {
        let input = InputState()
        input.set([.b], from: .touch)
        #expect((0..<10).allSatisfy { _ in input.buttons(port: 0).contains(.b) })
    }
}
