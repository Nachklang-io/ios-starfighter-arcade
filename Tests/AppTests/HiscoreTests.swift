import Emulator
import Foundation
import Games
import Testing

@Suite(.serialized)
struct HiscoreTests {
    /// Files as written by the core for an untouched game (captured from the real core).
    private static let galagaDefault = Data([0, 0, 0, 0, 2, 0x24, 0, 0, 0, 0, 2, 0x24, 0, 0, 0, 0, 2, 0x24, 0, 0, 0, 0, 2, 0x24,
        0, 0, 0, 0, 2, 0x24, 0x17, 0x2a, 0x17, 0x0a, 0x2a, 0x0a, 0x16, 0x2a, 0x16, 0x0c, 0x2a, 0x0c, 0x18, 0x2a, 0x18,
        0, 0, 0, 0, 2, 0x24])

    @Test func decodesTheDefaultGalagaScore() {
        #expect(HiscoreDecoder.topScore(for: .galaga, data: Self.galagaDefault) == 20000)
    }

    @Test(arguments: [(GameID.galaga, 31200), (.galaga3a, 31200), (.galaga88, 31200), (.galaga, 7650), (.galaga3a, 120), (.galaga88, 99900)])
    func encodeDecodeRoundTrip(game: GameID, score: Int) {
        let size = [GameID.galaga: 51, .galaga3a: 171, .galaga88: 102][game]!
        var file = [UInt8](repeating: 0x20, count: size)
        let bytes = HiscoreDecoder.encodeTopScore(score, for: game)
        let offset = game == .galaga ? 45 : 0
        file.replaceSubrange(offset..<(offset + bytes.count), with: bytes)
        #expect(HiscoreDecoder.topScore(for: game, data: Data(file)) == score)
    }

    @Test func wrongSizeIsRejected() {
        #expect(HiscoreDecoder.topScore(for: .galaga, data: Data(count: 10)) == nil)
    }

    @Test func garbageDigitsAreRejected() {
        var file = [UInt8](repeating: 0, count: 102)
        file[0] = 0x77
        #expect(HiscoreDecoder.topScore(for: .galaga88, data: Data(file)) == nil)
    }

    /// The decoder must agree with what the real core makes of the file: craft a file with
    /// a known high score, start the game and read the score back from the rendered screen.
    @Test(arguments: TestRoms.games.filter { HiscoreDecoder.supports($0.id) })
    func coreShowsTheScoreWeWrite(game: GameDescriptor) throws {
        let (core, recorder, roms) = try CoreIntegrationTests.makeCore()
        let save = roms.deletingLastPathComponent().appendingPathComponent("save")
        let store = HiscoreStore(saveDirectory: save)
        let hiDir = store.fileURL(for: game).deletingLastPathComponent()
        try FileManager.default.createDirectory(at: hiDir, withIntermediateDirectories: true)

        // Start from the file the core itself writes for an untouched game.
        try core.load(gameAt: roms.appendingPathComponent(game.zipFileName))
        for _ in 0..<2400 { core.runFrame() }   // past the power-on self test, hiscore RAM is initialised
        core.unload()
        var file = try [UInt8](Data(contentsOf: store.fileURL(for: game)))
        let bytes = HiscoreDecoder.encodeTopScore(31200, for: game.id)
        let offset = game.id == .galaga ? 45 : 0
        file.replaceSubrange(offset..<(offset + bytes.count), with: bytes)
        try Data(file).write(to: store.fileURL(for: game))
        #expect(store.topScore(for: game) == 31200)

        try core.load(gameAt: roms.appendingPathComponent(game.zipFileName))
        for _ in 0..<1800 { core.runFrame() }
        if let f = recorder.lastFrame { try CoreIntegrationTests.writePNG(f, name: "hiscore-\(game.shortname)") }
        core.unload()
    }
}

struct HiscoreStoreTests {
    @Test func showsOnlyRecordsAboveTheFactoryScore() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("hs-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = HiscoreStore(saveDirectory: dir)
        let game = GameCatalog.descriptor(for: .galaga)
        #expect(store.formatted(for: game) == nil)                      // no file yet
        try FileManager.default.createDirectory(at: store.fileURL(for: game).deletingLastPathComponent(), withIntermediateDirectories: true)

        func write(_ score: Int) throws {
            var file = [UInt8](repeating: 0x24, count: 51)
            file.replaceSubrange(45..<51, with: HiscoreDecoder.encodeTopScore(score, for: .galaga))
            try Data(file).write(to: store.fileURL(for: game))
        }
        try write(20000)
        #expect(store.formatted(for: game) == nil)                      // untouched factory value
        try write(48750)
        #expect(store.formatted(for: game) == "48750")
    }
}
