import Foundation
import Games
import Observation
import Rendering

/// User settings, persisted in UserDefaults. Every property writes through on change.
@MainActor
@Observable
public final class SettingsStore {
    public enum StickStyle: String, CaseIterable, Codable, Sendable {
        /// The stick centre appears where the thumb lands.
        case dynamic
        /// A fixed ring; touches anywhere in the left zone are measured from its centre.
        case fixed
    }

    public var haptics: Bool { didSet { save(haptics, .haptics) } }
    public var uiSounds: Bool { didSet { save(uiSounds, .uiSounds) } }
    public var crt: Bool { didSet { save(crt, .crt) } }
    public var scaling: ScalingMode { didSet { save(scaling.rawValue, .scaling) } }
    /// 0…1
    public var volume: Double { didSet { save(volume, .volume) } }
    /// Scale factor for touch controls, 0.8…1.4.
    public var controlSize: Double { didSet { save(controlSize, .controlSize) } }
    /// Mirrors the controls: fire on the left, steering on the right.
    public var leftHanded: Bool { didSet { save(leftHanded, .leftHanded) } }
    public var stickStyle: StickStyle { didSet { save(stickStyle.rawValue, .stickStyle) } }
    /// Holding fire repeats presses instead of holding the button down.
    public var autofire: Bool { didSet { save(autofire, .autofire) } }
    /// Shows every button the cabinet wires (e.g. Galaga '88's B and C), not just the default set.
    public var showAllButtons: Bool { didSet { save(showAllButtons, .showAllButtons) } }
    public var lastPlayed: GameID? { didSet { save(lastPlayed?.rawValue, .lastPlayed) } }
    /// Chosen ROM set per game (game id → variant shortname), for games with several sets.
    public private(set) var variantChoices: [String: String] { didSet { save(variantChoices, .variantChoices) } }

    @ObservationIgnored private let defaults: UserDefaults

    private enum Key: String {
        case haptics, uiSounds, crt, scaling, volume, controlSize, leftHanded, stickStyle, autofire,
             showAllButtons, lastPlayed, variantChoices
        var name: String { "settings.\(rawValue)" }
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func value<T>(_ key: Key, _ fallback: T) -> T { defaults.object(forKey: key.name) as? T ?? fallback }
        haptics = value(.haptics, true)
        uiSounds = value(.uiSounds, true)
        crt = value(.crt, false)
        scaling = ScalingMode(rawValue: value(.scaling, "")) ?? .fit
        volume = value(.volume, 1.0)
        controlSize = value(.controlSize, 1.0)
        leftHanded = value(.leftHanded, false)
        stickStyle = StickStyle(rawValue: value(.stickStyle, "")) ?? .dynamic
        autofire = value(.autofire, false)
        showAllButtons = value(.showAllButtons, false)
        lastPlayed = GameID(rawValue: value(.lastPlayed, ""))
        variantChoices = value(.variantChoices, [String: String]())
    }

    /// The ROM set to start: the stored choice if that set is still available, else the first one.
    public func selectedVariant(of game: GameDescriptor, among available: [GameVariant]) -> GameVariant? {
        available.first { $0.shortname == variantChoices[game.id.rawValue] } ?? available.first
    }

    public func choose(_ variant: GameVariant, for game: GameDescriptor) {
        variantChoices[game.id.rawValue] = variant.shortname
    }

    public var renderSettings: RenderSettings {
        var r = RenderSettings()
        r.scaling = scaling
        r.crt = crt
        return r
    }

    private func save(_ value: Any?, _ key: Key) {
        defaults.set(value, forKey: key.name)
    }
}
