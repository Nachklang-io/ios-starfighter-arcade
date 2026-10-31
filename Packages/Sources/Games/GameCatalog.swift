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
    case arkanoid
    case arkanoid2
    case outrun
    case marble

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

/// How the game is played on the touchscreen.
public enum ControlScheme: String, Sendable, Codable {
    /// Steering pad plus fire buttons (the default).
    case stickAndFire
    /// Spinner/dial game (Arkanoid): dragging a finger turns the dial, like a trackball.
    case paddle
    /// Trackball game (Marble Madness): dragging on the picture rolls the ball, like a trackball.
    case trackball
    /// Driving game (OutRun): analog steering wheel, accelerator and brake, optionally by tilting the device.
    case driving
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
    public var controls: ControlScheme = .stickAndFire
    /// Width / height of the picture as shown (after the cabinet rotation).
    public var displayAspect: Double = 0.75
    /// `.paddle` games: dial counts (core mouse units) that move the paddle across the whole
    /// playfield. A finger sweep across the paddle zone produces exactly this many.
    public var paddleSweepUnits: Double = 0
    /// Pointer games: core mouse units that move the dial/ball by one emulated pixel
    /// (100 / the driver's sensitivity percentage).
    public var pointerUnitsPerPixel: Double = 1
    /// Width of the emulated picture in pixels after rotation (for finger-to-pixel scaling).
    public var nativePictureWidth: Double = 224
    /// The game's trackball axes run along the isometric diagonals (Marble Madness): a finger move on
    /// the screen has to be mixed into both axes so that the ball rolls the way the finger moves.
    public var isometricPointer = false

    public var zipFileName: String { "\(shortname).zip" }

    public var primaryVariant: GameVariant {
        GameVariant(shortname: shortname, label: alternates.isEmpty ? "" : "Set 1", roms: roms)
    }

    /// Primary first, then the alternates.
    public var variants: [GameVariant] { [primaryVariant] + alternates }
}

/// The games this app ships. ROM lists generated from mame2003-plus commit 90149e76.
public enum GameCatalog {
    public static let all: [GameDescriptor] = [galaga, galaga3a, galaga88, arkanoid, arkanoid2, outrun, marble]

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

    // Arkanoid (US), 1986 – arkanoid.c, `arknoidu` (clone of arkanoid). The ZIP carries the parent's
    // shared ROMs, so it is self-contained. Spinner game: the core reads a dial, which we feed
    // from finger drags as relative mouse movement (dial sensitivity 30 %: ≈3.3 units per count).
    static let arkanoid = GameDescriptor(
        id: .arkanoid, shortname: "arknoidu", title: "Arkanoid", year: 1986, driver: "arkanoid.c", declaredButtons: 1,
        stick: .horizontal, defaultButtons: 1,
        roms: [
            ROMEntry(name: "a75-19.bin", size: 32768, crc: 0xD3AD37D7),
            ROMEntry(name: "a75-18.bin", size: 32768, crc: 0xCDC08301),
            ROMEntry(name: "arknoidu.uc", size: 2048, crc: 0xDE518E47),
            ROMEntry(name: "a75_03.rom", size: 32768, crc: 0x038B74BA),
            ROMEntry(name: "a75_04.rom", size: 32768, crc: 0x71FAE199),
            ROMEntry(name: "a75_05.rom", size: 32768, crc: 0xC76374E2),
            ROMEntry(name: "07.bpr", size: 512, crc: 0x0AF8B289),
            ROMEntry(name: "08.bpr", size: 512, crc: 0xABB002FB),
            ROMEntry(name: "09.bpr", size: 512, crc: 0xA7C6C277),
        ],
        controls: .paddle, displayAspect: 3.0 / 4.0, paddleSweepUnits: 1700,
        pointerUnitsPerPixel: 100.0 / 30.0, nativePictureWidth: 224
    )

    // Arkanoid - Revenge of DOH (World), 1987 – tnzs.c. Dial sensitivity 70 %.
    static let arkanoid2 = GameDescriptor(
        id: .arkanoid2, shortname: "arknoid2", title: "Arkanoid: Revenge of DOH", year: 1987, driver: "tnzs.c", declaredButtons: 1,
        stick: .horizontal, defaultButtons: 1,
        roms: [
            ROMEntry(name: "b08_05.11c", size: 65536, crc: 0x136EDF9D),
            ROMEntry(name: "b08_13.3e", size: 65536, crc: 0xE8035EF1),
            ROMEntry(name: "b08-01.13a", size: 131072, crc: 0x2CCC86B4),
            ROMEntry(name: "b08-02.10a", size: 131072, crc: 0x056A985F),
            ROMEntry(name: "b08-03.7a", size: 131072, crc: 0x274A795F),
            ROMEntry(name: "b08-04.4a", size: 131072, crc: 0x9754F703),
            ROMEntry(name: "b08-08.15f", size: 512, crc: 0xA4F7EBD9),
            ROMEntry(name: "b08-07.16f", size: 512, crc: 0xEA34D9F7),
        ],
        controls: .paddle, displayAspect: 3.0 / 4.0, paddleSweepUnits: 500,
        pointerUnitsPerPixel: 100.0 / 70.0, nativePictureWidth: 224
    )

    /// Out Run (set 2) = `outruna` in mame2003-plus: set 1 with different program ROMs (`10380b`…).
    /// (An OutRun ZIP from a newer MAME has different sprite ROM dumps that this core rejects; use sets matching the core's DAT.)
    static let outrunSet2 = GameVariant(shortname: "outruna", label: "Set 2", roms: [
        ROMEntry(name: "10380b", size: 65536, crc: 0x1F6CADAD),
        ROMEntry(name: "10382b", size: 65536, crc: 0xC4C3FA1A),
        ROMEntry(name: "10381a", size: 65536, crc: 0xBE8C412B),
        ROMEntry(name: "10383b", size: 65536, crc: 0x10A2014A),
        ROMEntry(name: "10268", size: 32768, crc: 0x95344B04),
        ROMEntry(name: "10232", size: 32768, crc: 0x776BA1EB),
        ROMEntry(name: "10267", size: 32768, crc: 0xA85BB823),
        ROMEntry(name: "10231", size: 32768, crc: 0x8908BCBF),
        ROMEntry(name: "10266", size: 32768, crc: 0x9F6F1A74),
        ROMEntry(name: "10230", size: 32768, crc: 0x686F5E50),
        ROMEntry(name: "10371", size: 131072, crc: 0x0A1C98DE),
        ROMEntry(name: "10372", size: 131072, crc: 0x1640AD1F),
        ROMEntry(name: "10373", size: 131072, crc: 0x339F8E64),
        ROMEntry(name: "10374", size: 131072, crc: 0x22744340),
        ROMEntry(name: "10375", size: 131072, crc: 0x62A472BD),
        ROMEntry(name: "10376", size: 131072, crc: 0x8337ACE7),
        ROMEntry(name: "10377", size: 131072, crc: 0xC86DAECB),
        ROMEntry(name: "10378", size: 131072, crc: 0x544068FD),
        ROMEntry(name: "10187", size: 32768, crc: 0xA10ABAA9),
        ROMEntry(name: "10193", size: 32768, crc: 0xBCD10DDE),
        ROMEntry(name: "10192", size: 32768, crc: 0x770F1270),
        ROMEntry(name: "10191", size: 32768, crc: 0x20A284AB),
        ROMEntry(name: "10190", size: 32768, crc: 0x7CAB70E2),
        ROMEntry(name: "10189", size: 32768, crc: 0x01366B54),
        ROMEntry(name: "10188", size: 32768, crc: 0xBAD30AD9),
        ROMEntry(name: "10327a", size: 65536, crc: 0xE28A5BAF),
        ROMEntry(name: "10329a", size: 65536, crc: 0xDA131C81),
        ROMEntry(name: "10328a", size: 65536, crc: 0xD5EC5E5D),
        ROMEntry(name: "10330a", size: 65536, crc: 0xBA9EC82A),
        ROMEntry(name: "10185", size: 32768, crc: 0x22794426),
    ])

    /// Out Run (set 3) = `outrunb` in mame2003-plus: bootleg-style program ROMs (`orun_*`), same hardware.
    static let outrunBootleg = GameVariant(shortname: "outrunb", label: "Set 3", roms: [
        ROMEntry(name: "orun_mn.rom", size: 65536, crc: 0xCDDCEEA2),
        ROMEntry(name: "orun_ml.rom", size: 65536, crc: 0x9CFC07D5),
        ROMEntry(name: "orun_mm.rom", size: 65536, crc: 0x3092D857),
        ROMEntry(name: "orun_mk.rom", size: 65536, crc: 0x30A1C496),
        ROMEntry(name: "10268", size: 32768, crc: 0x95344B04),
        ROMEntry(name: "10232", size: 32768, crc: 0x776BA1EB),
        ROMEntry(name: "10267", size: 32768, crc: 0xA85BB823),
        ROMEntry(name: "10231", size: 32768, crc: 0x8908BCBF),
        ROMEntry(name: "10266", size: 32768, crc: 0x9F6F1A74),
        ROMEntry(name: "10230", size: 32768, crc: 0x686F5E50),
        ROMEntry(name: "orun_1.rom", size: 65536, crc: 0x77377E00),
        ROMEntry(name: "orun_17.rom", size: 65536, crc: 0x4F784236),
        ROMEntry(name: "orun_2.rom", size: 65536, crc: 0x2C0E7277),
        ROMEntry(name: "orun_18.rom", size: 65536, crc: 0x8D459356),
        ROMEntry(name: "orun_3.rom", size: 65536, crc: 0x69ECC975),
        ROMEntry(name: "orun_19.rom", size: 65536, crc: 0xEE4F7154),
        ROMEntry(name: "orun_4.rom", size: 65536, crc: 0x54761E57),
        ROMEntry(name: "orun_20.rom", size: 65536, crc: 0xC2825654),
        ROMEntry(name: "orun_5.rom", size: 65536, crc: 0xB6A8D0E2),
        ROMEntry(name: "orun_21.rom", size: 65536, crc: 0xE9880AA3),
        ROMEntry(name: "orun_6.rom", size: 65536, crc: 0xA00D0676),
        ROMEntry(name: "orun_22.rom", size: 65536, crc: 0xEF7D06FE),
        ROMEntry(name: "orun_7.rom", size: 65536, crc: 0xD632D8A2),
        ROMEntry(name: "orun_23.rom", size: 65536, crc: 0xDC286DC2),
        ROMEntry(name: "orun_8.rom", size: 65536, crc: 0xDA398368),
        ROMEntry(name: "orun_24.rom", size: 65536, crc: 0x1222AF9F),
        ROMEntry(name: "orun_ma.rom", size: 32768, crc: 0xA3FF797A),
        ROMEntry(name: "10193", size: 32768, crc: 0xBCD10DDE),
        ROMEntry(name: "10192", size: 32768, crc: 0x770F1270),
        ROMEntry(name: "10191", size: 32768, crc: 0x20A284AB),
        ROMEntry(name: "10190", size: 32768, crc: 0x7CAB70E2),
        ROMEntry(name: "10189", size: 32768, crc: 0x01366B54),
        ROMEntry(name: "10188", size: 32768, crc: 0xBAD30AD9),
        ROMEntry(name: "orun_mj.rom", size: 65536, crc: 0xD7F5AAE0),
        ROMEntry(name: "orun_mh.rom", size: 65536, crc: 0x88C2E78F),
        ROMEntry(name: "10328a", size: 65536, crc: 0xD5EC5E5D),
        ROMEntry(name: "orun_mg.rom", size: 65536, crc: 0x74C5FBEC),
        ROMEntry(name: "orun_me.rom", size: 32768, crc: 0x666FE754),
    ])

    // Out Run (set 1), 1986 – outrun.c (Sega System 16). The core is built with HANGON_DIGITAL_CONTROLS:
    // analog steering (stick X; the d-pad works too), Button 1 = accelerate, Button 2 = brake,
    // Button 3 / 4 = low / high gear.
    // Sound samples are optional and not part of the ZIP.
    static let outrun = GameDescriptor(
        id: .outrun, shortname: "outrun", title: "OutRun", year: 1986, driver: "outrun.c", declaredButtons: 1,
        stick: .horizontal, defaultButtons: 1,
        roms: [
            ROMEntry(name: "10380a", size: 65536, crc: 0x434FADBC),
            ROMEntry(name: "10382a", size: 65536, crc: 0x1DDCC04E),
            ROMEntry(name: "10381a", size: 65536, crc: 0xBE8C412B),
            ROMEntry(name: "10383a", size: 65536, crc: 0xDCC586E7),
            ROMEntry(name: "10268", size: 32768, crc: 0x95344B04),
            ROMEntry(name: "10232", size: 32768, crc: 0x776BA1EB),
            ROMEntry(name: "10267", size: 32768, crc: 0xA85BB823),
            ROMEntry(name: "10231", size: 32768, crc: 0x8908BCBF),
            ROMEntry(name: "10266", size: 32768, crc: 0x9F6F1A74),
            ROMEntry(name: "10230", size: 32768, crc: 0x686F5E50),
            ROMEntry(name: "10371", size: 131072, crc: 0x0A1C98DE),
            ROMEntry(name: "10372", size: 131072, crc: 0x1640AD1F),
            ROMEntry(name: "10373", size: 131072, crc: 0x339F8E64),
            ROMEntry(name: "10374", size: 131072, crc: 0x22744340),
            ROMEntry(name: "10375", size: 131072, crc: 0x62A472BD),
            ROMEntry(name: "10376", size: 131072, crc: 0x8337ACE7),
            ROMEntry(name: "10377", size: 131072, crc: 0xC86DAECB),
            ROMEntry(name: "10378", size: 131072, crc: 0x544068FD),
            ROMEntry(name: "10187", size: 32768, crc: 0xA10ABAA9),
            ROMEntry(name: "10193", size: 32768, crc: 0xBCD10DDE),
            ROMEntry(name: "10192", size: 32768, crc: 0x770F1270),
            ROMEntry(name: "10191", size: 32768, crc: 0x20A284AB),
            ROMEntry(name: "10190", size: 32768, crc: 0x7CAB70E2),
            ROMEntry(name: "10189", size: 32768, crc: 0x01366B54),
            ROMEntry(name: "10188", size: 32768, crc: 0xBAD30AD9),
            ROMEntry(name: "10327a", size: 65536, crc: 0xE28A5BAF),
            ROMEntry(name: "10329a", size: 65536, crc: 0xDA131C81),
            ROMEntry(name: "10328a", size: 65536, crc: 0xD5EC5E5D),
            ROMEntry(name: "10330a", size: 65536, crc: 0xBA9EC82A),
            ROMEntry(name: "10185", size: 32768, crc: 0x22794426),
        ],
        alternates: [outrunSet2, outrunBootleg],
        controls: .driving, displayAspect: 4.0 / 3.0
    )

    // Marble Madness (set 1), 1984 – atarisy1.c. Trackball game (sensitivity 30 %); the core reads it
    // as relative mouse movement, which we feed from finger drags on the picture. The driver turns
    // the trackball by 45° (trakball_r: x+y, x-y), so on screen the X axis rolls the ball down-right and
    // Y down-left; `isometricPointer` mixes the finger movement accordingly.
    static let marble = GameDescriptor(
        id: .marble, shortname: "marble", title: "Marble Madness", year: 1984, driver: "atarisy1.c", declaredButtons: 0,
        stick: .horizontal, defaultButtons: 0,
        roms: [
            ROMEntry(name: "136032.205", size: 16384, crc: 0x88D0BE26),
            ROMEntry(name: "136032.206", size: 16384, crc: 0x3C79EF05),
            ROMEntry(name: "136033.623", size: 16384, crc: 0x284ED2E9),
            ROMEntry(name: "136033.624", size: 16384, crc: 0xD541B021),
            ROMEntry(name: "136033.625", size: 16384, crc: 0x563755C7),
            ROMEntry(name: "136033.626", size: 16384, crc: 0x860FEEB3),
            ROMEntry(name: "136033.627", size: 16384, crc: 0xD1DBD439),
            ROMEntry(name: "136033.628", size: 16384, crc: 0x957D6801),
            ROMEntry(name: "136033.229", size: 16384, crc: 0xC81D5C14),
            ROMEntry(name: "136033.630", size: 16384, crc: 0x687A09F7),
            ROMEntry(name: "136033.107", size: 16384, crc: 0xF3B8745B),
            ROMEntry(name: "136033.108", size: 16384, crc: 0xE51EECAA),
            ROMEntry(name: "136033.421", size: 16384, crc: 0x78153DC3),
            ROMEntry(name: "136033.422", size: 16384, crc: 0x2E66300E),
            ROMEntry(name: "136032.107", size: 8192, crc: 0x7A29DC07),
            ROMEntry(name: "136033.137", size: 16384, crc: 0x7A45F5C1),
            ROMEntry(name: "136033.138", size: 16384, crc: 0x7E954A88),
            ROMEntry(name: "136033.139", size: 16384, crc: 0x1EB1BB5F),
            ROMEntry(name: "136033.140", size: 16384, crc: 0x8A82467B),
            ROMEntry(name: "136033.141", size: 16384, crc: 0x52448965),
            ROMEntry(name: "136033.142", size: 16384, crc: 0xB4A70E4F),
            ROMEntry(name: "136033.143", size: 16384, crc: 0x7156E449),
            ROMEntry(name: "136033.144", size: 16384, crc: 0x4C3E4C79),
            ROMEntry(name: "136033.145", size: 16384, crc: 0x9062BE7F),
            ROMEntry(name: "136033.146", size: 16384, crc: 0x14566DCA),
            ROMEntry(name: "136033.149", size: 16384, crc: 0xB6658F06),
            ROMEntry(name: "136033.151", size: 16384, crc: 0x84EE1C80),
            ROMEntry(name: "136033.153", size: 16384, crc: 0xDAA02926),
            ROMEntry(name: "136033.118", size: 512, crc: 0x2101B0ED),
            ROMEntry(name: "136033.119", size: 512, crc: 0x19F6E767),
        ],
        controls: .trackball, displayAspect: 4.0 / 3.0,
        // Measured in the simulator: ≈13 core units roll the ball one picture pixel along an isometric axis;
        // 18 gives a finger-to-ball ratio of roughly 0.85 on the first measurement.
        pointerUnitsPerPixel: 18, nativePictureWidth: 336, isometricPointer: true
    )
}
