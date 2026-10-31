import Emulator
import Games
import Input
import UIKit

/// Left-hand (or mirrored) steering zone. The whole view is touchable; one finger at a
/// time steers. In `.horizontal` mode only left/right are produced and the visual is a
/// slider track, in `.eightWay` mode a ring with a knob.
///
/// Anchor: `.dynamic` puts the centre where the finger lands, `.fixed` measures from the
/// drawn ring's centre wherever the finger is in the zone.
final class SteeringPadView: UIView {
    var input: InputState?
    var haptics: Haptics?
    var stickMode: StickMode = .horizontal { didSet { setNeedsLayout() } }
    var stickStyle: SettingsStore.StickStyle = .dynamic { didSet { setNeedsLayout() } }
    /// Controls size multiplier from settings.
    var scale: CGFloat = 1 { didSet { setNeedsLayout() } }
    var tint: UIColor = .systemCyan { didSet { applyColors() } }

    private var digitizer = JoystickDigitizer()
    private var activeTouch: UITouch?
    private var anchor: CGPoint = .zero
    private let base = CAShapeLayer()
    private let knob = CAShapeLayer()
    private let arrows = CAShapeLayer()

    // Shrinks on narrow zones (iPhone SE landscape) so the track keeps a margin to the screen edge.
    private var radius: CGFloat {
        let wanted = 64 * scale
        guard bounds.width > 0 else { return wanted }
        return max(24, min(wanted, (bounds.width - 24) / 2 - knobRadius))
    }
    private var knobRadius: CGFloat { 30 * scale }  // 60 pt diameter > 44 pt minimum

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        [base, arrows, knob].forEach(layer.addSublayer)
        isAccessibilityElement = true
        accessibilityTraits = .allowsDirectInteraction
        applyColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var restingCenter: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY + bounds.height * 0.08) }

    override func layoutSubviews() {
        super.layoutSubviews()
        if activeTouch == nil { anchor = restingCenter }
        drawBase()
        moveKnob(to: anchor, animated: false)
    }

    private func applyColors() {
        base.fillColor = tint.withAlphaComponent(0.08).cgColor
        base.strokeColor = tint.withAlphaComponent(0.55).cgColor
        base.lineWidth = 2
        arrows.fillColor = tint.withAlphaComponent(0.6).cgColor
        knob.fillColor = tint.withAlphaComponent(0.35).cgColor
        knob.strokeColor = tint.withAlphaComponent(0.9).cgColor
        knob.lineWidth = 2
        [base, knob].forEach {
            $0.shadowColor = tint.cgColor
            $0.shadowRadius = 8
            $0.shadowOpacity = 0.6
            $0.shadowOffset = .zero
        }
    }

    private func drawBase() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let r = radius
        let path: UIBezierPath
        let arrowPath = UIBezierPath()
        switch stickMode {
        case .horizontal:
            path = UIBezierPath(roundedRect: CGRect(x: anchor.x - r - knobRadius, y: anchor.y - knobRadius,
                                                    width: 2 * (r + knobRadius), height: 2 * knobRadius),
                                cornerRadius: knobRadius)
            for dir: CGFloat in [-1, 1] { arrowPath.append(triangle(at: CGPoint(x: anchor.x + dir * (r + knobRadius * 0.45), y: anchor.y), pointing: dir, vertical: false)) }
        case .eightWay:
            path = UIBezierPath(ovalIn: CGRect(x: anchor.x - r - knobRadius * 0.5, y: anchor.y - r - knobRadius * 0.5,
                                               width: 2 * r + knobRadius, height: 2 * r + knobRadius))
            for dir: CGFloat in [-1, 1] {
                arrowPath.append(triangle(at: CGPoint(x: anchor.x + dir * (r + knobRadius * 0.1), y: anchor.y), pointing: dir, vertical: false))
                arrowPath.append(triangle(at: CGPoint(x: anchor.x, y: anchor.y + dir * (r + knobRadius * 0.1)), pointing: dir, vertical: true))
            }
        }
        base.path = path.cgPath
        arrows.path = arrowPath.cgPath
        knob.path = UIBezierPath(ovalIn: CGRect(x: -knobRadius, y: -knobRadius, width: 2 * knobRadius, height: 2 * knobRadius)).cgPath
        CATransaction.commit()
    }

    private func triangle(at p: CGPoint, pointing dir: CGFloat, vertical: Bool) -> UIBezierPath {
        let s = 7 * scale
        let path = UIBezierPath()
        if vertical {
            path.move(to: CGPoint(x: p.x, y: p.y + dir * s))
            path.addLine(to: CGPoint(x: p.x - s, y: p.y - dir * s * 0.4))
            path.addLine(to: CGPoint(x: p.x + s, y: p.y - dir * s * 0.4))
        } else {
            path.move(to: CGPoint(x: p.x + dir * s, y: p.y))
            path.addLine(to: CGPoint(x: p.x - dir * s * 0.4, y: p.y - s))
            path.addLine(to: CGPoint(x: p.x - dir * s * 0.4, y: p.y + s))
        }
        path.close()
        return path
    }

    private func moveKnob(to point: CGPoint, animated: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.12)
        knob.position = point
        CATransaction.commit()
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        if stickStyle == .dynamic {
            anchor = touch.location(in: self)
            drawBase()
        }
        haptics?.prepare()
        track(touch)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        track(touch)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { release(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { release(touches) }

    private func release(_ touches: Set<UITouch>) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        activeTouch = nil
        digitizer.reset()
        input?.update(from: .touch) { $0.subtract(.directions) }
        anchor = restingCenter
        drawBase()
        moveKnob(to: anchor, animated: true)
    }

    private func track(_ touch: UITouch) {
        let p = touch.location(in: self)
        var dx = p.x - anchor.x
        var dy = stickMode == .horizontal ? 0 : p.y - anchor.y
        let length = (dx * dx + dy * dy).squareRoot()
        if length > radius {
            dx *= radius / length
            dy *= radius / length
        }
        moveKnob(to: CGPoint(x: anchor.x + dx, y: anchor.y + dy), animated: false)

        let before = digitizer.direction
        var buttons = digitizer.update(vector: CGVector(dx: dx / radius, dy: dy / radius))?.buttons ?? []
        if stickMode == .horizontal { buttons.subtract([.up, .down]) }
        input?.update(from: .touch) { held in
            held.subtract(.directions)
            held.formUnion(buttons)
        }
        if digitizer.direction != before, digitizer.direction != nil { haptics?.direction() }
    }
}
