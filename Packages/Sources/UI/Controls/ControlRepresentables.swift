import Emulator
import Games
import Input
import SwiftUI

struct SteeringPad: UIViewRepresentable {
    let input: InputState
    let haptics: Haptics
    let stickMode: StickMode
    let style: SettingsStore.StickStyle
    let scale: Double
    let tint: Color

    func makeUIView(context: Context) -> SteeringPadView {
        let view = SteeringPadView()
        view.accessibilityLabel = String(localized: "Joystick", bundle: .module)
        return view
    }

    func updateUIView(_ view: SteeringPadView, context: Context) {
        view.input = input
        view.haptics = haptics
        view.stickMode = stickMode
        view.stickStyle = style
        view.scale = scale
        view.tint = UIColor(tint)
    }
}

struct FireButtons: UIViewRepresentable {
    let input: InputState
    let haptics: Haptics
    let buttons: [FireButtonsView.Button]
    let scale: Double
    let mirrored: Bool
    let tint: Color

    func makeUIView(context: Context) -> FireButtonsView { FireButtonsView() }

    func updateUIView(_ view: FireButtonsView, context: Context) {
        view.input = input
        view.haptics = haptics
        view.buttons = buttons
        view.scale = scale
        view.mirrored = mirrored
        view.tint = UIColor(tint)
    }

    static func dismantleUIView(_ view: FireButtonsView, coordinator: ()) {
        view.releaseAll()
    }
}

extension FireButtonsView.Button {
    /// Buttons for a game. RetroPad ids per the core's input descriptors:
    /// B = Button 1 (fire), A = Button 2, Y = Button 3.
    static func set(for game: GameDescriptor, showAll: Bool) -> [FireButtonsView.Button] {
        let count = showAll ? game.declaredButtons : game.defaultButtons
        let all: [FireButtonsView.Button] = [
            .init(label: String(localized: "FIRE", bundle: .module), buttons: .b),
            .init(label: "B", buttons: .a),
            .init(label: "C", buttons: .y),
        ]
        return Array(all.prefix(max(1, count)))
    }
}
