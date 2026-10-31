import Foundation

/// Which way the interface is turned; decides which device axes are "screen right" and "screen up".
public enum TiltOrientation: Sendable {
    case portrait, portraitUpsideDown
    /// UIInterfaceOrientation.landscapeRight: device turned counter-clockwise (home indicator on the right).
    case landscapeRight
    /// UIInterfaceOrientation.landscapeLeft: device turned clockwise.
    case landscapeLeft
}

/// Turns CoreMotion's gravity vector into what a driving game needs: a wheel angle (rotating
/// the device in the screen plane, like a steering wheel) and a pitch (tilting the top edge
/// away from or towards the player). Pure maths, independent of CoreMotion, so it is unit tested.
public enum TiltMapper {
    public struct Pose: Sendable, Equatable {
        /// Radians; positive = wheel turned right (device rotated clockwise as seen by the player).
        public var wheel: Double
        /// Radians; positive = top edge tilted away from the player (screen faces more upward).
        public var pitch: Double
    }

    /// `gravity` is CoreMotion's `deviceMotion.gravity` (device axes: +x right, +y up, +z out of the screen).
    public static func pose(gravityX gx: Double, y gy: Double, z gz: Double, orientation: TiltOrientation) -> Pose {
        let right: Double
        let up: Double
        switch orientation {
        case .portrait: (right, up) = (gx, gy)
        case .portraitUpsideDown: (right, up) = (-gx, -gy)
        case .landscapeRight: (right, up) = (-gy, gx)
        case .landscapeLeft: (right, up) = (gy, -gx)
        }
        // Upright, gravity points to screen-down (up = -1). Turning the device clockwise by θ
        // makes gravity appear rotated counter-clockwise on screen: right = sin θ, up = -cos θ.
        let wheel = atan2(right, -up)
        // Face-up (screen towards the sky) gives gz = -1: tilting the top edge away makes gz negative.
        let pitch = atan2(-gz, hypot(right, up))
        return Pose(wheel: wheel, pitch: pitch)
    }

    /// Steering -1…1 from a wheel angle: dead zone, then linear up to full lock.
    public static func steering(wheel: Double, deadZone: Double = 4 * .pi / 180, fullLock: Double = 35 * .pi / 180,
                                sensitivity: Double = 1) -> Double {
        axis(wheel, deadZone: deadZone, full: fullLock / max(sensitivity, 0.1))
    }

    /// Accelerator and brake 0…1 from the pitch relative to the neutral (calibrated) pitch.
    public static func pedals(pitch: Double, neutral: Double, deadZone: Double = 4 * .pi / 180,
                              range: Double = 20 * .pi / 180) -> (gas: Double, brake: Double) {
        let delta = pitch - neutral
        return (gas: max(0, axis(delta, deadZone: deadZone, full: range)),
                brake: max(0, axis(-delta, deadZone: deadZone, full: range)))
    }

    /// Signed value past the dead zone, scaled so that `full` radians gives 1.
    private static func axis(_ value: Double, deadZone: Double, full: Double) -> Double {
        let magnitude = abs(value)
        guard magnitude > deadZone, full > deadZone else { return 0 }
        return (value < 0 ? -1 : 1) * min(1, (magnitude - deadZone) / (full - deadZone))
    }
}
