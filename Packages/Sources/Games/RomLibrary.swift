import Foundation

public enum RomStatus: Sendable, Equatable {
    case ready
    case missingFile
    case unreadable
    /// The ZIP exists but lacks ROMs the core needs (matched by CRC and size).
    case incomplete(missing: [ROMEntry])

    public var isPlayable: Bool { self == .ready }
}

/// Owns the ROM directory the core reads from. ZIPs are copied byte-for-byte
/// from the app bundle; they are never unpacked or modified.
public struct RomLibrary: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// `Application Support/roms`, excluded from iCloud/iTunes backup.
    public static func standard() throws -> RomLibrary {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var dir = support.appendingPathComponent("roms", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try dir.setResourceValues(values)
        return RomLibrary(directory: dir)
    }

    public func url(for game: GameDescriptor) -> URL { url(for: game.primaryVariant) }

    public func url(for variant: GameVariant) -> URL {
        directory.appendingPathComponent(variant.zipFileName)
    }

    /// Copies every ZIP in `source` that is a complete ROM set of a catalog game or variant
    /// to `<shortname>.zip` in the library, unless an identical-size copy already exists.
    ///
    /// ZIPs are recognised by their **contents** (CRC + size of every ROM), not by file name:
    /// the core derives the game from the ZIP's base name, so `galaga88 v2.zip` has to become
    /// `galag88b.zip`, while a file that merely carries a familiar name but the wrong ROMs is
    /// not installed. Returns the shortnames that were copied.
    @discardableResult
    public func install(from source: URL, games: [GameDescriptor] = GameCatalog.all) throws -> [String] {
        let fm = FileManager.default
        let candidates = try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension.lowercased() == "zip" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }

        var copied: [String] = []
        var installed = Set<String>()
        for zip in candidates {
            guard let directory = try? ZipDirectory(contentsOf: zip) else { continue }
            for variant in games.flatMap(\.variants)
            where !installed.contains(variant.shortname) && Self.validate(variant, against: directory).isPlayable {
                installed.insert(variant.shortname)
                let target = url(for: variant)
                if let a = try? fm.attributesOfItem(atPath: zip.path)[.size] as? Int,
                   let b = try? fm.attributesOfItem(atPath: target.path)[.size] as? Int, a == b {
                    continue
                }
                try? fm.removeItem(at: target)
                try fm.copyItem(at: zip, to: target)
                copied.append(variant.shortname)
            }
        }
        return copied
    }

    public func status(of game: GameDescriptor) -> RomStatus { status(of: game.primaryVariant) }

    public func status(of variant: GameVariant) -> RomStatus {
        let zip = url(for: variant)
        guard FileManager.default.fileExists(atPath: zip.path) else { return .missingFile }
        guard let directory = try? ZipDirectory(contentsOf: zip) else { return .unreadable }
        return Self.validate(variant, against: directory)
    }

    /// Variants of `game` whose ZIP is installed and complete, primary first.
    public func playableVariants(of game: GameDescriptor) -> [GameVariant] {
        game.variants.filter { status(of: $0).isPlayable }
    }

    /// What the menu shows for a game: ready as soon as any variant is playable, otherwise the
    /// primary set's problem.
    public func overallStatus(of game: GameDescriptor) -> RomStatus {
        playableVariants(of: game).isEmpty ? status(of: game) : .ready
    }

    /// A ZIP in `source` that carries one of the game's set names but is not a complete set the core
    /// accepts (typically a dump from a newer MAME): reports what the closest set lacks, so the menu
    /// can say so instead of "file missing". Nil when no such ZIP exists.
    public func diagnose(_ game: GameDescriptor, in source: URL) -> RomStatus? {
        let names = Set(game.variants.map(\.shortname))
        let zips = (try? FileManager.default.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)) ?? []
        var closest: [ROMEntry]?
        for zip in zips where zip.pathExtension.lowercased() == "zip" && names.contains(zip.deletingPathExtension().lastPathComponent) {
            guard let directory = try? ZipDirectory(contentsOf: zip) else { return .unreadable }
            for variant in game.variants {
                if case .incomplete(let missing) = Self.validate(variant, against: directory),
                   missing.count < (closest?.count ?? .max) {
                    closest = missing
                }
            }
        }
        return closest.map { .incomplete(missing: $0) }
    }

    public static func validate(_ game: GameDescriptor, against directory: ZipDirectory) -> RomStatus {
        validate(game.primaryVariant, against: directory)
    }

    public static func validate(_ variant: GameVariant, against directory: ZipDirectory) -> RomStatus {
        let present = Set(directory.entries.map { CRCKey(crc: $0.crc32, size: $0.uncompressedSize) })
        let missing = variant.roms.filter { !present.contains(CRCKey(crc: $0.crc, size: $0.size)) }
        return missing.isEmpty ? .ready : .incomplete(missing: missing)
    }

    private struct CRCKey: Hashable {
        let crc: UInt32
        let size: UInt32
    }
}
