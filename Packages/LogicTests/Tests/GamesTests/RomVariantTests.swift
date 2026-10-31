import Foundation
import Testing
@testable import Games

/// Pure logic tests; run without a simulator: `swift test --package-path Packages/LogicTests`.
/// They use the real ROM ZIPs from `<repo>/roms` (git-ignored), found relative to this file.
struct RomVariantTests {
    static let romsDirectory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent()      // Tests/GamesTests -> LogicTests
        .deletingLastPathComponent().deletingLastPathComponent()      // -> Packages -> repo root
        .deletingLastPathComponent()
        .appendingPathComponent("roms")

    private func zip(_ name: String) throws -> ZipDirectory {
        try ZipDirectory(contentsOf: Self.romsDirectory.appendingPathComponent(name))
    }

    private func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("games-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var galaga88: GameDescriptor { GameCatalog.descriptor(for: .galaga88) }

    @Test func galaga88HasTwoSets() {
        #expect(galaga88.variants.map(\.shortname) == ["galaga88", "galag88b"])
        #expect(galaga88.variants.map(\.label) == ["Set 1", "Set 2"])
        #expect(GameCatalog.descriptor(for: .galaga).variants.map(\.label) == [""])
    }

    @Test func set2DiffersInExactlyOneRom() {
        let set1 = Set(galaga88.primaryVariant.roms.map(\.crc))
        let set2 = Set(galaga88.alternates[0].roms.map(\.crc))
        #expect(set1.subtracting(set2) == [0x7E3471D3])
        #expect(set2.subtracting(set1) == [0x403D01C1])
        #expect(galaga88.alternates[0].roms.count == galaga88.roms.count)
    }

    @Test func zipsAreRecognisedByContent() throws {
        let v1 = try zip("galaga88.zip"), v2 = try zip("galaga88 v2.zip")
        let set1 = galaga88.variants[0], set2 = galaga88.variants[1]
        #expect(RomLibrary.validate(set1, against: v1) == .ready)
        #expect(RomLibrary.validate(set2, against: v2) == .ready)
        #expect(!RomLibrary.validate(set1, against: v2).isPlayable)
        guard case .incomplete(let missing) = RomLibrary.validate(set1, against: v2) else { Issue.record("expected incomplete"); return }
        #expect(missing.map(\.crc) == [0x7E3471D3])
    }

    @Test func installUsesShortnamesNotFileNames() throws {
        let library = RomLibrary(directory: try tempDir())
        let copied = try library.install(from: Self.romsDirectory)
        // Every complete set in roms/ is installed under its shortname: `arkanoidu.zip` is `arknoidu`, and
        // an OutRun dump from a newer MAME (different sprite ROMs) is not a set this core can load.
        let expected: Set<String> = ["galaga", "galaga3a", "galaga88", "galag88b", "arknoidu", "arknoid2", "marble"]
        #expect(Set(copied).isSuperset(of: ["galaga", "galaga3a", "galaga88", "galag88b"]))
        #expect(Set(copied).isSubset(of: expected.union(["outrun", "outruna"])))
        for name in ["galaga", "galaga3a", "galaga88", "galag88b"] {
            #expect(FileManager.default.fileExists(atPath: library.directory.appendingPathComponent("\(name).zip").path))
        }
        // galaga84.zip is not part of the catalog and must not be installed in any form.
        #expect(!FileManager.default.fileExists(atPath: library.directory.appendingPathComponent("galaga84.zip").path))
        #expect(try library.install(from: Self.romsDirectory).isEmpty)       // second run: nothing to do
        #expect(library.playableVariants(of: galaga88).map(\.shortname) == ["galaga88", "galag88b"])
    }

    @Test func installedFilesAreByteIdenticalCopies() throws {
        let library = RomLibrary(directory: try tempDir())
        try library.install(from: Self.romsDirectory)
        let original = try Data(contentsOf: Self.romsDirectory.appendingPathComponent("galaga88 v2.zip"))
        #expect(try Data(contentsOf: library.directory.appendingPathComponent("galag88b.zip")) == original)
    }

    @Test func wronglyNamedZipWithRightContentWorks() throws {
        // Set 2 delivered under the name of set 1, and a ZIP with an unrelated name.
        let source = try tempDir()
        try FileManager.default.copyItem(at: Self.romsDirectory.appendingPathComponent("galaga88 v2.zip"),
                                         to: source.appendingPathComponent("galaga88.zip"))
        try FileManager.default.copyItem(at: Self.romsDirectory.appendingPathComponent("galaga.zip"),
                                         to: source.appendingPathComponent("my backup (1).ZIP"))
        let library = RomLibrary(directory: try tempDir())
        let copied = try library.install(from: source)
        #expect(Set(copied) == ["galag88b", "galaga"])
        #expect(!library.status(of: galaga88.primaryVariant).isPlayable)      // set 1 really is absent
        #expect(library.playableVariants(of: galaga88).map(\.shortname) == ["galag88b"])
        #expect(library.overallStatus(of: galaga88) == .ready)                // the game is still playable
    }

    @Test func overallStatusReportsThePrimaryProblemWhenNothingIsPlayable() throws {
        let library = RomLibrary(directory: try tempDir())
        #expect(library.overallStatus(of: galaga88) == .missingFile)
    }

    @Test func hiscoreTakesTheBestOfAllSets() throws {
        let save = try tempDir()
        let store = HiscoreStore(saveDirectory: save)
        try FileManager.default.createDirectory(at: store.fileURL(for: galaga88.primaryVariant).deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        func write(_ variant: GameVariant, _ score: Int) throws {
            var file = [UInt8](repeating: 0, count: 102)
            file.replaceSubrange(0..<6, with: HiscoreDecoder.encodeTopScore(score, for: .galaga88))
            try Data(file).write(to: store.fileURL(for: variant))
        }
        try write(galaga88.variants[0], 61000)
        try write(galaga88.variants[1], 84500)
        #expect(store.topScore(for: galaga88) == 84500)
        #expect(store.formatted(for: galaga88) == "84500")
        #expect(store.fileURL(for: galaga88.variants[1]).lastPathComponent == "galag88b.hi")
    }
}
