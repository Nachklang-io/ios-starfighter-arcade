import Rendering
import SwiftUI

public struct SettingsView: View {
    @Bindable var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss

    public init(settings: SettingsStore) {
        self.settings = settings
    }

    public var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $settings.scaling) {
                        Text("Sharp (fill)", bundle: .module).tag(ScalingMode.fit)
                        Text("Integer pixels", bundle: .module).tag(ScalingMode.integer)
                    } label: { Text("Scaling", bundle: .module) }
                    Toggle(isOn: $settings.crt) { Text("CRT effect", bundle: .module) }
                } header: { Text("Picture", bundle: .module) }

                Section {
                    Picker(selection: $settings.stickStyle) {
                        Text("Follows thumb", bundle: .module).tag(SettingsStore.StickStyle.dynamic)
                        Text("Fixed ring", bundle: .module).tag(SettingsStore.StickStyle.fixed)
                    } label: { Text("Joystick", bundle: .module) }
                    Toggle(isOn: $settings.leftHanded) { Text("Left-handed (swap sides)", bundle: .module) }
                    VStack(alignment: .leading) {
                        Text("Control size", bundle: .module)
                        Slider(value: $settings.controlSize, in: 0.8...1.4, step: 0.05)
                            .accessibilityLabel(Text("Control size", bundle: .module))
                    }
                    Toggle(isOn: $settings.autofire) { Text("Autofire while holding", bundle: .module) }
                    Toggle(isOn: $settings.showAllButtons) { Text("Show all cabinet buttons", bundle: .module) }
                    Toggle(isOn: $settings.haptics) { Text("Haptics", bundle: .module) }
                } header: { Text("Controls", bundle: .module) }

                Section {
                    VStack(alignment: .leading) {
                        Text("Volume", bundle: .module)
                        Slider(value: $settings.volume, in: 0...1)
                            .accessibilityLabel(Text("Volume", bundle: .module))
                    }
                    Toggle(isOn: $settings.uiSounds) { Text("Menu sounds", bundle: .module) }
                } header: { Text("Sound", bundle: .module) } footer: {
                    Text("The ring/silent switch mutes the game.", bundle: .module)
                }
            }
            .navigationTitle(Text("Settings", bundle: .module))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Done", bundle: .module) }
                        .accessibilityIdentifier("settingsDone")
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
