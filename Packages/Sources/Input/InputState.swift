import Emulator
import os

/// Thread-safe button state for two players. Touch controls, game controllers and
/// the UI's function bar write into separate sources; the emulation thread reads the
/// union once per frame.
public final class InputState: InputSource, @unchecked Sendable {
    public enum Source: Int, CaseIterable, Sendable {
        case touch, controller, functionBar
    }

    private struct State {
        var held = [[JoypadButtons]](
            repeating: [JoypadButtons](repeating: [], count: Source.allCases.count), count: 2)
        /// Buttons that pulse while held instead of staying down.
        var autofire: JoypadButtons = []
        /// Frames per on/off half-cycle (4 → 7.5 presses per second at 60 fps).
        var autofireHalfPeriod = 4
        var frame = [0, 0]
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

    public func setAutofire(_ buttons: JoypadButtons, halfPeriod: Int = 4) {
        lock.withLock {
            $0.autofire = buttons
            $0.autofireHalfPeriod = max(1, halfPeriod)
        }
    }

    public func clear() {
        lock.withLock { state in
            for p in state.held.indices { for s in state.held[p].indices { state.held[p][s] = [] } }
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
}
