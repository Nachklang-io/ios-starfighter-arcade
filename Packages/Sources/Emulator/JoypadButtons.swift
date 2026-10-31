import CLibretroBridge

/// RetroPad buttons as a bitset; bit n = RETRO_DEVICE_ID_JOYPAD_* id n.
public struct JoypadButtons: OptionSet, Sendable, Hashable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }

    private init(id: Int32) { rawValue = 1 << UInt32(id) }

    public static let b = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_B)
    public static let y = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_Y)
    public static let select = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_SELECT)
    public static let start = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_START)
    public static let up = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_UP)
    public static let down = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_DOWN)
    public static let left = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_LEFT)
    public static let right = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_RIGHT)
    public static let a = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_A)
    public static let x = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_X)
    public static let l = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_L)
    public static let r = JoypadButtons(id: RETRO_DEVICE_ID_JOYPAD_R)

    public static let directions: JoypadButtons = [.up, .down, .left, .right]

    /// mame2003-plus maps RetroPad Select to "Coin" (src/mame2003/mame2003.c, retro_describe_controls).
    public static let coin = JoypadButtons.select

    public func contains(id: UInt32) -> Bool { id < 32 && rawValue & (1 << id) != 0 }
}
