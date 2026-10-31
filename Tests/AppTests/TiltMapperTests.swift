import Foundation
import Input
import Testing

struct TiltMapperTests {
    private let deg = Double.pi / 180

    /// Gravity as CoreMotion reports it for a portrait device turned clockwise by `angle` in the screen plane.
    private func gravity(rolledBy angle: Double) -> (Double, Double, Double) {
        // Gravity appears rotated counter-clockwise on screen: (sin a, -cos a) in (right, up).
        (sin(angle), -cos(angle), 0)
    }

    @Test func uprightDeviceIsNeutral() {
        let pose = TiltMapper.pose(gravityX: 0, y: -1, z: 0, orientation: .portrait)
        #expect(abs(pose.wheel) < 1e-9 && abs(pose.pitch) < 1e-9)
    }

    @Test func clockwiseTurnIsPositiveWheel() {
        let g = gravity(rolledBy: 20 * deg)
        let pose = TiltMapper.pose(gravityX: g.0, y: g.1, z: g.2, orientation: .portrait)
        #expect(abs(pose.wheel - 20 * deg) < 1e-9)
    }

    @Test func tiltingTopAwayIsPositivePitch() {
        let a = 25 * deg
        let pose = TiltMapper.pose(gravityX: 0, y: -cos(a), z: -sin(a), orientation: .portrait)
        #expect(abs(pose.pitch - a) < 1e-9)
        #expect(abs(pose.wheel) < 1e-9)
    }

    /// Landscape: the same wheel turn gives the same result when the screen axes are mapped per orientation.
    @Test(arguments: [TiltOrientation.landscapeLeft, .landscapeRight, .portraitUpsideDown])
    func wheelTurnIsOrientationIndependent(orientation: TiltOrientation) {
        // Gravity in screen axes (right, up) for a 20° clockwise turn, then expressed in device axes.
        let right = sin(20 * deg), up = -cos(20 * deg)
        let (gx, gy): (Double, Double)
        switch orientation {
        case .portrait: (gx, gy) = (right, up)
        case .portraitUpsideDown: (gx, gy) = (-right, -up)
        case .landscapeRight: (gx, gy) = (up, -right)     // right = -y, up = +x
        case .landscapeLeft: (gx, gy) = (-up, right)      // right = +y, up = -x
        }
        let pose = TiltMapper.pose(gravityX: gx, y: gy, z: 0, orientation: orientation)
        #expect(abs(pose.wheel - 20 * deg) < 1e-9)
    }

    @Test func steeringHasDeadZoneAndSaturates() {
        #expect(TiltMapper.steering(wheel: 2 * deg) == 0)
        #expect(TiltMapper.steering(wheel: 90 * deg) == 1)
        #expect(TiltMapper.steering(wheel: -90 * deg) == -1)
        let half = TiltMapper.steering(wheel: 19.5 * deg)
        #expect(half > 0.4 && half < 0.6)
    }

    @Test func steeringSensitivityNeedsLessTurn() {
        #expect(TiltMapper.steering(wheel: 15 * deg, sensitivity: 1.5) > TiltMapper.steering(wheel: 15 * deg, sensitivity: 1))
    }

    @Test func pedalsFollowPitchAroundNeutral() {
        let neutral = 60 * deg
        let gas = TiltMapper.pedals(pitch: neutral + 30 * deg, neutral: neutral)
        #expect(gas.gas == 1 && gas.brake == 0)
        let brake = TiltMapper.pedals(pitch: neutral - 30 * deg, neutral: neutral)
        #expect(brake.brake == 1 && brake.gas == 0)
        let rest = TiltMapper.pedals(pitch: neutral + 2 * deg, neutral: neutral)
        #expect(rest.gas == 0 && rest.brake == 0)
    }

    @Test func pedalSwitchHasHysteresis() {
        #expect(!TiltController.schmitt(0.2, wasDown: false))
        #expect(TiltController.schmitt(0.35, wasDown: false))
        #expect(TiltController.schmitt(0.2, wasDown: true))
        #expect(!TiltController.schmitt(0.1, wasDown: true))
    }
}
