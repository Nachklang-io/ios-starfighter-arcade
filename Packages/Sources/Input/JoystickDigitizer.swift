import CoreGraphics
import Emulator

/// Turns an analog stick vector into one of 8 directions (or none).
///
/// - Dead zone: magnitudes below `deadZone` (fraction of the radius) are neutral;
///   once engaged, the stick releases only below `deadZone * releaseFactor`.
/// - Hysteresis: each of the 8 sectors is 45° wide; the current direction is kept
///   until the angle leaves it by more than `angularHysteresis` degrees, so a thumb
///   resting on a sector border does not flicker between two directions.
public struct JoystickDigitizer: Sendable {
    public enum Direction: Int, Sendable, CaseIterable {
        // Counter-clockwise from +x, screen y pointing down mapped to "up" = negative y.
        case right, upRight, up, upLeft, left, downLeft, down, downRight

        public var buttons: JoypadButtons {
            switch self {
            case .right: [.right]
            case .upRight: [.up, .right]
            case .up: [.up]
            case .upLeft: [.up, .left]
            case .left: [.left]
            case .downLeft: [.down, .left]
            case .down: [.down]
            case .downRight: [.down, .right]
            }
        }

        var centerAngle: Double { Double(rawValue) * 45 }
    }

    public var deadZone: Double
    public var releaseFactor: Double
    public var angularHysteresis: Double
    /// When false, diagonals are not produced (4-way games); unused by the Galaga titles.
    public var allowsDiagonals: Bool

    public private(set) var direction: Direction?

    public init(deadZone: Double = 0.22, releaseFactor: Double = 0.7, angularHysteresis: Double = 8, allowsDiagonals: Bool = true) {
        self.deadZone = deadZone
        self.releaseFactor = releaseFactor
        self.angularHysteresis = angularHysteresis
        self.allowsDiagonals = allowsDiagonals
    }

    /// - Parameter vector: offset from the stick centre divided by the radius
    ///   (UIKit coordinates: +y is down). Returns the new direction.
    @discardableResult
    public mutating func update(vector: CGVector) -> Direction? {
        let magnitude = (vector.dx * vector.dx + vector.dy * vector.dy).squareRoot()
        let threshold = direction == nil ? deadZone : deadZone * releaseFactor
        guard magnitude >= threshold else {
            direction = nil
            return nil
        }
        var angle = atan2(-vector.dy, vector.dx) * 180 / .pi
        if angle < 0 { angle += 360 }

        let sector = allowsDiagonals ? 45.0 : 90.0
        if let current = direction, isAllowed(current) {
            let half = sector / 2 + angularHysteresis
            if angularDistance(angle, current.centerAngle) <= half { return current }
        }
        let index = Int((angle / sector).rounded()) % Int(360 / sector)
        direction = Direction(rawValue: allowsDiagonals ? index : index * 2)
        return direction
    }

    public mutating func reset() { direction = nil }

    private func isAllowed(_ d: Direction) -> Bool { allowsDiagonals || d.rawValue % 2 == 0 }

    private func angularDistance(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? 360 - d : d
    }
}
