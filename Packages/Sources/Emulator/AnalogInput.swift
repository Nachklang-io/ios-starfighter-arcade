/// RetroPad analog sticks, one value per axis in libretro's range -32768…32767
/// (up and left are negative, like RETRO_DEVICE_ANALOG).
public struct AnalogAxes: Sendable, Equatable {
    public var leftX: Int16
    public var leftY: Int16
    public var rightX: Int16
    public var rightY: Int16

    public init(leftX: Int16 = 0, leftY: Int16 = 0, rightX: Int16 = 0, rightY: Int16 = 0) {
        self.leftX = leftX
        self.leftY = leftY
        self.rightX = rightX
        self.rightY = rightY
    }

    public static let zero = AnalogAxes()

    public var isZero: Bool { self == .zero }

    /// Sum of two sources, clamped to the legal range.
    public func adding(_ other: AnalogAxes) -> AnalogAxes {
        func sum(_ a: Int16, _ b: Int16) -> Int16 {
            Int16(clamping: Int32(a) + Int32(b))
        }
        return AnalogAxes(leftX: sum(leftX, other.leftX), leftY: sum(leftY, other.leftY),
                          rightX: sum(rightX, other.rightX), rightY: sum(rightY, other.rightY))
    }
}
