import CLibretroBridge

public enum PixelFormat: Sendable, Equatable {
    case xrgb1555
    case xrgb8888
    case rgb565

    init?(_ raw: retro_pixel_format) {
        switch raw {
        case RETRO_PIXEL_FORMAT_0RGB1555: self = .xrgb1555
        case RETRO_PIXEL_FORMAT_XRGB8888: self = .xrgb8888
        case RETRO_PIXEL_FORMAT_RGB565: self = .rgb565
        default: return nil
        }
    }

    public var bytesPerPixel: Int { self == .xrgb8888 ? 4 : 2 }
}

/// A frame as handed over by retro_video_refresh. `pixels` is borrowed.
public struct VideoFrame {
    public let pixels: UnsafeRawPointer
    public let width: Int
    public let height: Int
    public let pitch: Int
    public let format: PixelFormat

    public init(pixels: UnsafeRawPointer, width: Int, height: Int, pitch: Int, format: PixelFormat) {
        self.pixels = pixels
        self.width = width
        self.height = height
        self.pitch = pitch
        self.format = format
    }
}

public struct AVInfo: Sendable, Equatable {
    public struct Geometry: Sendable, Equatable {
        public var baseWidth: Int
        public var baseHeight: Int
        public var maxWidth: Int
        public var maxHeight: Int
        /// 0 means "use baseWidth / baseHeight" per libretro.h.
        public var aspectRatio: Double

        init(_ g: retro_game_geometry) {
            baseWidth = Int(g.base_width)
            baseHeight = Int(g.base_height)
            maxWidth = Int(g.max_width)
            maxHeight = Int(g.max_height)
            aspectRatio = Double(g.aspect_ratio)
        }

        public init(baseWidth: Int, baseHeight: Int, maxWidth: Int, maxHeight: Int, aspectRatio: Double) {
            self.baseWidth = baseWidth
            self.baseHeight = baseHeight
            self.maxWidth = maxWidth
            self.maxHeight = maxHeight
            self.aspectRatio = aspectRatio
        }

        public var effectiveAspectRatio: Double {
            aspectRatio > 0 ? aspectRatio : Double(baseWidth) / Double(max(baseHeight, 1))
        }

        /// Width / height of the picture as shown, after applying `rotation`.
        ///
        /// Cores differ in which orientation their geometry describes. mame2003-plus reports
        /// it already rotated (base 224x288, aspect 0.75) while delivering 288x224 frames with
        /// rotation 3. So: if the base size equals the frame size swapped, the aspect already
        /// describes the displayed picture; otherwise it describes the delivered frame and is
        /// inverted for quarter turns.
        public func displayAspectRatio(frameWidth: Int, frameHeight: Int, rotation: Int) -> Double {
            let aspect = effectiveAspectRatio
            guard rotation % 2 == 1 else { return aspect }
            let describesDisplay = baseWidth == frameHeight && baseHeight == frameWidth && frameWidth != frameHeight
            return describesDisplay ? aspect : 1 / aspect
        }
    }

    public var geometry: Geometry
    public var fps: Double
    public var sampleRate: Double

    init(_ av: retro_system_av_info) {
        geometry = Geometry(av.geometry)
        fps = av.timing.fps
        sampleRate = av.timing.sample_rate
    }

    public init(geometry: Geometry, fps: Double, sampleRate: Double) {
        self.geometry = geometry
        self.fps = fps
        self.sampleRate = sampleRate
    }

    public static let zero = AVInfo(
        geometry: Geometry(baseWidth: 0, baseHeight: 0, maxWidth: 0, maxHeight: 0, aspectRatio: 0),
        fps: 0, sampleRate: 0)
}

/// One entry of RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS.
public struct InputDescriptor: Sendable, Hashable {
    public let port: Int
    public let device: Int
    public let index: Int
    public let id: Int
    public let description: String

    static func list(from pointer: UnsafePointer<retro_input_descriptor>) -> [InputDescriptor] {
        var result: [InputDescriptor] = []
        var p = pointer
        while let text = p.pointee.description {
            result.append(InputDescriptor(
                port: Int(p.pointee.port), device: Int(p.pointee.device),
                index: Int(p.pointee.index), id: Int(p.pointee.id),
                description: String(cString: text)))
            p += 1
        }
        return result
    }
}
