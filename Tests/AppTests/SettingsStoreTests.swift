import Foundation
import Games
import Testing
import UI

@MainActor
struct SettingsStoreTests {
    private func freshDefaults() -> UserDefaults {
        let name = "settings-test-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func defaultsAreSensible() {
        #expect(!SettingsStore(defaults: UserDefaults(suiteName: "overlay-default-\(UUID().uuidString)")!).overlayControls)
        let s = SettingsStore(defaults: freshDefaults())
        #expect(s.haptics && s.uiSounds)
        #expect(!s.crt && !s.leftHanded && !s.autofire && !s.showAllButtons)
        #expect(s.controlSize == 1 && s.volume == 1)
        #expect(s.lastPlayed == nil)
    }

    @Test func valuesSurviveARestart() {
        let defaults = freshDefaults()
        let first = SettingsStore(defaults: defaults)
        first.crt = true
        first.leftHanded = true
        first.controlSize = 1.25
        first.volume = 0.4
        first.autofire = true
        first.stickStyle = .fixed
        first.lastPlayed = .galaga88

        let second = SettingsStore(defaults: defaults)   // "new launch"
        #expect(second.crt && second.leftHanded && second.autofire)
        #expect(second.controlSize == 1.25 && second.volume == 0.4)
        #expect(second.stickStyle == .fixed)
        #expect(second.lastPlayed == .galaga88)
    }

    @Test func unknownStoredValuesFallBack() {
        let defaults = freshDefaults()
        defaults.set("bogus", forKey: "settings.stickStyle")
        defaults.set("nonsense", forKey: "settings.lastPlayed")
        let s = SettingsStore(defaults: defaults)
        #expect(s.stickStyle == .dynamic && s.lastPlayed == nil)
    }
}
