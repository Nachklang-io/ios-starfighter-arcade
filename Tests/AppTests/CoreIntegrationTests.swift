import CoreGraphics
import Emulator
import Foundation
import Games
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Runs the real core headless (no thread, no display link) on the bundled ROMs.
/// `.serialized`: libretro is process-global, only one core can be loaded at a time.
@Suite(.serialized)
struct CoreIntegrationTests {
    final class Recorder: LibretroCoreHost {
        var frames = 0
        var lastFrame: (data: [UInt8], width: Int, height: Int, pitch: Int, format: PixelFormat)?
        var audioFrames = 0
        var polls = 0
        var held: JoypadButtons = []
        /// Digital presses for player 2 (port 1) and analog sticks, for the driving-game tests.
        var held2: JoypadButtons = []
        var analog: [AnalogAxes] = [.zero, .zero]

        func core(_ core: LibretroCore, didRender frame: VideoFrame) {
            frames += 1
            let bytes = Array(UnsafeRawBufferPointer(start: frame.pixels, count: frame.pitch * frame.height))
            lastFrame = (bytes, frame.width, frame.height, frame.pitch, frame.format)
        }

        func core(_ core: LibretroCore, didProduceAudio samples: UnsafePointer<Int16>, frames: Int) {
            audioFrames += frames
        }

        func core(_ core: LibretroCore, buttonsFor port: Int) -> JoypadButtons {
            if port == 0 { polls += 1 }
            return port == 0 ? held : (port == 1 ? held2 : [])
        }

        func core(_ core: LibretroCore, analogFor port: Int) -> AnalogAxes {
            port < analog.count ? analog[port] : .zero
        }
    }

    static func makeCore(tate: Bool = false) throws -> (LibretroCore, Recorder, URL) {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("core-\(UUID().uuidString)")
        let library = RomLibrary(directory: base.appendingPathComponent("roms"))
        try FileManager.default.createDirectory(at: library.directory, withIntermediateDirectories: true)
        try library.install(from: TestRoms.directory)
        let options = [
            "mame2003-plus_skip_disclaimer": "enabled",
            "mame2003-plus_skip_warnings": "enabled",
            "mame2003-plus_tate_mode": tate ? "enabled" : "disabled",
            "mame2003-plus_sample_rate": "48000",
            "mame2003-plus_input_interface": "retropad",
        ]
        let core = LibretroCore(configuration: .init(
            systemDirectory: base.appendingPathComponent("system"),
            saveDirectory: base.appendingPathComponent("save"),
            options: options))
        let recorder = Recorder()
        core.host = recorder
        return (core, recorder, library.directory)
    }

    @Test(arguments: TestRoms.games)
    func gameLoadsAndProducesVideoAndAudio(game: GameDescriptor) throws {
        let (core, recorder, roms) = try Self.makeCore()
        defer { core.unload() }
        try core.load(gameAt: roms.appendingPathComponent(game.zipFileName))

        #expect(core.avInfo.fps > 59 && core.avInfo.fps < 62)
        #expect(core.avInfo.sampleRate == 48000)
        // Vertical cabinets are ROT90. With TATE off and SET_ROTATION accepted, the core
        // hands rotation to the frontend: 3 = 270° counter-clockwise = 90° clockwise.
        // Horizontal ones (OutRun, Marble Madness) come unrotated.
        let vertical = game.displayAspect < 1
        #expect(vertical ? [1, 3].contains(core.rotation) : core.rotation == 0)

        for _ in 0..<180 { core.runFrame() }
        let frame = try #require(recorder.lastFrame)
        #expect(recorder.frames >= 170)
        // The native raster is horizontal before rotation (288x224 on Namco boards).
        #expect(frame.width > frame.height)
        // 48000 Hz / ~60 fps ≈ 800 stereo frames per video frame.
        let perFrame = Double(recorder.audioFrames) / 180
        #expect(perFrame > 700 && perFrame < 900)
        #expect(recorder.polls >= 170)
        // The picture is shown at the catalog's aspect (3:4 portrait, 4:3 landscape).
        let display = core.avInfo.geometry.displayAspectRatio(frameWidth: frame.width, frameHeight: frame.height, rotation: core.rotation)
        #expect(abs(display - game.displayAspect) < 0.001)

        try? Self.writePNG(frame, name: "\(game.shortname)-attract")
    }

    @Test func coinAndStartReachTheGame() throws {
        let (core, recorder, roms) = try Self.makeCore()
        defer { core.unload() }
        try core.load(gameAt: roms.appendingPathComponent("galaga.zip"))
        #expect(core.inputDescriptors.contains { 1 << $0.id == JoypadButtons.coin.rawValue && $0.description == "Coin" })

        for _ in 0..<1500 { core.runFrame() }      // power-on self test (~10 s) + attract
        recorder.held = .coin
        for _ in 0..<6 { core.runFrame() }
        recorder.held = []
        for _ in 0..<60 { core.runFrame() }
        let afterCoin = try #require(recorder.lastFrame)
        try? Self.writePNG(afterCoin, name: "galaga-credit")

        recorder.held = .start
        for _ in 0..<6 { core.runFrame() }
        recorder.held = []
        for _ in 0..<240 { core.runFrame() }
        let inGame = try #require(recorder.lastFrame)
        try? Self.writePNG(inGame, name: "galaga-ingame")
        #expect(afterCoin.data != inGame.data)
    }

    @Test(arguments: TestRoms.games.filter { $0.defaultButtons > 0 })
    func fireIsRetroPadB(game: GameDescriptor) throws {
        let (core, _, roms) = try Self.makeCore()
        defer { core.unload() }
        try core.load(gameAt: roms.appendingPathComponent(game.zipFileName))
        let p1 = core.inputDescriptors.filter { $0.port == 0 }
        // Core descriptors (port 0): 0 = B = Button 1 / Fire, 8 = A = Button 2, 1 = Y = Button 3.
        #expect(p1.contains { 1 << $0.id == JoypadButtons.b.rawValue })
    }

    /// Every ROM set the catalog knows (clones included) that is present must actually boot in the core.
    @Test(arguments: TestRoms.games.flatMap { game in game.variants.map { (game, $0) } }
        .filter { $0.0.controls == .driving || $0.0.alternates.isEmpty == false })
    func everyPresentVariantBoots(game: GameDescriptor, variant: GameVariant) throws {
        let (core, recorder, roms) = try Self.makeCore()
        defer { core.unload() }
        guard FileManager.default.fileExists(atPath: roms.appendingPathComponent(variant.zipFileName).path) else { return }
        try core.load(gameAt: roms.appendingPathComponent(variant.zipFileName))
        for _ in 0..<120 { core.runFrame() }
        #expect(recorder.frames >= 110)
        #expect(recorder.lastFrame != nil)
    }

    /// "galaga88 v2.zip" is set 2 (`galag88b`); the installer stores it under that shortname.
    @Test func galaga88Set2RunsLikeSet1() throws {
        let (core, recorder, roms) = try Self.makeCore()
        defer { core.unload() }
        let set2 = GameCatalog.descriptor(for: .galaga88).alternates[0]
        try core.load(gameAt: roms.appendingPathComponent(set2.zipFileName))
        #expect(core.rotation == 3)
        for _ in 0..<300 { core.runFrame() }
        #expect(recorder.frames >= 290)
        let frame = try #require(recorder.lastFrame)
        #expect(frame.width == 288 && frame.height == 224)
        try? Self.writePNG(frame, name: "galag88b-attract")
    }

    @Test func tateModeLeavesRotationToTheMonitor() throws {
        let (core, recorder, roms) = try Self.makeCore(tate: true)
        defer { core.unload() }
        try core.load(gameAt: roms.appendingPathComponent("galaga.zip"))
        for _ in 0..<5 { core.runFrame() }
        #expect(core.rotation == 0)
        #expect(recorder.lastFrame?.width == 288)
    }

    @Test func coreCanBeLoadedAgainAfterUnload() throws {
        for game in [GameCatalog.descriptor(for: .galaga), GameCatalog.descriptor(for: .galaga88)] {
            let (core, recorder, roms) = try Self.makeCore()
            try core.load(gameAt: roms.appendingPathComponent(game.zipFileName))
            for _ in 0..<30 { core.runFrame() }
            #expect(recorder.frames > 0)
            core.unload()
        }
    }

    /// Snapshots land in the app container's tmp/snapshots for manual inspection.
    static func writePNG(_ f: (data: [UInt8], width: Int, height: Int, pitch: Int, format: PixelFormat), name: String) throws {
        var rgba = [UInt8](repeating: 255, count: f.width * f.height * 4)
        for y in 0..<f.height {
            for x in 0..<f.width {
                let o = (y * f.width + x) * 4
                if f.format == .xrgb8888 {
                    let i = y * f.pitch + x * 4
                    rgba[o] = f.data[i + 2]; rgba[o + 1] = f.data[i + 1]; rgba[o + 2] = f.data[i]
                } else {
                    let i = y * f.pitch + x * 2
                    let p = UInt16(f.data[i]) | UInt16(f.data[i + 1]) << 8
                    rgba[o] = UInt8((p >> 11) & 0x1F) << 3
                    rgba[o + 1] = UInt8((p >> 5) & 0x3F) << 2
                    rgba[o + 2] = UInt8(p & 0x1F) << 3
                }
            }
        }
        let provider = CGDataProvider(data: Data(rgba) as CFData)!
        let image = CGImage(width: f.width, height: f.height, bitsPerComponent: 8, bitsPerPixel: 32,
                            bytesPerRow: f.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("snapshots")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(name).png") as CFURL
        let dest = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, image, nil)
        CGImageDestinationFinalize(dest)
    }
}
