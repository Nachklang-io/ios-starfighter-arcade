import Emulator
import Foundation
import Games
import Input
import Observation
import UI

@MainActor
@Observable
final class AppModel {
    private(set) var statuses: [GameID: RomStatus] = [:]
    private(set) var setupError: String?
    /// Formatted hiscores per game; empty until the .hi decoding is verified (see HiscoreStore, M5).
    private(set) var hiscores: [GameID: String] = [:]
    /// Installed (complete) ROM sets per game, primary first.
    private(set) var variants: [GameID: [GameVariant]] = [:]
    private(set) var gameController: GameController?
    private(set) var gamepad: GameControllerService?
    let settings = SettingsStore()
    @ObservationIgnored private var library: RomLibrary?

    func launch() {
        prepareRoms()
        do {
            let controller = try GameController(directories: .standard())
            gameController = controller
            controller.onSessionEnded = { [weak self] in self?.refreshHiscores() }
            refreshHiscores()
            let gamepad = GameControllerService(input: controller.input)
            gamepad.start()
            self.gamepad = gamepad
        } catch {
            setupError = error.localizedDescription
        }
        #if DEBUG
        applyDebugLaunchArguments()
        #endif
    }

    func play(_ id: GameID) {
        guard let library, let controller = gameController else { return }
        let game = GameCatalog.descriptor(for: id)
        guard statuses[id]?.isPlayable == true else { return }
        guard let variant = settings.selectedVariant(of: game, among: variants[id] ?? []) else { return }
        controller.applySettings(settings)
        controller.start(game, romURL: library.url(for: variant))
        settings.lastPlayed = id
    }

    var selectedVariants: [GameID: String] {
        Dictionary(uniqueKeysWithValues: GameCatalog.all.compactMap { game in
            settings.selectedVariant(of: game, among: variants[game.id] ?? []).map { (game.id, $0.shortname) }
        })
    }

    func refreshHiscores() {
        guard let controller = gameController else { return }
        let store = HiscoreStore(saveDirectory: controller.saveDirectory)
        hiscores = Dictionary(uniqueKeysWithValues: GameCatalog.all.compactMap { game in
            store.formatted(for: game).map { (game.id, $0) }
        })
    }

    /// Copies bundled ZIPs into the ROM library (first launch) and validates them.
    private func prepareRoms() {
        do {
            let library = try RomLibrary.standard()
            // The ZIPs from roms/ sit in the bundle root; the installer recognises them by content.
            if let bundled = Bundle.main.resourceURL {
                try library.install(from: bundled)
            }
            for game in GameCatalog.all {
                var status = library.overallStatus(of: game)
                if status != .ready, let bundled = Bundle.main.resourceURL, let problem = library.diagnose(game, in: bundled) {
                    status = problem
                }
                statuses[game.id] = status
                variants[game.id] = library.playableVariants(of: game)
            }
            self.library = library
        } catch {
            setupError = error.localizedDescription
        }
    }

    #if DEBUG
    /// Test hooks for reproducible simulator screenshots without touch input:
    ///   -autostart <gameID>   start that game immediately
    ///   -autocoin <seconds>   then insert a coin and press 1P start after that delay
    ///   -forceTouchControls   show touch controls even if a controller is connected
    ///   -fakeAnalog s,g,b     hold steering (analog -1…1) and gas/brake (>0.5 = pressed) like the tilt controller, e.g. `0,1,0`
    private func applyDebugLaunchArguments() {
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: "forceTouchControls") { gamepad?.ignoresControllers = true }
        // -breakRom <gameID> <missing|invalid|mismatch>: show the error card for that state.
        if let raw = defaults.string(forKey: "breakRom"), let id = GameID(rawValue: raw) {
            switch defaults.string(forKey: "breakKind") ?? "mismatch" {
            case "missing": statuses[id] = .missingFile
            case "invalid": statuses[id] = .unreadable
            default: statuses[id] = .incomplete(missing: Array(GameCatalog.descriptor(for: id).roms.prefix(3)))
            }
        }
        guard let raw = defaults.string(forKey: "autostart"), let id = GameID(rawValue: raw) else { return }
        play(id)
        // -fakeAnalog steer,gas,brake (steer -1…1, pedals 0…1): holds analog input, standing in for tilt.
        if let spec = defaults.string(forKey: "fakeAnalog"), let controller = gameController {
            let v = spec.split(separator: ",").compactMap { Double($0) }
            if v.count == 3 {
                controller.input.setAnalog(AnalogAxes(leftX: Int16(clamping: Int((v[0] * 32767).rounded()))), from: .tilt)
                var pedals: JoypadButtons = []
                if v[1] > 0.5 { pedals.insert(.b) }
                if v[2] > 0.5 { pedals.insert(.a) }
                controller.input.set(pedals, from: .tilt)
            }
        }
        let delay = defaults.double(forKey: "autocoin")
        guard delay > 0, let controller = gameController else { return }
        Task {
            try? await Task.sleep(for: .seconds(delay))
            controller.insertCoin()
            try? await Task.sleep(for: .seconds(1))
            controller.pressStart(player: 1)
        }
    }
    #endif
}
