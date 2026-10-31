import Emulator
import Input
import UIKit
import os

/// Fire zone. The entire view is the hit area: each touch is assigned to the nearest
/// button, so the thumb can find it without looking. Press and release are written to
/// the input state directly in touchesBegan/Ended, i.e. the next emulated frame sees them.
final class FireButtonsView: UIView {
    struct Button: Equatable {
        let label: String
        let buttons: JoypadButtons
        /// RetroPad port the buttons go to (OutRun's brake is player 2's "up").
        var port = 0
    }

    var input: InputState?
    var haptics: Haptics?
    var scale: CGFloat = 1 { didSet { setNeedsLayout() } }
    var tint: UIColor = .systemPink { didSet { setNeedsLayout() } }
    /// Mirrors the cluster so the main button sits towards the screen edge.
    var mirrored = false { didSet { setNeedsLayout() } }
    var buttons: [Button] = [Button(label: "A", buttons: .b)] {
        didSet {
            guard buttons != oldValue else { return }
            releaseAll()
            rebuildLayers()
        }
    }

    private static let logger = Logger(subsystem: "StarfighterArcade", category: "input")
    private var circles: [CAShapeLayer] = []
    private var labels: [CATextLayer] = []
    private var centers: [CGPoint] = []
    private var touchMap: [ObjectIdentifier: Int] = [:]
    private var pressCount: [Int] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isAccessibilityElement = true
        accessibilityTraits = .allowsDirectInteraction
        rebuildLayers()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private func diameter(_ index: Int) -> CGFloat { (index == 0 ? 96 : 66) * scale }

    private func rebuildLayers() {
        (circles + labels).forEach { $0.removeFromSuperlayer() }
        circles = buttons.map { _ in CAShapeLayer() }
        labels = buttons.map { _ in CATextLayer() }
        pressCount = buttons.map { _ in 0 }
        zip(circles, labels).forEach { layer.addSublayer($0); layer.addSublayer($1) }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Main button in the middle of the zone; extras on an arc above/inwards.
        // A lone button sits in the middle of its zone; with extras the cluster leans towards the screen edge.
        let lean: CGFloat = buttons.count > 1 ? 0.08 : 0
        let main = CGPoint(x: bounds.midX + (mirrored ? -1 : 1) * bounds.width * lean, y: bounds.midY + bounds.height * 0.08)
        centers = buttons.indices.map { i in
            guard i > 0 else { return main }
            let angle = (mirrored ? -1.0 : 1.0) * (Double(i) * 50 - 140) * .pi / 180
            let distance = (diameter(0) + diameter(i)) / 2 + 10 * scale
            return CGPoint(x: main.x + CGFloat(sin(angle)) * distance, y: main.y - CGFloat(cos(angle)) * distance)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for i in buttons.indices {
            let d = diameter(i)
            let circle = circles[i]
            circle.path = UIBezierPath(ovalIn: CGRect(x: -d / 2, y: -d / 2, width: d, height: d)).cgPath
            circle.position = centers[i]
            circle.lineWidth = 2.5
            circle.shadowColor = tint.cgColor
            circle.shadowRadius = 10
            circle.shadowOffset = .zero
            let label = labels[i]
            label.string = buttons[i].label
            label.font = UIFont.systemFont(ofSize: 10, weight: .heavy)
            // Long labels (BREMSE) shrink to stay inside their circle.
            label.fontSize = (i == 0 ? 22 : 16) * scale * min(1, 5.0 / CGFloat(max(buttons[i].label.count, 1)))
            label.alignmentMode = .center
            label.contentsScale = traitCollection.displayScale
            label.frame = CGRect(x: centers[i].x - d / 2, y: centers[i].y - label.fontSize * 0.62, width: d, height: label.fontSize * 1.3)
            applyAppearance(i)
        }
        CATransaction.commit()
        accessibilityLabel = buttons.map(\.label).joined(separator: ", ")
    }

    private func applyAppearance(_ i: Int) {
        let pressed = pressCount[i] > 0
        circles[i].fillColor = tint.withAlphaComponent(pressed ? 0.55 : 0.18).cgColor
        circles[i].strokeColor = tint.withAlphaComponent(pressed ? 1 : 0.7).cgColor
        circles[i].shadowOpacity = pressed ? 0.9 : 0.4
        labels[i].foregroundColor = UIColor.white.withAlphaComponent(pressed ? 1 : 0.8).cgColor
    }

    private func nearestButton(to p: CGPoint) -> Int? {
        centers.indices.min { hypot(centers[$0].x - p.x, centers[$0].y - p.y) < hypot(centers[$1].x - p.x, centers[$1].y - p.y) }
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches {
            guard let index = nearestButton(to: touch.location(in: self)) else { continue }
            touchMap[ObjectIdentifier(touch)] = index
            setPressed(index, delta: 1)
        }
        haptics?.press()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { end(touches) }

    private func end(_ touches: Set<UITouch>) {
        for touch in touches {
            guard let index = touchMap.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
            setPressed(index, delta: -1)
        }
    }

    private func setPressed(_ index: Int, delta: Int) {
        let wasDown = pressCount[index] > 0
        pressCount[index] = max(0, pressCount[index] + delta)
        let isDown = pressCount[index] > 0
        guard wasDown != isDown else { return }
        let bits = buttons[index].buttons
        Self.logger.debug("fire button \(index) \(isDown ? "down" : "up", privacy: .public)")
        input?.update(from: .touch, port: buttons[index].port) { isDown ? $0.formUnion(bits) : $0.subtract(bits) }
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.06)
        applyAppearance(index)
        CATransaction.commit()
    }

    func releaseAll() {
        for i in pressCount.indices where pressCount[i] > 0 {
            pressCount[i] = 1
            setPressed(i, delta: -1)
        }
        touchMap.removeAll()
    }
}
