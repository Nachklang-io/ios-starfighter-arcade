import Foundation
import Games

/// The ROM ZIPs bundled into the test host app. They are found by content (CRC + size), like the
/// app's installer does, because the files in `roms/` keep the names they were supplied under
/// (`arkanoidu.zip` is the `arknoidu` set).
enum TestRoms {
    static var directory: URL { Bundle.main.resourceURL! }

    static func zip(for game: GameDescriptor) -> URL? {
        let zips = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil))?
            .filter { $0.pathExtension.lowercased() == "zip" } ?? []
        return zips.sorted { $0.lastPathComponent < $1.lastPathComponent }.first { url in
            (try? ZipDirectory(contentsOf: url)).map { RomLibrary.validate(game.primaryVariant, against: $0).isPlayable } ?? false
        }
    }

    /// Catalog games whose ROMs are present.
    static var games: [GameDescriptor] { GameCatalog.all.filter { zip(for: $0) != nil } }
}
