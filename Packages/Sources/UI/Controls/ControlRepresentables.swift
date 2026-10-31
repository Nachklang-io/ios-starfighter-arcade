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
    static func set(for game: GameDescriptor, showAll: Bool, tiltPedals: Bool = false) -> [FireButtonsView.Button] {
        if game.controls == .driving {
            // mame2003-plus builds OutRun with digital controls (HANGON_DIGITAL_CONTROLS in outrun.c):
            // Button 1 = accelerate, Button 2 = brake, Button 3 = low gear, Button 4 = high gear.
            let gas = FireButtonsView.Button(label: String(localized: "GAS", bundle: .module), buttons: .b)
            let brake = FireButtonsView.Button(label: String(localized: "BRAKE", bundle: .module), buttons: .a)
            let low = FireButtonsView.Button(label: String(localized: "LO", bundle: .module), buttons: .y)
            let high = FireButtonsView.Button(label: String(localized: "HI", bundle: .module), buttons: .x)
            return tiltPedals ? [high, low] : [gas, brake, high, low]
        }
        let count = showAll ? game.declaredButtons : game.defaultButtons
        let all: [FireButtonsView.Button] = [
            .init(label: String(localized: "FIRE", bundle: .module), buttons: .b),
            .init(label: "B", buttons: .a),
            .init(label: "C", buttons: .y),
        ]
        return Array(all.prefix(max(1, count)))
    }
}

struct PointerPad: UIViewRepresentable {
    let input: InputState
    let haptics: Haptics
    let axes: PointerPadView.Axes
    /// Fixed scale in core units per point, or nil to spread `sweepUnits` over the view width.
    let unitsPerPoint: CGFloat?
    let sweepUnits: CGFloat
    let showsGuide: Bool
    var isometric = false
    let label: String
    let tint: Color

    func makeUIView(context: Context) -> PointerPadView { PointerPadView() }

    func updateUIView(_ view: PointerPadView, context: Context) {
        view.input = input
        view.haptics = haptics
        view.axes = axes
        view.unitsPerPoint = unitsPerPoint
        view.sweepUnits = sweepUnits
        view.isometric = isometric
        view.showsGuide = showsGuide
        view.accessibilityLabel = label
        view.tint = UIColor(tint)
    }
}
