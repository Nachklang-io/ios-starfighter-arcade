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

    public func url(for game: GameDescriptor) -> URL {
        directory.appendingPathComponent(game.zipFileName)
    }

    /// Copies each catalog ZIP from `source` unless an identical-size copy already exists.
    /// Returns the games whose ZIP was copied.
    @discardableResult
    public func install(from source: URL, games: [GameDescriptor] = GameCatalog.all) throws -> [GameID] {
        let fm = FileManager.default
        var copied: [GameID] = []
        for game in games {
            let from = source.appendingPathComponent(game.zipFileName)
            guard fm.fileExists(atPath: from.path) else { continue }
            let to = url(for: game)
            if let a = try? fm.attributesOfItem(atPath: from.path)[.size] as? Int,
               let b = try? fm.attributesOfItem(atPath: to.path)[.size] as? Int, a == b {
                continue
            }
            try? fm.removeItem(at: to)
            try fm.copyItem(at: from, to: to)
            copied.append(game.id)
        }
        return copied
    }

    public func status(of game: GameDescriptor) -> RomStatus {
        let zip = url(for: game)
        guard FileManager.default.fileExists(atPath: zip.path) else { return .missingFile }
        guard let directory = try? ZipDirectory(contentsOf: zip) else { return .unreadable }
        return Self.validate(game, against: directory)
    }

    public static func validate(_ game: GameDescriptor, against directory: ZipDirectory) -> RomStatus {
        let present = Set(directory.entries.map { CRCKey(crc: $0.crc32, size: $0.uncompressedSize) })
        let missing = game.roms.filter { !present.contains(CRCKey(crc: $0.crc, size: $0.size)) }
        return missing.isEmpty ? .ready : .incomplete(missing: missing)
    }

    private struct CRCKey: Hashable {
        let crc: UInt32
        let size: UInt32
    }
}
