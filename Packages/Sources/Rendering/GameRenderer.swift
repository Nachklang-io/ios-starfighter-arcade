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
    private var conversion: [UInt16] = []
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
        let library = try device.makeDefaultLibrary(bundle: .module)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "game_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "game_fragment")
        descriptor.colorAttachments[0].pixelFormat = Self.colorFormat
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
    }

    public enum RenderError: Error { case noMetal }

    // MARK: Upload

    public func upload(_ frame: VideoFrame) {
        let format: MTLPixelFormat = frame.format == .xrgb8888 ? .bgra8Unorm : .b5g6r5Unorm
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

        if frame.format == .xrgb1555 {
            // Metal has no 0RGB1555 format with this channel order; convert to RGB565.
            conversion.reserveCapacity(frame.width * frame.height)
            conversion.removeAll(keepingCapacity: true)
            for y in 0..<frame.height {
                let row = (frame.pixels + y * frame.pitch).assumingMemoryBound(to: UInt16.self)
                for x in 0..<frame.width {
                    let p = row[x]
                    let r = (p >> 10) & 0x1F, g = (p >> 5) & 0x1F, b = p & 0x1F
                    conversion.append(r << 11 | (g << 1 | g >> 4) << 5 | b)
                }
            }
            conversion.withUnsafeBytes {
                texture.replace(region: region, mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: frame.width * 2)
            }
        } else {
            texture.replace(region: region, mipmapLevel: 0, withBytes: frame.pixels, bytesPerRow: frame.pitch)
        }
        current = texture
    }

    // MARK: Draw

    /// Draws the latest uploaded frame into the layer's next drawable.
    public func draw(to layer: CAMetalLayer, rotation: Int, aspectRatio: Double) {
        guard let source = current else { return }
        inFlight.wait()
        guard let drawable = layer.nextDrawable(),
              let commands = queue.makeCommandBuffer() else {
            inFlight.signal()
            return
        }
        encode(source: source, target: drawable.texture, rotation: rotation, aspectRatio: aspectRatio, into: commands)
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
    public func renderOffscreen(width: Int, height: Int, rotation: Int, aspectRatio: Double) -> MTLTexture? {
        guard let source = current else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Self.colorFormat, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        guard let target = device.makeTexture(descriptor: d), let commands = queue.makeCommandBuffer() else { return nil }
        encode(source: source, target: target, rotation: rotation, aspectRatio: aspectRatio, into: commands)
        commands.commit()
        commands.waitUntilCompleted()
        return target
    }

    private func encode(
        source: MTLTexture, target: MTLTexture, rotation: Int, aspectRatio: Double, into commands: MTLCommandBuffer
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
            sourceWidth: source.width, sourceHeight: source.height, aspectRatio: aspectRatio,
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
