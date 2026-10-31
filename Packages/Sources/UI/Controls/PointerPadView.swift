import Input
import UIKit

/// Relative touch surface for dial and trackball games. One finger at a time; its movement is
/// handed to the core as relative mouse movement (`InputState.addPointerDelta`), which is what
/// the arcade's dial or trackball reports. Lifting the finger stops the dial: nothing is
/// "held", exactly like letting go of a spinner.
///
/// Used three ways: as the paddle zone below Arkanoid's picture (a sweep across the whole
/// zone moves the paddle across the playfield), as a pad below the picture for Marble Madness,
/// and invisibly on top of the picture itself so the ball can be touched directly.
final class PointerPadView: UIView {
    enum Axes { case horizontal, both }

    var input: InputState?
    var haptics: Haptics?
    var axes: Axes = .horizontal { didSet { setNeedsLayout() } }
    /// Core mouse units per point of finger travel. When nil, `sweepUnits` spread over the view width is used.
    var unitsPerPoint: CGFloat?
    var sweepUnits: CGFloat = 400
    /// Mix the movement into two axes at ±45° (see `GameDescriptor.isometricPointer`).
    var isometric = false
    var showsGuide = true { didSet { track.isHidden = !showsGuide; knob.isHidden = !showsGuide } }
    var tint: UIColor = .systemCyan { didSet { applyColors() } }

    private var activeTouch: UITouch?
    private var lastPoint: CGPoint = .zero
    private var remainder: CGPoint = .zero
    private var knobOffset: CGPoint = .zero
    private let track = CAShapeLayer()
    private let knob = CAShapeLayer()
    private var knobRadius: CGFloat { 26 }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = false
        [track, knob].forEach(layer.addSublayer)
        isAccessibilityElement = true
        accessibilityTraits = .allowsDirectInteraction
        applyColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    private var effectiveUnitsPerPoint: CGFloat {
        unitsPerPoint ?? (bounds.width > 0 ? sweepUnits / bounds.width : 1)
    }

    private func applyColors() {
        track.fillColor = tint.withAlphaComponent(0.08).cgColor
        track.strokeColor = tint.withAlphaComponent(0.5).cgColor
        track.lineWidth = 2
        knob.fillColor = tint.withAlphaComponent(0.35).cgColor
        knob.strokeColor = tint.withAlphaComponent(0.9).cgColor
        knob.lineWidth = 2
        [track, knob].forEach {
            $0.shadowColor = tint.cgColor
            $0.shadowRadius = 8
            $0.shadowOpacity = 0.5
            $0.shadowOffset = .zero
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let inset: CGFloat = 12
        switch axes {
        case .horizontal:
            let rect = CGRect(x: inset, y: bounds.midY - knobRadius, width: max(0, bounds.width - 2 * inset), height: 2 * knobRadius)
            track.path = UIBezierPath(roundedRect: rect, cornerRadius: knobRadius).cgPath
        case .both:
            let rect = bounds.insetBy(dx: inset, dy: inset)
            track.path = UIBezierPath(roundedRect: rect, cornerRadius: 28).cgPath
        }
        knob.path = UIBezierPath(ovalIn: CGRect(x: -knobRadius, y: -knobRadius, width: 2 * knobRadius, height: 2 * knobRadius)).cgPath
        placeKnob(animated: false)
        CATransaction.commit()
    }

    private func placeKnob(animated: Bool) {
        let limitX = max(0, bounds.width / 2 - 12 - knobRadius)
        let limitY = axes == .both ? max(0, bounds.height / 2 - 12 - knobRadius) : 0
        knobOffset.x = min(max(knobOffset.x, -limitX), limitX)
        knobOffset.y = min(max(knobOffset.y, -limitY), limitY)
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.15)
        knob.position = CGPoint(x: bounds.midX + knobOffset.x, y: bounds.midY + knobOffset.y)
        CATransaction.commit()
    }

    // MARK: Touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        lastPoint = touch.location(in: self)
        remainder = .zero
        haptics?.prepare()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        // Coalesced touches keep fast flicks smooth: the display runs at 120 Hz, the game at 60.
        for sample in event?.coalescedTouches(for: touch) ?? [touch] {
            advance(to: sample.location(in: self))
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finish(touches) }

    private func finish(_ touches: Set<UITouch>) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        activeTouch = nil
        knobOffset = .zero
        placeKnob(animated: true)
    }

    private func advance(to point: CGPoint) {
        let dx = point.x - lastPoint.x
        let dy = point.y - lastPoint.y
        lastPoint = point
        knobOffset.x += dx
        if axes == .both { knobOffset.y += dy }
        placeKnob(animated: false)

        let scale = effectiveUnitsPerPoint
        var mx = dx * scale
        var my = axes == .both ? dy * scale : 0
        if isometric {
            // The game's axes run down-right (X) and down-left (Y): screen right = X - Y, down = X + Y.
            (mx, my) = (mx / 2 + my, my - mx / 2)
        }
        let ux = mx + remainder.x
        let uy = my + remainder.y
        let ix = Int(ux.rounded(.towardZero))
        let iy = Int(uy.rounded(.towardZero))
        remainder = CGPoint(x: ux - CGFloat(ix), y: uy - CGFloat(iy))
        if ix != 0 || iy != 0 { input?.addPointerDelta(x: ix, y: iy) }
    }
}
