import Emulator
import os

/// Thread-safe button state for two players. Touch controls, game controllers and
/// the UI's function bar write into separate sources; the emulation thread reads the
/// union once per frame.
public final class InputState: InputSource, @unchecked Sendable {
    public enum Source: Int, CaseIterable, Sendable {
        case touch, controller, functionBar, tilt
    }

    private struct State {
        var held = [[JoypadButtons]](
            repeating: [JoypadButtons](repeating: [], count: Source.allCases.count), count: 2)
        /// Buttons that pulse while held instead of staying down.
        var autofire: JoypadButtons = []
        /// Frames per on/off half-cycle (4 → 7.5 presses per second at 60 fps).
        var autofireHalfPeriod = 4
        var frame = [0, 0]
        var analog = [[AnalogAxes]](
            repeating: [AnalogAxes](repeating: .zero, count: Source.allCases.count), count: 2)
        var pointer = [(x: Int, y: Int)](repeating: (0, 0), count: 2)
    }

    private let lock = OSAllocatedUnfairLock(initialState: State())

    public init() {}

    public func set(_ buttons: JoypadButtons, from source: Source, port: Int = 0) {
        lock.withLock { $0.held[port][source.rawValue] = buttons }
    }

    public func update(from source: Source, port: Int = 0, _ change: (inout JoypadButtons) -> Void) {
        // `change` runs synchronously under the lock and is not stored, so it need not be Sendable.
        lock.withLockUnchecked { change(&$0.held[port][source.rawValue]) }
    }

    /// Sets the analog sticks one source contributes (steering wheel, pedals). Sources add up.
    public func setAnalog(_ axes: AnalogAxes, from source: Source, port: Int = 0) {
        lock.withLock { $0.analog[port][source.rawValue] = axes }
    }

    /// Changes the analog sticks one source contributes, in place.
    public func updateAnalog(from source: Source, port: Int = 0, _ change: (inout AnalogAxes) -> Void) {
        lock.withLockUnchecked { change(&$0.analog[port][source.rawValue]) }
    }

    /// Adds relative pointer movement (dial/trackball units) for the core to consume on its next poll.
    public func addPointerDelta(x: Int, y: Int = 0, port: Int = 0) {
        lock.withLock {
            $0.pointer[port].x += x
            $0.pointer[port].y += y
        }
    }

    public func setAutofire(_ buttons: JoypadButtons, halfPeriod: Int = 4) {
        lock.withLock {
            $0.autofire = buttons
            $0.autofireHalfPeriod = max(1, halfPeriod)
        }
    }

    public func clear() {
        lock.withLock { state in
            for p in state.held.indices {
                for s in state.held[p].indices { state.held[p][s] = [] }
                for s in state.analog[p].indices { state.analog[p][s] = .zero }
                state.pointer[p] = (0, 0)
            }
        }
    }

    /// Called by the emulation thread once per frame per port (input poll).
    public func buttons(port: Int) -> JoypadButtons {
        lock.withLock { state in
            guard state.held.indices.contains(port) else { return [] }
            var buttons = state.held[port].reduce(JoypadButtons()) { $0.union($1) }
            let pulsing = buttons.intersection(state.autofire)
            if pulsing.isEmpty {
                state.frame[port] = 0
            } else {
                // First frame of a press is always "down", so a tap still fires immediately.
                if (state.frame[port] / state.autofireHalfPeriod) % 2 == 1 { buttons.subtract(pulsing) }
                state.frame[port] += 1
            }
            return buttons
        }
    }

    public func analog(port: Int) -> AnalogAxes {
        lock.withLock { state in
            guard state.analog.indices.contains(port) else { return .zero }
            return state.analog[port].reduce(AnalogAxes.zero) { $0.adding($1) }
        }
    }

    public func takePointerDelta(port: Int) -> (x: Int, y: Int) {
        lock.withLock { state in
            guard state.pointer.indices.contains(port) else { return (0, 0) }
            defer { state.pointer[port] = (0, 0) }
            return state.pointer[port]
        }
    }
}
