import Foundation
import QuartzCore
import os

/// Where a running session sends video and audio. Called on the emulation thread.
public protocol EmulationOutput: AnyObject, Sendable {
    /// `frame.pixels` is only valid during the call.
    func upload(_ frame: VideoFrame)
    /// Called once per display tick after the frames for that tick have run.
    /// `displayAspectRatio` is width / height of the picture after rotation.
    func present(rotation: Int, displayAspectRatio: Double)
    func playAudio(_ samples: UnsafePointer<Int16>, frames: Int)
}

/// Supplies held buttons. Must be cheap and thread-safe (read from the emulation thread).
public protocol InputSource: AnyObject, Sendable {
    func buttons(port: Int) -> JoypadButtons
    /// Analog stick positions for `port` (steering wheel, pedals).
    func analog(port: Int) -> AnalogAxes
    /// Relative pointer movement accumulated since the last call (dial, spinner, trackball);
    /// returning it resets the accumulator.
    func takePointerDelta(port: Int) -> (x: Int, y: Int)
}

public extension InputSource {
    func analog(port: Int) -> AnalogAxes { .zero }
    func takePointerDelta(port: Int) -> (x: Int, y: Int) { (0, 0) }
}

/// Runs one loaded game on a dedicated thread, paced by a CADisplayLink on that thread's
/// run loop. Public methods may be called from any thread; they are forwarded to the
/// emulation thread with CFRunLoopPerformBlock.
public final class EmulationSession: @unchecked Sendable {
    public enum State: Sendable, Equatable {
        case starting
        case running
        case paused
        case stopped
        case failed(String)
    }

    /// What the UI needs to know after loading; delivered once on the main actor.
    public struct LoadedInfo: Sendable {
        public let avInfo: AVInfo
        public let rotation: Int
        public let inputDescriptors: [InputDescriptor]
    }

    public let gameURL: URL
    private let configuration: LibretroCore.Configuration
    private let output: EmulationOutput
    private let input: InputSource

    private let stateLock = OSAllocatedUnfairLock(initialState: State.starting)
    private let runLoopLock = OSAllocatedUnfairLock<RunLoopRef?>(initialState: nil)
    private var thread: Thread?

    // Emulation-thread-only state.
    private var core: LibretroCore?
    private var displayLink: CADisplayLink?
    private var paused = false
    private var stopRequested = false
    private var lastTimestamp: CFTimeInterval = 0
    private var frameDebt: Double = 0
    private let fpsMeter = FrameRateMeter()

    public var onLoaded: (@MainActor @Sendable (LoadedInfo) -> Void)?
    public var onStateChange: (@MainActor @Sendable (State) -> Void)?

    public init(gameURL: URL, configuration: LibretroCore.Configuration, output: EmulationOutput, input: InputSource) {
        self.gameURL = gameURL
        self.configuration = configuration
        self.output = output
        self.input = input
    }

    public var state: State { stateLock.withLock { $0 } }

    /// Emulated frames per second over the last second (diagnostics).
    public var measuredFPS: Double { fpsMeter.value }

    public func start() {
        let thread = Thread { [self] in threadMain() }
        thread.name = "Emulation"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
    }

    public func pause() { perform { $0.setPaused(true) } }
    public func resume() { perform { $0.setPaused(false) } }
    public func reset() { perform { $0.core?.reset() } }
    public func setOption(_ key: String, _ value: String) { perform { $0.core?.setOption(key, value) } }

    /// Unloads the game (writing NVRAM/hiscores) and ends the thread. `completion` runs on the main actor.
    public func stop(completion: (@MainActor @Sendable () -> Void)? = nil) {
        perform { session in
            session.stopRequested = true
            if let completion { session.afterStop = completion }
        }
    }

    private var afterStop: (@MainActor @Sendable () -> Void)?

    // MARK: Emulation thread

    private func threadMain() {
        runLoopLock.withLock { $0 = RunLoopRef(CFRunLoopGetCurrent()) }
        let core = LibretroCore(configuration: configuration)
        let host = CoreHost(session: self)
        core.host = host
        do {
            try core.load(gameAt: gameURL)
        } catch {
            transition(to: .failed(String(describing: error)))
            runLoopLock.withLock { $0 = nil }
            return
        }
        self.core = core
        let info = LoadedInfo(avInfo: core.avInfo, rotation: core.rotation, inputDescriptors: core.inputDescriptors)
        if let onLoaded { Task { @MainActor in onLoaded(info) } }

        let link = CADisplayLink(target: DisplayLinkTarget(session: self), selector: #selector(DisplayLinkTarget.tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        link.add(to: .current, forMode: .default)
        displayLink = link
        transition(to: paused ? .paused : .running)

        while !stopRequested {
            _ = autoreleasepool { RunLoop.current.run(mode: .default, before: .distantFuture) }
        }

        link.invalidate()
        displayLink = nil
        core.unload()
        self.core = nil
        runLoopLock.withLock { $0 = nil }
        transition(to: .stopped)
        if let afterStop { Task { @MainActor in afterStop() } }
    }

    fileprivate func tick(_ link: CADisplayLink) {
        guard let core, !paused, !stopRequested else {
            lastTimestamp = 0
            return
        }
        let fps = core.avInfo.fps > 0 ? core.avInfo.fps : 60
        if lastTimestamp == 0 {
            frameDebt = 1
        } else {
            // Clamp long gaps (debugger, hitch) so we never fast-forward through them.
            frameDebt += min(link.targetTimestamp - lastTimestamp, 0.1) * fps
        }
        lastTimestamp = link.targetTimestamp

        var ran = 0
        while frameDebt >= 1, ran < 3 {
            core.runFrame()
            frameDebt -= 1
            ran += 1
        }
        if frameDebt > 2 { frameDebt = 0 }
        guard ran > 0 else { return }
        fpsMeter.add(frames: ran, at: link.timestamp)
        let frame = core.lastFrameSize
        output.present(
            rotation: core.rotation,
            displayAspectRatio: core.avInfo.geometry.displayAspectRatio(
                frameWidth: frame.width, frameHeight: frame.height, rotation: core.rotation))
    }

    private func setPaused(_ value: Bool) {
        paused = value
        lastTimestamp = 0
        if core != nil { transition(to: value ? .paused : .running) }
    }

    private func transition(to state: State) {
        stateLock.withLock { $0 = state }
        if let onStateChange { Task { @MainActor in onStateChange(state) } }
    }

    private func perform(_ work: @escaping (EmulationSession) -> Void) {
        guard let runLoop = runLoopLock.withLock({ $0 })?.runLoop else {
            // Thread not started yet: apply the flags directly before it reads them.
            work(self)
            return
        }
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.defaultMode.rawValue) { [self] in work(self) }
        CFRunLoopWakeUp(runLoop)
    }

    /// CFRunLoopPerformBlock and CFRunLoopWakeUp are documented as callable from any
    /// thread; CFRunLoop just is not annotated Sendable.
    private struct RunLoopRef: @unchecked Sendable {
        let runLoop: CFRunLoop
        init(_ runLoop: CFRunLoop) { self.runLoop = runLoop }
    }

    fileprivate var outputForHost: EmulationOutput { output }
    fileprivate var inputForHost: InputSource { input }
}

/// Bridges LibretroCore's host protocol to the session's output/input (emulation thread).
private final class CoreHost: LibretroCoreHost {
    unowned let session: EmulationSession
    init(session: EmulationSession) { self.session = session }

    func core(_ core: LibretroCore, didRender frame: VideoFrame) {
        session.outputForHost.upload(frame)
    }

    func core(_ core: LibretroCore, didProduceAudio samples: UnsafePointer<Int16>, frames: Int) {
        session.outputForHost.playAudio(samples, frames: frames)
    }

    func core(_ core: LibretroCore, buttonsFor port: Int) -> JoypadButtons {
        session.inputForHost.buttons(port: port)
    }

    func core(_ core: LibretroCore, analogFor port: Int) -> AnalogAxes {
        session.inputForHost.analog(port: port)
    }

    func core(_ core: LibretroCore, pointerDeltaFor port: Int) -> (x: Int, y: Int) {
        session.inputForHost.takePointerDelta(port: port)
    }
}

/// CADisplayLink retains its target; this keeps the session itself out of that cycle.
private final class DisplayLinkTarget: NSObject {
    weak var session: EmulationSession?
    init(session: EmulationSession) { self.session = session }
    @objc func tick(_ link: CADisplayLink) { session?.tick(link) }
}

/// Counts emulated frames per wall-clock second.
final class FrameRateMeter: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: (start: 0.0, frames: 0, value: 0.0))

    func add(frames: Int, at time: CFTimeInterval) {
        lock.withLock { s in
            if s.start == 0 { s.start = time }
            s.frames += frames
            if time - s.start >= 1 {
                s.value = Double(s.frames) / (time - s.start)
                s.start = time
                s.frames = 0
            }
        }
    }

    var value: Double { lock.withLock { $0.value } }
}
