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

/// Dial/trackball movement and analog axes, as the core reads them through libretro.
struct PointerAndAnalogTests {
    @Test func pointerDeltaAccumulatesAndIsConsumedOnce() {
        let input = InputState()
        input.addPointerDelta(x: 5, y: -2)
        input.addPointerDelta(x: 3)
        #expect(input.takePointerDelta(port: 0) == (8, -2))
        #expect(input.takePointerDelta(port: 0) == (0, 0))
    }

    @Test func pointerPortsAreIndependent() {
        let input = InputState()
        input.addPointerDelta(x: 4, port: 1)
        #expect(input.takePointerDelta(port: 0) == (0, 0))
        #expect(input.takePointerDelta(port: 1) == (4, 0))
    }

    @Test func analogSourcesAddUpAndClamp() {
        let input = InputState()
        input.setAnalog(AnalogAxes(leftX: 20000), from: .tilt)
        input.setAnalog(AnalogAxes(leftX: 20000, leftY: -100), from: .controller)
        let axes = input.analog(port: 0)
        #expect(axes.leftX == Int16.max)
        #expect(axes.leftY == -100)
    }

    @Test func updateAnalogChangesOnlyOneField() {
        let input = InputState()
        input.updateAnalog(from: .touch) { $0.leftX = 500 }
        input.updateAnalog(from: .touch) { $0.leftY = -700 }
        #expect(input.analog(port: 0) == AnalogAxes(leftX: 500, leftY: -700))
    }

    @Test func clearResetsAnalogAndPointer() {
        let input = InputState()
        input.setAnalog(AnalogAxes(leftX: 1), from: .touch)
        input.addPointerDelta(x: 9)
        input.clear()
        #expect(input.analog(port: 0).isZero)
        #expect(input.takePointerDelta(port: 0) == (0, 0))
    }
}
