import Audio
import Emulator
import Foundation
import Games
import Input
import Observation
import QuartzCore
import Rendering

/// Owns one running game: emulation session, renderer, audio and input.
/// Main-actor API; the heavy lifting happens on the session's emulation thread.
@MainActor
@Observable
public final class GameController {
    public enum Phase: Equatable {
        case idle
        case loading
        case running
        case paused
        case failed(String)
    }

    public private(set) var phase: Phase = .idle
    public private(set) var game: GameDescriptor?
    public private(set) var loadedInfo: EmulationSession.LoadedInfo?
    /// Called on the main actor after the core has unloaded (NVRAM and hiscores are on disk then).
    @ObservationIgnored public var onSessionEnded: (() -> Void)?
    public var saveDirectory: URL { directories.save }

    @ObservationIgnored let renderer: GameRenderer
    @ObservationIgnored let audio = AudioOutput()
    @ObservationIgnored public let input = InputState()
    @ObservationIgnored private let output: GameOutput
    @ObservationIgnored private var session: EmulationSession?
    @ObservationIgnored private let directories: CoreDirectories
    @ObservationIgnored private let audioSession = AudioSessionController()
    @ObservationIgnored private let tilt: TiltController
    @ObservationIgnored private var tiltConfig = TiltController.Config()
    /// Why the game is paused, if the system paused it (shown in the pause overlay).
    public private(set) var systemPauseReason: AudioSessionController.Event?

    public init(directories: CoreDirectories) throws {
        renderer = try GameRenderer()
        output = GameOutput(renderer: renderer, audio: audio)
        tilt = TiltController(input: input)
        self.directories = directories
        audioSession.onEvent = { [weak self] event in self?.handleAudioSessionEvent(event) }
    }

    /// Phone call, Siri, alarm, headphones unplugged, media services reset: the game
    /// pauses and stays paused until the player resumes it.
    private func handleAudioSessionEvent(_ event: AudioSessionController.Event) {
        switch event {
        case .interrupted, .outputLost, .mediaServicesReset:
            guard session != nil else { return }
            systemPauseReason = event
            pause()
        case .interruptionEnded:
            break
        }
    }

    /// Core options this frontend relies on (keys from src/mame2003/core_options.c).
    static func coreOptions() -> [String: String] {
        [
            "mame2003-plus_skip_disclaimer": "enabled",
            "mame2003-plus_skip_warnings": "enabled",
            // TATE off: the core probes RETRO_ENVIRONMENT_SET_ROTATION, and since we accept
            // it, it undoes MAME's internal rotation, delivers the native horizontal raster
            // and reports the cabinet rotation (3 for ROT90 games); we rotate on the GPU.
            // TATE on would instead report rotation 0 for a physically turned monitor
            // (src/mame2003/video.c, mame2003_video_init_orientation).
            "mame2003-plus_tate_mode": "disabled",
            "mame2003-plus_sample_rate": "48000",
            "mame2003-plus_input_interface": "retropad",
            // Dial (Arkanoid) and trackball (Marble Madness) are read as relative mouse movement,
            // which InputState fills from finger drags.
            "mame2003-plus_xy_device": "mouse",
            "mame2003-plus_autosave_hiscore": "default",
        ]
    }

    public func start(_ game: GameDescriptor, romURL: URL) {
        stop()
        self.game = game
        phase = .loading
        input.clear()
        systemPauseReason = nil
        try? audioSession.activate()

        let configuration = LibretroCore.Configuration(
            systemDirectory: directories.system, saveDirectory: directories.save,
            options: Self.coreOptions())
        applyTilt()
        let session = EmulationSession(gameURL: romURL, configuration: configuration, output: output, input: input)
        session.onLoaded = { [weak self] info in self?.didLoad(info) }
        session.onStateChange = { [weak self] state in self?.sessionStateChanged(state) }
        self.session = session
        session.start()
    }

    public func pause() {
        session?.pause()
        audio.stop()
        tilt.suspend()
    }

    public func resume() {
        guard session != nil else { return }
        systemPauseReason = nil
        try? audioSession.activate()
        try? audio.start()
        session?.resume()
        if game?.controls == .driving { tilt.resume() }
    }

    @ObservationIgnored private var pausedForBackground = false

    /// App goes to background: pause, stop audio, remember to come back.
    public func enterBackground() {
        guard phase == .running || phase == .loading else { return }
        pausedForBackground = true
        pause()
    }

    /// Back to foreground: resume only if the background transition paused us.
    public func enterForeground() {
        guard pausedForBackground else { return }
        pausedForBackground = false
        resume()
    }

    public func togglePause() {
        switch phase {
        case .running: pause()
        case .paused: resume()
        default: break
        }
    }

    /// Pushes settings that live below the UI (renderer, audio, input) into place.
    public func applySettings(_ settings: SettingsStore) {
        renderer.settings = settings.renderSettings
        audio.setVolume(Float(settings.volume))
        // Autofire pulses RetroPad B, which is the gear shift in OutRun: only for fire-button games.
        input.setAutofire(settings.autofire && (game?.controls ?? .stickAndFire) == .stickAndFire ? .b : [])
        tiltConfig = TiltController.Config(steering: settings.tiltSteering, pedals: settings.tiltPedals,
                                           sensitivity: settings.tiltSensitivity)
        applyTilt()
    }

    private func applyTilt() {
        tilt.configure(game?.controls == .driving ? tiltConfig : TiltController.Config())
    }

    /// Whether tilt steering or pedals are on for the running game (shows the recenter button).
    public var tiltActive: Bool { game?.controls == .driving && tiltConfig.isActive }

    /// Takes the current pose as neutral for the pedals.
    public func recenterTilt() { tilt.recenter() }

    public func restart() {
        session?.reset()
    }

    /// Ends the game; NVRAM and hiscores are written while the core unloads.
    public func stop() {
        guard let session else { return }
        audio.stop()
        tilt.suspend()
        session.stop { [weak self] in self?.onSessionEnded?() }
        self.session = nil
        loadedInfo = nil
        game = nil
        phase = .idle
    }

    /// Holds a button for a few frames, long enough for the game to register it
    /// (MAME samples coin/start inputs once per frame).
    public func tap(_ buttons: JoypadButtons, port: Int = 0, duration: Duration = .milliseconds(120)) {
        input.update(from: .functionBar, port: port) { $0.formUnion(buttons) }
        Task { [input] in
            try? await Task.sleep(for: duration)
            input.update(from: .functionBar, port: port) { $0.subtract(buttons) }
        }
    }

    public func insertCoin() { tap(.coin) }
    public func pressStart(player: Int) { tap(.start, port: player - 1) }

    public var measuredFPS: Double { session?.measuredFPS ?? 0 }
    public var audioStatistics: AudioOutput.Statistics { audio.statistics }

    var renderSettings: RenderSettings {
        get { renderer.settings }
        set { renderer.settings = newValue }
    }

    func attach(_ layer: CAMetalLayer) { output.attach(layer) }
    func detach(_ layer: CAMetalLayer) { output.detach(layer) }

    private func didLoad(_ info: EmulationSession.LoadedInfo) {
        loadedInfo = info
        audio.configure(sampleRate: info.avInfo.sampleRate)
        try? audio.start()
        if game?.controls == .driving { tilt.resume() }
    }

    private func sessionStateChanged(_ state: EmulationSession.State) {
        switch state {
        case .running: phase = .running
        case .paused: phase = .paused
        case .failed(let message): phase = .failed(message)
        case .starting, .stopped: break
        }
    }
}

/// Directories handed to the core: `system` (hiscore.dat, cfg) and `save` (nvram, hi).
public struct CoreDirectories: Sendable {
    public let system: URL
    public let save: URL

    public init(system: URL, save: URL) {
        self.system = system
        self.save = save
    }

    /// `Application Support/system` and `/save`, excluded from backup; copies the bundled
    /// hiscore.dat into the system directory once.
    public static func standard(bundle: Bundle = .main) throws -> CoreDirectories {
        let fm = FileManager.default
        let support = try fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let dirs = CoreDirectories(
            system: support.appendingPathComponent("system", isDirectory: true),
            save: support.appendingPathComponent("save", isDirectory: true))
        for var dir in [dirs.system, dirs.save] {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try dir.setResourceValues(values)
        }
        if let dat = bundle.url(forResource: "hiscore", withExtension: "dat") {
            let target = dirs.system.appendingPathComponent("hiscore.dat")
            if !fm.fileExists(atPath: target.path) { try fm.copyItem(at: dat, to: target) }
        }
        return dirs
    }
}
