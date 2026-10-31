import CoreMotion
import Emulator
import UIKit

/// Steers a driving game from the device's motion: rotating it like a steering wheel sets the
/// analog steering axis, tilting the top edge away accelerates, tilting it towards you brakes.
///
/// Both halves are optional. Output goes to the `.tilt` source of `InputState`. Steering is the
/// analog left stick X of port 0 (verified: -X = left, +X = right, like the d-pad). mame2003-plus
/// builds OutRun with digital controls, so accelerator and brake are RetroPad buttons (B and A):
/// tilting past a threshold presses them, with hysteresis so they do not flutter.
@MainActor
public final class TiltController {
    public struct Config: Sendable, Equatable {
        public var steering = false
        public var pedals = false
        /// Steering sensitivity multiplier (1 = full lock at 35°).
        public var sensitivity = 1.0
        public init(steering: Bool = false, pedals: Bool = false, sensitivity: Double = 1) {
            self.steering = steering
            self.pedals = pedals
            self.sensitivity = sensitivity
        }
        public var isActive: Bool { steering || pedals }
    }

    private let input: InputState
    private let motion = CMMotionManager()
    private var config = Config()
    private var running = false
    private var neutralPitch: Double?
    private var wantsRun = false
    private var gasDown = false
    private var brakeDown = false

    public init(input: InputState) {
        self.input = input
    }

    /// Applies new settings; starts or stops sensor updates as needed.
    public func configure(_ config: Config) {
        self.config = config
        if !config.isActive { stopUpdates(); return }
        if wantsRun { startUpdates() }
    }

    /// The game runs: begin reading sensors if the configuration asks for it.
    public func resume() {
        wantsRun = true
        if config.isActive { startUpdates() }
    }

    /// The game is paused or gone: stop sensors and release the pedals and wheel.
    public func suspend() {
        wantsRun = false
        stopUpdates()
    }

    /// The next sample becomes the neutral pedal position.
    public func recenter() { neutralPitch = nil }

    private func startUpdates() {
        guard !running, motion.isDeviceMotionAvailable else { return }
        running = true
        neutralPitch = nil
        // Tilting does not count as touch input: keep the screen from dimming mid-race.
        UIApplication.shared.isIdleTimerDisabled = true
        motion.deviceMotionUpdateInterval = 1.0 / 60.0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let data else { return }
            MainActor.assumeIsolated { self?.handle(data.gravity) }
        }
    }

    private func stopUpdates() {
        if running {
            motion.stopDeviceMotionUpdates()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        running = false
        input.setAnalog(.zero, from: .tilt, port: 0)
        input.set([], from: .tilt, port: 0)
        gasDown = false
        brakeDown = false
    }

    private func handle(_ gravity: CMAcceleration) {
        let pose = TiltMapper.pose(gravityX: gravity.x, y: gravity.y, z: gravity.z, orientation: Self.currentOrientation())
        if neutralPitch == nil { neutralPitch = pose.pitch }

        var axes = AnalogAxes()
        if config.steering {
            let steer = TiltMapper.steering(wheel: pose.wheel, sensitivity: config.sensitivity)
            axes.leftX = Int16(clamping: Int((steer * 32767).rounded()))
        }
        input.setAnalog(axes, from: .tilt, port: 0)

        var buttons: JoypadButtons = []
        if config.pedals, let neutral = neutralPitch {
            let pedals = TiltMapper.pedals(pitch: pose.pitch, neutral: neutral)
            gasDown = Self.schmitt(pedals.gas, wasDown: gasDown)
            brakeDown = Self.schmitt(pedals.brake, wasDown: brakeDown)
            if gasDown { buttons.insert(.b) }
            if brakeDown { buttons.insert(.a) }
        }
        input.set(buttons, from: .tilt, port: 0)
    }

    /// On above 0.3, off below 0.12.
    nonisolated public static func schmitt(_ value: Double, wasDown: Bool) -> Bool {
        wasDown ? value > 0.12 : value > 0.3
    }

    private static func currentOrientation() -> TiltOrientation {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        switch scene?.interfaceOrientation {
        case .landscapeRight?: return .landscapeRight
        case .landscapeLeft?: return .landscapeLeft
        case .portraitUpsideDown?: return .portraitUpsideDown
        default: return .portrait
        }
    }
}
