import CoreGraphics
import Input
import Testing

struct JoystickDigitizerTests {
    private func vector(angle degrees: Double, magnitude: Double = 0.8) -> CGVector {
        let r = degrees * .pi / 180
        // UIKit: +y is down, so "up" (90°) is negative dy.
        return CGVector(dx: cos(r) * magnitude, dy: -sin(r) * magnitude)
    }

    @Test func deadZoneIsNeutral() {
        var d = JoystickDigitizer(deadZone: 0.2)
        #expect(d.update(vector: CGVector(dx: 0.1, dy: 0.1)) == nil)
    }

    @Test(arguments: [
        (0.0, JoystickDigitizer.Direction.right), (45, .upRight), (90, .up), (135, .upLeft),
        (180, .left), (225, .downLeft), (270, .down), (315, .downRight),
    ])
    func eightSectors(angle: Double, expected: JoystickDigitizer.Direction) {
        var d = JoystickDigitizer()
        #expect(d.update(vector: vector(angle: angle)) == expected)
    }

    @Test func releaseNeedsToDropBelowReducedThreshold() {
        var d = JoystickDigitizer(deadZone: 0.2, releaseFactor: 0.5)
        d.update(vector: vector(angle: 0, magnitude: 0.5))
        #expect(d.update(vector: vector(angle: 0, magnitude: 0.15)) == .right)  // still above 0.1
        #expect(d.update(vector: vector(angle: 0, magnitude: 0.05)) == nil)
    }

    @Test func borderJitterDoesNotFlicker() {
        var d = JoystickDigitizer(angularHysteresis: 8)
        d.update(vector: vector(angle: 20))                   // right (sector -22.5…22.5)
        #expect(d.update(vector: vector(angle: 25)) == .right)  // past border but within hysteresis
        #expect(d.update(vector: vector(angle: 21)) == .right)
        #expect(d.update(vector: vector(angle: 32)) == .upRight) // clearly beyond
        #expect(d.update(vector: vector(angle: 20)) == .upRight) // sticks to new sector
    }

    @Test func fourWayModeHasNoDiagonals() {
        var d = JoystickDigitizer(allowsDiagonals: false)
        #expect(d.update(vector: vector(angle: 40)) == .right)
        d.reset()
        #expect(d.update(vector: vector(angle: 50)) == .up)
    }

    @Test func directionsMapToButtons() {
        #expect(JoystickDigitizer.Direction.upLeft.buttons == [.up, .left])
        #expect(JoystickDigitizer.Direction.down.buttons == [.down])
    }
}
