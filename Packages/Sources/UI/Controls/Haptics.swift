import UIKit

/// Thin wrapper so every control asks the same switch and generators are reused.
@MainActor
final class Haptics {
    var enabled = true
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let selection = UISelectionFeedbackGenerator()

    func prepare() {
        guard enabled else { return }
        light.prepare()
        rigid.prepare()
        selection.prepare()
    }

    /// Joystick changed direction.
    func direction() {
        guard enabled else { return }
        selection.selectionChanged()
        selection.prepare()
    }

    /// Fire / function button pressed.
    func press() {
        guard enabled else { return }
        rigid.impactOccurred(intensity: 0.7)
        rigid.prepare()
    }

    func tap() {
        guard enabled else { return }
        light.impactOccurred()
    }
}
