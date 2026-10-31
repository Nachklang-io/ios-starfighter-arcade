import CLibretroBridge
import Foundation
import os

/// Receives the core's output. Called on the emulation thread, synchronously inside `runFrame()`.
public protocol LibretroCoreHost: AnyObject {
    /// `frame.pixels` is only valid for the duration of the call.
    func core(_ core: LibretroCore, didRender frame: VideoFrame)
    /// Interleaved stereo Int16 samples, `frames` stereo frames.
    func core(_ core: LibretroCore, didProduceAudio samples: UnsafePointer<Int16>, frames: Int)
    /// Snapshot of the buttons held for `port`, taken once per frame at input poll.
    func core(_ core: LibretroCore, buttonsFor port: Int) -> JoypadButtons
    /// Analog stick positions for `port`, taken once per frame at input poll.
    func core(_ core: LibretroCore, analogFor port: Int) -> AnalogAxes
    /// Relative pointer movement since the previous frame (consumed).
    func core(_ core: LibretroCore, pointerDeltaFor port: Int) -> (x: Int, y: Int)
}

public extension LibretroCoreHost {
    func core(_ core: LibretroCore, analogFor port: Int) -> AnalogAxes { .zero }
    func core(_ core: LibretroCore, pointerDeltaFor port: Int) -> (x: Int, y: Int) { (0, 0) }
}

/// Swift side of the libretro frontend. Not thread-safe: create, use and destroy it on
/// one thread (the emulation thread). libretro is process-global, so only one instance
/// may be loaded at a time.
public final class LibretroCore {
    public struct Configuration: Sendable {
        public var systemDirectory: URL
        public var saveDirectory: URL
        /// Core option overrides (`key` → value); everything else uses the core's defaults.
        public var options: [String: String]

        public init(systemDirectory: URL, saveDirectory: URL, options: [String: String] = [:]) {
            self.systemDirectory = systemDirectory
            self.saveDirectory = saveDirectory
            self.options = options
        }
    }

    public enum LoadError: Error, Equatable {
        case anotherCoreIsLoaded
        case loadFailed(String)
    }

    public weak var host: LibretroCoreHost?

    public private(set) var avInfo = AVInfo.zero
    public private(set) var pixelFormat = PixelFormat.rgb565
    /// Counter-clockwise quarter turns requested via RETRO_ENVIRONMENT_SET_ROTATION.
    public private(set) var rotation = 0
    public private(set) var inputDescriptors: [InputDescriptor] = []
    public private(set) var isLoaded = false
    /// Size of the last delivered frame (before rotation).
    public private(set) var lastFrameSize = (width: 0, height: 0)
    /// Last messages from the core's logger, newest last (diagnostics, bounded).
    public private(set) var recentLog: [String] = []

    private var configuration: Configuration
    private var optionDefaults: [String: String] = [:]
    private var optionsChanged = false
    private var cStrings: [String: UnsafeMutablePointer<CChar>] = [:]
    private var buttons: [JoypadButtons] = [[], []]
    private var analogs: [AnalogAxes] = [.zero, .zero]
    private var pointers: [(x: Int, y: Int)] = [(0, 0), (0, 0)]

    private static let logger = Logger(subsystem: "StarfighterArcade", category: "core")
    private static let loadedLock = OSAllocatedUnfairLock(initialState: false)

    public init(configuration: Configuration) {
        self.configuration = configuration
    }

    deinit {
        if isLoaded { unload() }
        cStrings.values.forEach { free($0) }
    }

    // MARK: Lifecycle

    public func load(gameAt url: URL) throws {
        let acquired = Self.loadedLock.withLock { busy -> Bool in
            if busy { return false }
            busy = true
            return true
        }
        guard acquired else { throw LoadError.anotherCoreIsLoaded }

        var frontend = lr_frontend(
            context: Unmanaged.passUnretained(self).toOpaque(),
            environment: { ctx, cmd, data in LibretroCore.from(ctx).environment(cmd, data) },
            video_refresh: { ctx, data, w, h, pitch in LibretroCore.from(ctx).videoRefresh(data, w, h, pitch) },
            audio_batch: { ctx, data, frames in LibretroCore.from(ctx).audioBatch(data, frames) },
            input_poll: { ctx in LibretroCore.from(ctx).inputPoll() },
            input_state: { ctx, port, device, index, id in
                LibretroCore.from(ctx).inputState(port, device, index, id)
            },
            log: { ctx, level, message in LibretroCore.from(ctx).log(level, message) }
        )
        lr_install_frontend(&frontend)
        retro_init()

        let ok = url.path.withCString { path in
            var game = retro_game_info(path: path, data: nil, size: 0, meta: nil)
            return retro_load_game(&game)
        }
        guard ok else {
            retro_deinit()
            lr_uninstall_frontend()
            Self.loadedLock.withLock { $0 = false }
            throw LoadError.loadFailed(recentLog.last ?? "retro_load_game returned false")
        }
        isLoaded = true

        var av = retro_system_av_info()
        retro_get_system_av_info(&av)
        avInfo = AVInfo(av)
        for port in 0..<2 {
            retro_set_controller_port_device(UInt32(port), UInt32(RETRO_DEVICE_JOYPAD))
        }
    }

    public func runFrame() {
        precondition(isLoaded)
        retro_run()
    }

    public func reset() {
        precondition(isLoaded)
        retro_reset()
    }

    /// Unloading lets the core write NVRAM and hiscores to the save directory.
    public func unload() {
        guard isLoaded else { return }
        retro_unload_game()
        retro_deinit()
        lr_uninstall_frontend()
        isLoaded = false
        Self.loadedLock.withLock { $0 = false }
    }

    /// Changes core options at runtime; the core picks them up via GET_VARIABLE_UPDATE.
    public func setOption(_ key: String, _ value: String) {
        configuration.options[key] = value
        optionsChanged = true
    }

    public func optionValue(_ key: String) -> String? {
        configuration.options[key] ?? optionDefaults[key]
    }

    // MARK: Callbacks

    private static func from(_ ctx: UnsafeMutableRawPointer?) -> LibretroCore {
        Unmanaged<LibretroCore>.fromOpaque(ctx!).takeUnretainedValue()
    }

    private func environment(_ cmd: UInt32, _ data: UnsafeMutableRawPointer?) -> Bool {
        // Mask off RETRO_ENVIRONMENT_EXPERIMENTAL / PRIVATE flags.
        switch Int32(cmd & 0xFFFF) {
        case RETRO_ENVIRONMENT_GET_LOG_INTERFACE:
            guard let data else { return false }
            lr_fill_log_interface(data.assumingMemoryBound(to: retro_log_callback.self))
            return true

        case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY:
            return storePath(configuration.systemDirectory, key: "dir.system", into: data)

        case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY:
            return storePath(configuration.saveDirectory, key: "dir.save", into: data)

        case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT:
            guard let raw = data?.load(as: retro_pixel_format.self),
                  let format = PixelFormat(raw) else { return false }
            pixelFormat = format
            return true

        case RETRO_ENVIRONMENT_SET_ROTATION:
            guard let value = data?.load(as: UInt32.self) else { return false }
            rotation = Int(value % 4)
            return true

        case RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS:
            guard let data else { return false }
            inputDescriptors = InputDescriptor.list(from: data.assumingMemoryBound(to: retro_input_descriptor.self))
            return true

        case RETRO_ENVIRONMENT_SET_SYSTEM_AV_INFO:
            guard let data else { return false }
            avInfo = AVInfo(data.load(as: retro_system_av_info.self))
            return true

        case RETRO_ENVIRONMENT_SET_GEOMETRY:
            guard let data else { return false }
            avInfo.geometry = AVInfo.Geometry(data.load(as: retro_game_geometry.self))
            return true

        case RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION:
            data?.storeBytes(of: 2, as: UInt32.self)
            return data != nil

        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2:
            guard let data else { return false }
            readOptionDefaults(data.load(as: retro_core_options_v2.self))
            return true

        case RETRO_ENVIRONMENT_GET_VARIABLE:
            guard let variable = data?.assumingMemoryBound(to: retro_variable.self),
                  let keyPtr = variable.pointee.key else { return false }
            let key = String(cString: keyPtr)
            guard let value = optionValue(key) else { return false }
            variable.pointee.value = UnsafePointer(cString(value, key: "opt.\(key)"))
            return true

        case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE:
            data?.storeBytes(of: optionsChanged, as: Bool.self)
            optionsChanged = false
            return data != nil

        case RETRO_ENVIRONMENT_SET_PERFORMANCE_LEVEL, RETRO_ENVIRONMENT_SET_CONTROLLER_INFO:
            return true

        case RETRO_ENVIRONMENT_SET_MESSAGE:
            if let message = data?.load(as: retro_message.self).msg {
                appendLog(String(cString: message))
            }
            return true

        default:
            // Unsupported on purpose: VFS (core falls back to stdio), perf/LED interfaces,
            // audio buffer status, v0/v1 options (we answer version 2).
            return false
        }
    }

    private func videoRefresh(_ data: UnsafeRawPointer?, _ width: UInt32, _ height: UInt32, _ pitch: Int) {
        // NULL means "duplicate the previous frame".
        guard let data, let host else { return }
        lastFrameSize = (Int(width), Int(height))
        host.core(self, didRender: VideoFrame(
            pixels: data, width: Int(width), height: Int(height), pitch: pitch, format: pixelFormat))
    }

    private func audioBatch(_ data: UnsafePointer<Int16>?, _ frames: Int) -> Int {
        if let data, frames > 0 { host?.core(self, didProduceAudio: data, frames: frames) }
        return frames
    }

    private func inputPoll() {
        for port in buttons.indices {
            buttons[port] = host?.core(self, buttonsFor: port) ?? []
            analogs[port] = host?.core(self, analogFor: port) ?? .zero
            pointers[port] = host?.core(self, pointerDeltaFor: port) ?? (0, 0)
        }
    }

    private func inputState(_ port: UInt32, _ device: UInt32, _ index: UInt32, _ id: UInt32) -> Int16 {
        guard Int(port) < buttons.count else { return 0 }
        let port = Int(port)
        switch Int32(truncatingIfNeeded: device) {
        case RETRO_DEVICE_JOYPAD:
            let held = buttons[port]
            if id == UInt32(RETRO_DEVICE_ID_JOYPAD_MASK) { return Int16(truncatingIfNeeded: held.rawValue) }
            return held.contains(id: id) ? 1 : 0
        case RETRO_DEVICE_MOUSE:
            switch Int32(truncatingIfNeeded: id) {
            case RETRO_DEVICE_ID_MOUSE_X: return Int16(clamping: pointers[port].x)
            case RETRO_DEVICE_ID_MOUSE_Y: return Int16(clamping: pointers[port].y)
            default: return 0
            }
        case RETRO_DEVICE_ANALOG:
            let axes = analogs[port]
            let isX = Int32(truncatingIfNeeded: id) == RETRO_DEVICE_ID_ANALOG_X
            guard isX || Int32(truncatingIfNeeded: id) == RETRO_DEVICE_ID_ANALOG_Y else { return 0 }
            switch Int32(truncatingIfNeeded: index) {
            case RETRO_DEVICE_INDEX_ANALOG_LEFT: return isX ? axes.leftX : axes.leftY
            case RETRO_DEVICE_INDEX_ANALOG_RIGHT: return isX ? axes.rightX : axes.rightY
            default: return 0
            }
        default:
            return 0
        }
    }

    private func log(_ level: retro_log_level, _ message: UnsafePointer<CChar>?) {
        guard let message else { return }
        let text = String(cString: message).trimmingCharacters(in: .newlines)
        switch level {
        case RETRO_LOG_ERROR: Self.logger.error("\(text, privacy: .public)")
        case RETRO_LOG_WARN: Self.logger.warning("\(text, privacy: .public)")
        case RETRO_LOG_DEBUG: Self.logger.debug("\(text, privacy: .public)")
        default: Self.logger.info("\(text, privacy: .public)")
        }
        appendLog(text)
    }

    // MARK: Helpers

    private func appendLog(_ text: String) {
        recentLog.append(text)
        if recentLog.count > 200 { recentLog.removeFirst(recentLog.count - 200) }
    }

    /// Returns a C string that stays valid until the next value for `key` (or deinit).
    private func cString(_ value: String, key: String) -> UnsafeMutablePointer<CChar> {
        if let existing = cStrings[key], String(cString: existing) == value { return existing }
        if let old = cStrings[key] { free(old) }
        let copy = strdup(value)!
        cStrings[key] = copy
        return copy
    }

    private func storePath(_ url: URL, key: String, into data: UnsafeMutableRawPointer?) -> Bool {
        guard let data else { return false }
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let pointer = UnsafePointer(cString(url.path, key: key))
        data.storeBytes(of: pointer, as: UnsafePointer<CChar>?.self)
        return true
    }

    private func readOptionDefaults(_ options: retro_core_options_v2) {
        guard var definition = options.definitions else { return }
        while let key = definition.pointee.key {
            if let value = definition.pointee.default_value {
                optionDefaults[String(cString: key)] = String(cString: value)
            }
            definition += 1
        }
    }
}
