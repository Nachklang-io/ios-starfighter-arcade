import Foundation

/// One ROM chip as listed in the core's DAT (`metadata/mame2003-plus.xml`).
/// The core loads ROMs from ZIPs by CRC, so the name here is informational.
public struct ROMEntry: Sendable, Hashable {
    public let name: String
    public let size: UInt32
    public let crc: UInt32
}

public enum GameID: String, Sendable, CaseIterable, Codable, Identifiable {
    case galaga
    case galaga3a
    case galaga88

    public var id: String { rawValue }
}

/// How the stick is presented, derived from the driver's input ports
/// (vendor/mame2003-plus/src/drivers/*.c, INPUT_PORTS_START).
public enum StickMode: String, Sendable, Codable {
    /// IPT_JOYSTICK_LEFT/RIGHT only (galaga: IPF_2WAY).
    case horizontal
    /// Up/down are read as well (gaplus: IPF_8WAY).
    case eightWay
}

/// One ROM set a game can run from. Most games have exactly one (the primary); some have
/// alternative dumps that the core treats as separate drivers (clones with their own ZIP).
public struct GameVariant: Sendable, Hashable, Identifiable {
    /// MAME shortname = ZIP base name the core expects, and the `.hi` file name.
    public let shortname: String
    /// Short label for the picker, e.g. "Set 1".
    public let label: String
    public let roms: [ROMEntry]

    public var id: String { shortname }
    public var zipFileName: String { "\(shortname).zip" }
}

public struct GameDescriptor: Sendable, Identifiable {
    public let id: GameID
    /// MAME shortname; also the ZIP's base name the core expects.
    public let shortname: String
    public let title: String
    public let year: Int
    public let driver: String
    /// Buttons the DAT declares; the frontend narrows this down with the core's input descriptors.
    public let declaredButtons: Int
    public let stick: StickMode
    /// Fire buttons shown by default. Can be fewer than `declaredButtons` when the board
    /// exposes generic inputs the game does not use (Namco System 1).
    public let defaultButtons: Int
    public let roms: [ROMEntry]
    /// Other ROM sets of the same game (clones), selectable when their ZIP is present.
    public var alternates: [GameVariant] = []

    public var zipFileName: String { "\(shortname).zip" }

    public var primaryVariant: GameVariant {
        GameVariant(shortname: shortname, label: alternates.isEmpty ? "" : "Set 1", roms: roms)
    }

    /// Primary first, then the alternates.
    public var variants: [GameVariant] { [primaryVariant] + alternates }
}

/// The games this app ships. ROM lists generated from mame2003-plus commit 90149e76.
public enum GameCatalog {
    public static let all: [GameDescriptor] = [galaga, galaga3a, galaga88]

    public static func descriptor(for id: GameID) -> GameDescriptor {
        all.first { $0.id == id }!
    }

    // Galaga (Namco rev. B), 1981 – galaga.c
    static let galaga = GameDescriptor(
        id: .galaga, shortname: "galaga", title: "Galaga", year: 1981, driver: "galaga.c", declaredButtons: 1,
        stick: .horizontal, defaultButtons: 1,
        roms: [
            ROMEntry(name: "gg1-1b.3p", size: 4096, crc: 0xAB036C9F),
            ROMEntry(name: "gg1-2b.3m", size: 4096, crc: 0xD9232240),
            ROMEntry(name: "gg1-3.2m", size: 4096, crc: 0x753CE503),
            ROMEntry(name: "gg1-4b.2l", size: 4096, crc: 0x499FCC76),
            ROMEntry(name: "gg1-5b.3f", size: 4096, crc: 0xBB5CAAE3),
            ROMEntry(name: "gg1-7b.2c", size: 4096, crc: 0xD016686B),
            ROMEntry(name: "gg1-9.4l", size: 4096, crc: 0x58B2F47C),
            ROMEntry(name: "gg1-11.4d", size: 4096, crc: 0xAD447C80),
            ROMEntry(name: "gg1-10.4f", size: 4096, crc: 0xDD6F1AFC),
            ROMEntry(name: "prom-5.5n", size: 32, crc: 0x54603C6B),
            ROMEntry(name: "prom-4.2n", size: 256, crc: 0x59B6EDAB),
            ROMEntry(name: "prom-3.1c", size: 256, crc: 0x4A04BB6B),
            ROMEntry(name: "prom-1.1d", size: 256, crc: 0x7A2815B4),
            ROMEntry(name: "prom-2.5c", size: 256, crc: 0x77245B66),
        ]
    )

    // Galaga 3 (set 2), 1984 – gaplus.c, clone of gaplus; the ZIP carries the shared gp2-* ROMs.
    static let galaga3a = GameDescriptor(
        id: .galaga3a, shortname: "galaga3a", title: "Galaga 3", year: 1984, driver: "gaplus.c", declaredButtons: 1,
        stick: .eightWay, defaultButtons: 1,
        roms: [
            ROMEntry(name: "gal3_9e.bin", size: 8192, crc: 0xF4845E7F),
            ROMEntry(name: "gal3_9d.bin", size: 8192, crc: 0x86FAC687),
            ROMEntry(name: "gal3_9c.bin", size: 8192, crc: 0xF1B00073),
            ROMEntry(name: "gal3_6l.bin", size: 8192, crc: 0x9EC3DCE5),
            ROMEntry(name: "gp2-7.11c", size: 8192, crc: 0x0621F7DF),
            ROMEntry(name: "gal3_6n.bin", size: 8192, crc: 0x6A2942C5),
            ROMEntry(name: "gp2-1.4b", size: 8192, crc: 0xED8AA206),
            ROMEntry(name: "gal3_9l.bin", size: 8192, crc: 0x8D4DCEBF),
            ROMEntry(name: "gp2-11.11p", size: 8192, crc: 0x57740FF9),
            ROMEntry(name: "gp2-10.11n", size: 8192, crc: 0x6CD8CE11),
            ROMEntry(name: "gp2-12.11r", size: 8192, crc: 0x7316A1F1),
            ROMEntry(name: "gp2-9.11m", size: 8192, crc: 0xE6A9AE67),
            ROMEntry(name: "gp2-3.1p", size: 256, crc: 0xA5091352),
            ROMEntry(name: "gp2-1.1n", size: 256, crc: 0x8BC8022A),
            ROMEntry(name: "gp2-2.2n", size: 256, crc: 0x8DABC20B),
            ROMEntry(name: "gp2-7.6s", size: 256, crc: 0x2FAA3E09),
            ROMEntry(name: "g3_3f.bin", size: 512, crc: 0xD48C0EEF),
            ROMEntry(name: "g3_3e.bin", size: 512, crc: 0x417BA0DC),
            ROMEntry(name: "gp2-4.3f", size: 256, crc: 0x2D9FBDD8),
        ]
    )

    // Galaga '88 (set 1), 1987 – namcos1.c
    /// Galaga '88 (set 2) = `galag88b` in mame2003-plus: identical except for the program ROM
    /// `g8x_p6` (CRC 7E3471D3 in set 1, `g8x_p6x.bin` 403D01C1 in set 2); checked against the DAT.
    static let galaga88Set2 = GameVariant(
        shortname: "galag88b", label: "Set 2",
        roms: galaga88Roms.map { $0.crc == 0x7E3471D3 ? ROMEntry(name: "g8x_p6x.bin", size: $0.size, crc: 0x403D01C1) : $0 })

    static let galaga88Roms: [ROMEntry] = [
        ROMEntry(name: "g81_s0.bin", size: 65536, crc: 0x164A3FDC),
        ROMEntry(name: "g81_s1.bin", size: 65536, crc: 0x16A4B784),
        ROMEntry(name: "g8x_p7.bin", size: 65536, crc: 0xDF75B7FC),
        ROMEntry(name: "g8x_p6.bin", size: 65536, crc: 0x7E3471D3),
        ROMEntry(name: "g81_p5.bin", size: 65536, crc: 0x4FBD3F6C),
        ROMEntry(name: "g81_p1.bin", size: 65536, crc: 0xE68CB351),
        ROMEntry(name: "g81_p0.bin", size: 65536, crc: 0x0F0778CA),
        ROMEntry(name: "ns1-mcu.bin", size: 4096, crc: 0xFFB5C0BD),
        ROMEntry(name: "g81_v0.bin", size: 65536, crc: 0x86921DD4),
        ROMEntry(name: "g81_v1.bin", size: 65536, crc: 0x9C300E16),
        ROMEntry(name: "g81_v2.bin", size: 65536, crc: 0x5316B4B0),
        ROMEntry(name: "g81_v3.bin", size: 65536, crc: 0xDC077AF4),
        ROMEntry(name: "g81_v4.bin", size: 65536, crc: 0xAC0279A7),
        ROMEntry(name: "g81_v5.bin", size: 65536, crc: 0x014DDBA1),
        ROMEntry(name: "g8_chr-8.bin", size: 131072, crc: 0x3862ED0A),
        ROMEntry(name: "g8_chr-0.bin", size: 131072, crc: 0x68559C78),
        ROMEntry(name: "g8_chr-1.bin", size: 131072, crc: 0x3DC0F93F),
        ROMEntry(name: "g8_chr-2.bin", size: 131072, crc: 0xDBF26F1F),
        ROMEntry(name: "g8_chr-3.bin", size: 131072, crc: 0xF5D6CAC5),
        ROMEntry(name: "g8_obj-0.bin", size: 131072, crc: 0xD7112E3F),
        ROMEntry(name: "g8_obj-1.bin", size: 131072, crc: 0x680DB8E7),
        ROMEntry(name: "g8_obj-2.bin", size: 131072, crc: 0x13C97512),
        ROMEntry(name: "g8_obj-3.bin", size: 131072, crc: 0x3ED3941B),
        ROMEntry(name: "g8_obj-4.bin", size: 131072, crc: 0x370FF4AD),
        ROMEntry(name: "g8_obj-5.bin", size: 131072, crc: 0xB0645169),
    ]

    static let galaga88 = GameDescriptor(
        id: .galaga88, shortname: "galaga88", title: "Galaga '88", year: 1987, driver: "namcos1.c", declaredButtons: 3,
        // The NS1 port table wires 4 directions + 3 buttons for every board game; the
        // driver cannot tell which ones Galaga '88 reads. Default: left/right + 1 fire,
        // the full set is available via the "show all cabinet buttons" setting.
        stick: .horizontal, defaultButtons: 1,
        roms: galaga88Roms,
        alternates: [galaga88Set2]
    )
}
