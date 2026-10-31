import CoreGraphics
import Emulator
import Metal
import QuartzCore
import os

public struct RenderSettings: Sendable, Equatable {
    public var scaling: ScalingMode = .fit
    public var crt = false
    public var crtCurvature: Float = 0.08
    public var crtScanlines: Float = 0.7
    public var crtMask: Float = 0.35

    public init() {}
}

/// Uploads core frames to a texture and draws them into a CAMetalLayer.
///
/// `upload` and `draw` run on the emulation thread; `settings` can be changed from any
/// thread. Up to three frames are in flight; texture slots are reused only after the GPU
/// has finished with them.
public final class GameRenderer: @unchecked Sendable {
    public let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    /// At most two command buffers in flight; with three texture slots one is always free.
    private let inFlight = DispatchSemaphore(value: 2)
    private var textures: [MTLTexture?] = [nil, nil, nil]
    /// Command buffers still reading each slot (decremented from Metal's completion thread).
    private let slotUsers = OSAllocatedUnfairLock(initialState: [0, 0, 0])
    private var slot = 0
    private var current: MTLTexture?
    private var conversion: [UInt32] = []
    private let settingsLock = OSAllocatedUnfairLock(initialState: RenderSettings())

    /// Pixel format of the target (the layer's, or the offscreen texture's).
    public static let colorFormat = MTLPixelFormat.bgra8Unorm

    public var settings: RenderSettings {
        get { settingsLock.withLock { $0 } }
        set { settingsLock.withLock { $0 = newValue } }
    }

    public init(device: MTLDevice? = MTLCreateSystemDefaultDevice()) throws {
        guard let device, let queue = device.makeCommandQueue() else { throw RenderError.noMetal }
        self.device = device
        self.queue = queue
        // Shaders are compiled from source at runtime: Xcode 27 ships without the offline
        // Metal toolchain, and runtime compilation keeps the build free of that download.
        guard let url = Bundle.module.url(forResource: "Shaders", withExtension: "metal") else {
            throw RenderError.missingShaderSource
        }
        let library = try device.makeLibrary(source: String(contentsOf: url, encoding: .utf8), options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "game_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "game_fragment")
        descriptor.colorAttachments[0].pixelFormat = Self.colorFormat
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
    }

    public enum RenderError: Error { case noMetal, missingShaderSource }

    // MARK: Upload

    public func upload(_ frame: VideoFrame) {
        // Every frame ends up as BGRA8: the 16-bit packed formats (b5g6r5Unorm) are not
        // available on the simulator's (Mac) GPU, and 0RGB1555 has no Metal equivalent.
        let format = MTLPixelFormat.bgra8Unorm
        // Next slot the GPU is not reading. One always exists (2 in flight, 3 slots),
        // and the current slot is skipped so a pending draw keeps its frame.
        let candidates = (1...textures.count).map { (slot + $0) % textures.count }
        slot = slotUsers.withLock { users in candidates.first { users[$0] == 0 && $0 != slot } } ?? candidates[0]
        var texture = textures[slot]
        if texture == nil || texture!.width != frame.width || texture!.height != frame.height
            || texture!.pixelFormat != format {
            let d = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: frame.width, height: frame.height, mipmapped: false)
            d.usage = .shaderRead
            d.storageMode = .shared
            texture = device.makeTexture(descriptor: d)
            textures[slot] = texture
        }
        guard let texture else { return }
        let region = MTLRegionMake2D(0, 0, frame.width, frame.height)

        if frame.format == .xrgb8888 {
            texture.replace(region: region, mipmapLevel: 0, withBytes: frame.pixels, bytesPerRow: frame.pitch)
        } else {
            let table = frame.format == .rgb565 ? Self.rgb565Table : Self.xrgb1555Table
            let count = frame.width * frame.height
            if conversion.count != count { conversion = [UInt32](repeating: 0, count: count) }
            conversion.withUnsafeMutableBufferPointer { out in
                table.withUnsafeBufferPointer { lut in
                    for y in 0..<frame.height {
                        let row = (frame.pixels + y * frame.pitch).assumingMemoryBound(to: UInt16.self)
                        let base = y * frame.width
                        for x in 0..<frame.width { out[base + x] = lut[Int(row[x])] }
                    }
                }
            }
            conversion.withUnsafeBytes {
                texture.replace(region: region, mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: frame.width * 4)
            }
        }
        current = texture
    }

    /// 16-bit pixel → BGRA8 (little-endian UInt32 0xAARRGGBB), channels expanded with bit replication.
    static let rgb565Table: [UInt32] = (0...0xFFFF).map { p in
        let r = UInt32(p >> 11 & 0x1F), g = UInt32(p >> 5 & 0x3F), b = UInt32(p & 0x1F)
        return 0xFF00_0000 | (r << 3 | r >> 2) << 16 | (g << 2 | g >> 4) << 8 | (b << 3 | b >> 2)
    }

    static let xrgb1555Table: [UInt32] = (0...0xFFFF).map { p in
        let r = UInt32(p >> 10 & 0x1F), g = UInt32(p >> 5 & 0x1F), b = UInt32(p & 0x1F)
        return 0xFF00_0000 | (r << 3 | r >> 2) << 16 | (g << 3 | g >> 2) << 8 | (b << 3 | b >> 2)
    }

    // MARK: Draw

    /// Draws the latest uploaded frame into the layer's next drawable.
    public func draw(to layer: CAMetalLayer, rotation: Int, displayAspectRatio: Double) {
        guard let source = current else { return }
        inFlight.wait()
        guard let drawable = layer.nextDrawable(),
              let commands = queue.makeCommandBuffer() else {
            inFlight.signal()
            return
        }
        encode(source: source, target: drawable.texture, rotation: rotation, displayAspectRatio: displayAspectRatio, into: commands)
        let used = slot
        slotUsers.withLock { $0[used] += 1 }
        commands.addCompletedHandler { [inFlight, slotUsers] _ in
            slotUsers.withLock { $0[used] -= 1 }
            inFlight.signal()
        }
        commands.present(drawable)
        commands.commit()
    }

    /// Renders synchronously into a new texture (tests, snapshots).
    public func renderOffscreen(width: Int, height: Int, rotation: Int, displayAspectRatio: Double) -> MTLTexture? {
        guard let source = current else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.colorFormat, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        guard let target = device.makeTexture(descriptor: d), let commands = queue.makeCommandBuffer() else { return nil }
        encode(source: source, target: target, rotation: rotation, displayAspectRatio: displayAspectRatio, into: commands)
        commands.commit()
        commands.waitUntilCompleted()
        return target
    }

    private func encode(
        source: MTLTexture, target: MTLTexture, rotation: Int, displayAspectRatio: Double, into commands: MTLCommandBuffer
    ) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }

        let settings = self.settings
        let viewport = CGSize(width: target.width, height: target.height)
        let rect = GameLayout.destination(
            sourceWidth: source.width, sourceHeight: source.height, displayAspectRatio: displayAspectRatio,
            rotation: rotation, viewport: viewport, mode: settings.scaling)

        var uniforms = GameUniforms(
            destRect: SIMD4(
                Float(rect.minX / viewport.width * 2 - 1),
                Float(1 - rect.maxY / viewport.height * 2),
                Float(rect.width / viewport.width * 2),
                Float(rect.height / viewport.height * 2)),
            sourceSize: SIMD2(Float(source.width), Float(source.height)),
            outputSize: SIMD2(Float(rect.width), Float(rect.height)),
            rotation: Int32(rotation & 3),
            filter: settings.scaling == .integer ? 0 : 1,
            crt: settings.crt ? 1 : 0,
            curvature: settings.crtCurvature,
            scanlineStrength: settings.crtScanlines,
            maskStrength: settings.crtMask)

        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<GameUniforms>.stride, index: 0)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<GameUniforms>.stride, index: 0)
        encoder.setFragmentTexture(source, index: 0)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        encoder.endEncoding()
    }
}

/// Mirrors `GameUniforms` in Shaders.metal (same field order and types).
struct GameUniforms {
    var destRect: SIMD4<Float>
    var sourceSize: SIMD2<Float>
    var outputSize: SIMD2<Float>
    var rotation: Int32
    var filter: Int32
    var crt: Int32
    var curvature: Float
    var scanlineStrength: Float
    var maskStrength: Float
}

/// Read access to the 16-bit conversion tables (tests, diagnostics).
public enum GameRendererTables {
    public static func rgb565(_ pixel: UInt16) -> UInt32 { GameRenderer.rgb565Table[Int(pixel)] }
    public static func xrgb1555(_ pixel: UInt16) -> UInt32 { GameRenderer.xrgb1555Table[Int(pixel)] }
}
