import Emulator
import os

/// Thread-safe button state for two players. Touch controls, game controllers and
/// the UI's function bar write into separate sources; the emulation thread reads the
/// union once per frame.
public final class InputState: InputSource, @unchecked Sendable {
    public enum Source: Int, CaseIterable, Sendable {
        case touch, controller, functionBar
    }

    private let lock = OSAllocatedUnfairLock(initialState: [[JoypadButtons]](
        repeating: [JoypadButtons](repeating: [], count: Source.allCases.count), count: 2))

    public init() {}

    public func set(_ buttons: JoypadButtons, from source: Source, port: Int = 0) {
        lock.withLock { $0[port][source.rawValue] = buttons }
    }

    public func update(from source: Source, port: Int = 0, _ change: (inout JoypadButtons) -> Void) {
        // `change` runs synchronously under the lock and is not stored, so it need not be Sendable.
        lock.withLockUnchecked { change(&$0[port][source.rawValue]) }
    }

    public func clear() {
        lock.withLock { state in
            for p in state.indices { for s in state[p].indices { state[p][s] = [] } }
        }
    }

    public func buttons(port: Int) -> JoypadButtons {
        lock.withLock { state in
            guard state.indices.contains(port) else { return [] }
            return state[port].reduce([]) { $0.union($1) }
        }
    }
}
