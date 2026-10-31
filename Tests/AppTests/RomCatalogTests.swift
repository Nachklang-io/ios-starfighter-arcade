import Emulator
import Foundation
import Games
import Testing

/// Verifies the bundled ROM ZIPs against the catalog (CRC + size from the core's DAT).
struct RomCatalogTests {
    private var bundledRoms: URL { TestRoms.directory }

    @Test(arguments: TestRoms.games)
    func bundledZipMatchesCatalog(game: GameDescriptor) throws {
        let zip = try #require(TestRoms.zip(for: game))
        let directory = try ZipDirectory(contentsOf: zip)
        #expect(RomLibrary.validate(game, against: directory) == .ready)
    }

    /// The ZIPs supplied for OutRun (`outr2*`) are OutRun 2 for Chihiro hardware, which mame2003-plus
    /// does not emulate; a real `outrun.zip` (Sega System 16) is still needed.
    @Test(arguments: GameCatalog.all)
    func everyCatalogGameHasARom(game: GameDescriptor) {
        withKnownIssue("outrun.zip has not been supplied", isIntermittent: true) {
            #expect(TestRoms.zip(for: game) != nil)
        } when: { game.id == .outrun }
    }

    @Test func galagaUsesNewStyleNamesButMatchesByCRC() throws {
        let directory = try ZipDirectory(contentsOf: bundledRoms.appendingPathComponent("galaga.zip"))
        let names = Set(directory.entries.map(\.name))
        #expect(names.contains("gg1_1b.3p"))
        #expect(!names.contains("gg1-1b.3p"))
        #expect(RomLibrary.validate(GameCatalog.descriptor(for: .galaga), against: directory) == .ready)
    }

    @Test func missingRomIsReported() throws {
        let game = GameCatalog.descriptor(for: .galaga88)
        let directory = try ZipDirectory(contentsOf: bundledRoms.appendingPathComponent("galaga.zip"))
        guard case .incomplete(let missing) = RomLibrary.validate(game, against: directory) else {
            Issue.record("expected incomplete")
            return
        }
        #expect(missing.count == game.roms.count)
    }

    @Test func garbageIsNotAZip() {
        #expect(throws: ZipDirectory.ReadError.notAZip) {
            try ZipDirectory(data: Data(repeating: 0x41, count: 100))
        }
    }

    @Test func truncatedCentralDirectoryIsRejected() throws {
        var data = try Data(contentsOf: bundledRoms.appendingPathComponent("galaga3a.zip"))
        // Point the EOCD's central-directory offset past the end of the file.
        let eocd = try #require(data.lastRange(of: Data([0x50, 0x4B, 0x05, 0x06]))).lowerBound
        data.replaceSubrange((eocd + 16)..<(eocd + 20), with: [0xF0, 0xFF, 0xFF, 0x7F])
        #expect(throws: ZipDirectory.ReadError.truncated) { try ZipDirectory(data: data) }
    }

    @Test func installCopiesVerbatimAndValidates() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let library = RomLibrary(directory: dir)

        let copied = try library.install(from: bundledRoms)
        #expect(Set(copied) == (["galaga", "galaga3a", "galaga88", "galag88b", "arknoidu", "arknoid2", "marble", "outrun", "outruna", "outrunb"] as Set<String>))
        #expect(try library.install(from: bundledRoms).isEmpty)  // second run is a no-op
        for game in TestRoms.games {
            #expect(library.status(of: game) == .ready)
            let original = try Data(contentsOf: #require(TestRoms.zip(for: game)))
            #expect(try Data(contentsOf: library.url(for: game)) == original)
        }
    }

    @Test func coreIsStaticallyLinked() {
        let core = CoreInfo.current
        #expect(core.apiVersion == 1)
        #expect(core.name.lowercased().contains("mame"))
        #expect(core.validExtensions.contains("zip"))
    }
}
