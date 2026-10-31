import CoreMotion
import Emulator
import UIKit

/// Steers a driving game from the device's motion: rotating it like a steering wheel sets the
/// analog steering axis, tilting the top edge away accelerates, tilting it towards you brakes.
///
/// Both halves are optional. Output goes to the `.tilt` source of `InputState`: port 0's left
/// stick carries steering (X) and accelerator (Y), port 1's left stick the brake (Y) — the
/// way OutRun's driver reads them. libretro's stick Y is negative upwards and the driver's
/// default for "up" is accelerate / brake, so a pressed pedal is a negative value.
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
        input.setAnalog(.zero, from: .tilt, port: 1)
    }

    private func handle(_ gravity: CMAcceleration) {
        let pose = TiltMapper.pose(gravityX: gravity.x, y: gravity.y, z: gravity.z, orientation: Self.currentOrientation())
        if neutralPitch == nil { neutralPitch = pose.pitch }

        var port0 = AnalogAxes()
        var port1 = AnalogAxes()
        if config.steering {
            let steer = TiltMapper.steering(wheel: pose.wheel, sensitivity: config.sensitivity)
            port0.leftX = Int16(clamping: Int((steer * 32767).rounded()))
        }
        if config.pedals, let neutral = neutralPitch {
            let pedals = TiltMapper.pedals(pitch: pose.pitch, neutral: neutral)
            port0.leftY = Int16(clamping: -Int((pedals.gas * 32767).rounded()))
            port1.leftY = Int16(clamping: -Int((pedals.brake * 32767).rounded()))
        }
        input.setAnalog(port0, from: .tilt, port: 0)
        input.setAnalog(port1, from: .tilt, port: 1)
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
