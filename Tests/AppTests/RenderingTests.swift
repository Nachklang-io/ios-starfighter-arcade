import CoreGraphics
import Emulator
import Metal
import Rendering
import Testing

struct RenderingTests {
    /// 2x1 XRGB8888 frame: left pixel red, right pixel blue.
    private func renderTwoPixelFrame(rotation: Int, mode: ScalingMode = .integer) throws -> (top: UInt32, bottom: UInt32, left: UInt32, right: UInt32) {
        let renderer = try GameRenderer()
        var settings = RenderSettings()
        settings.scaling = mode
        renderer.settings = settings

        let pixels: [UInt32] = [0xFFFF_0000, 0xFF00_00FF]  // BGRA in memory = 0xAARRGGBB
        pixels.withUnsafeBytes { raw in
            renderer.upload(VideoFrame(pixels: raw.baseAddress!, width: 2, height: 1, pitch: 8, format: .xrgb8888))
        }
        let size = 40
        let texture = try #require(renderer.renderOffscreen(width: size, height: size, rotation: rotation, displayAspectRatio: rotation % 2 == 0 ? 2 : 0.5))
        var out = [UInt32](repeating: 0, count: size * size)
        out.withUnsafeMutableBytes { buffer in
            texture.getBytes(buffer.baseAddress!, bytesPerRow: size * 4, from: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0)
        }
        let c = size / 2
        return (out[5 * size + c], out[(size - 6) * size + c], out[c * size + 5], out[c * size + size - 6])
    }

    private func isRed(_ p: UInt32) -> Bool { p & 0x00FF_0000 == 0x00FF_0000 && p & 0xFF == 0 }
    private func isBlue(_ p: UInt32) -> Bool { p & 0xFF == 0xFF && p & 0x00FF_0000 == 0 }

    @Test func noRotationKeepsLeftAndRight() throws {
        let p = try renderTwoPixelFrame(rotation: 0)
        #expect(isRed(p.left) && isBlue(p.right))
    }

    /// libretro rotation 3 = 270° counter-clockwise = 90° clockwise (MAME ROT90):
    /// the frame's left edge ends up on top.
    @Test func rotation3TurnsClockwise() throws {
        let p = try renderTwoPixelFrame(rotation: 3)
        #expect(isRed(p.top) && isBlue(p.bottom))
    }

    @Test func rotation1TurnsCounterClockwise() throws {
        let p = try renderTwoPixelFrame(rotation: 1)
        #expect(isBlue(p.top) && isRed(p.bottom))
    }

    @Test func rgb565TableExpandsFullRange() {
        #expect(GameRendererTables.rgb565(0xFFFF) == 0xFFFF_FFFF)
        #expect(GameRendererTables.rgb565(0xF800) == 0xFFFF_0000)
        #expect(GameRendererTables.rgb565(0x001F) == 0xFF00_00FF)
    }

    // MARK: Aspect

    /// mame2003-plus: geometry already rotated (224x288, 0.75), frames 288x224, rotation 3.
    @Test func geometryInDisplayOrientationIsNotInvertedAgain() {
        let g = AVInfo.Geometry(baseWidth: 224, baseHeight: 288, maxWidth: 288, maxHeight: 288, aspectRatio: 0.75)
        #expect(g.displayAspectRatio(frameWidth: 288, frameHeight: 224, rotation: 3) == 0.75)
    }

    /// Cores that describe the delivered frame get their aspect inverted for quarter turns.
    @Test func geometryInFrameOrientationIsInverted() {
        let g = AVInfo.Geometry(baseWidth: 288, baseHeight: 224, maxWidth: 288, maxHeight: 288, aspectRatio: 4.0 / 3.0)
        #expect(abs(g.displayAspectRatio(frameWidth: 288, frameHeight: 224, rotation: 1) - 0.75) < 1e-9)
        #expect(abs(g.displayAspectRatio(frameWidth: 288, frameHeight: 224, rotation: 0) - 4.0 / 3.0) < 1e-9)
    }

    // MARK: Layout

    @Test func fitKeepsThreeByFourOnPhone() {
        // 288x224 native, aspect 4:3, rotated -> 3:4 portrait picture.
        let rect = GameLayout.destination(sourceWidth: 288, sourceHeight: 224, displayAspectRatio: 0.75,
                                          rotation: 3, viewport: CGSize(width: 1206, height: 1300), mode: .fit)
        #expect(abs(rect.width / rect.height - 0.75) < 0.01)
        #expect(rect.height <= 1300 && rect.width <= 1206)
        #expect(rect.height == 1300 || rect.width == 1206)
    }

    @Test func integerUsesWholeMultiples() {
        let rect = GameLayout.destination(sourceWidth: 288, sourceHeight: 224, displayAspectRatio: 0.75,
                                          rotation: 3, viewport: CGSize(width: 1206, height: 1300), mode: .integer)
        #expect(rect.size == CGSize(width: 224 * 4, height: 288 * 4))
        #expect(rect.minX == floor((1206 - 896) / 2))
    }

    @Test func integerFallsBackToFitWhenTooSmall() {
        let rect = GameLayout.destination(sourceWidth: 288, sourceHeight: 224, displayAspectRatio: 0.75,
                                          rotation: 3, viewport: CGSize(width: 200, height: 250), mode: .integer)
        #expect(rect.width <= 200 && rect.height <= 250 && rect.width > 150)
    }
}
