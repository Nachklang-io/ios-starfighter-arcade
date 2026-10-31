import Foundation
import Games
import Observation

@MainActor
@Observable
final class AppModel {
    private(set) var statuses: [GameID: RomStatus] = [:]
    private(set) var setupError: String?

    /// Copies bundled ZIPs into the ROM library (first launch) and validates them.
    func prepareRoms() {
        do {
            let library = try RomLibrary.standard()
            if let bundled = Bundle.main.url(forResource: "roms", withExtension: nil) {
                try library.install(from: bundled)
            }
            for game in GameCatalog.all {
                statuses[game.id] = library.status(of: game)
            }
        } catch {
            setupError = error.localizedDescription
        }
    }
}
