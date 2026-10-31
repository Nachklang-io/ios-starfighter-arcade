import Emulator
import GameController
import Observation
import os

/// Maps physical controllers (GameController framework) onto `InputState`'s
/// `.controller` source and reports whether one is connected, so the UI can hide the
/// touch controls.
///
/// Mapping (extended gamepad):
///   d-pad / left stick → directions, A → fire (RetroPad B), X → button 2, B → button 3,
///   Menu → pause, Options → coin, left shoulder → 1P start, right shoulder → 2P start.
@MainActor
@Observable
public final class GameControllerService {
    public private(set) var isConnected = false
    public private(set) var controllerName: String?

    /// Test hook: treat every controller as absent (the simulator always exposes a virtual
    /// "Gamepad", which would hide the touch controls).
    @ObservationIgnored public var ignoresControllers = false { didSet { refresh() } }

    /// OutRun: the left stick steers (analog), right trigger accelerates, left trigger brakes.
    @ObservationIgnored public var drivingAnalog = false

    /// Menu button (pause); called on the main actor.
    @ObservationIgnored public var onMenu: (() -> Void)?

    @ObservationIgnored private let input: InputState
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var stick = JoystickDigitizer(deadZone: 0.35)
    private static let logger = Logger(subsystem: "StarfighterArcade", category: "gamepad")

    public init(input: InputState) {
        self.input = input
    }

    public func start() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        })
        observers.append(center.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        })
        refresh()
    }

    public func stop() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
    }

    private func refresh() {
        let all = GCController.controllers()
        Self.logger.info("controllers: \(all.map { "\($0.vendorName ?? "?") ext=\($0.extendedGamepad != nil)" }.joined(separator: ", "), privacy: .public)")
        let pad = ignoresControllers ? nil : all.compactMap(\.extendedGamepad).first
        isConnected = pad != nil
        controllerName = pad?.controller?.vendorName
        input.set([], from: .controller)
        guard let pad else { return }

        pad.valueChangedHandler = { [weak self] pad, _ in
            // GameController delivers on the main queue by default (handlerQueue).
            MainActor.assumeIsolated { self?.read(pad) }
        }
        pad.buttonMenu.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            MainActor.assumeIsolated { self?.onMenu?() }
        }
    }

    private func read(_ pad: GCExtendedGamepad) {
        var buttons: JoypadButtons = []
        let dpad = pad.dpad
        if dpad.up.isPressed { buttons.insert(.up) }
        if dpad.down.isPressed { buttons.insert(.down) }
        if dpad.left.isPressed { buttons.insert(.left) }
        if dpad.right.isPressed { buttons.insert(.right) }
        if buttons.isDisjoint(with: .directions) {
            let s = pad.leftThumbstick
            // GameController: +y is up; the digitizer expects UIKit's +y down.
            if let direction = stick.update(vector: CGVector(dx: Double(s.xAxis.value), dy: Double(-s.yAxis.value))) {
                buttons.formUnion(direction.buttons)
            }
        }
        if pad.buttonA.isPressed { buttons.insert(.b) }
        if pad.buttonX.isPressed { buttons.insert(.a) }
        if pad.buttonB.isPressed { buttons.insert(.y) }
        if pad.buttonOptions?.isPressed == true { buttons.insert(.coin) }
        if pad.leftShoulder.isPressed { buttons.insert(.start) }
        if drivingAnalog {
            func axis(_ v: Float) -> Int16 { Int16(clamping: Int((v * 32767).rounded())) }
            input.setAnalog(AnalogAxes(leftX: axis(pad.leftThumbstick.xAxis.value), leftY: axis(-pad.rightTrigger.value)),
                            from: .controller)
            input.setAnalog(AnalogAxes(leftY: axis(-pad.leftTrigger.value)), from: .controller, port: 1)
            // The analog axes replace the digital pad for steering.
            buttons.subtract(.directions)
        }
        input.set(buttons, from: .controller)
        // 2P start goes to port 1.
        input.set(pad.rightShoulder.isPressed ? .start : [], from: .controller, port: 1)
    }
}
