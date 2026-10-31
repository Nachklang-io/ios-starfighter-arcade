import CoreGraphics

public enum ScalingMode: String, Sendable, CaseIterable, Codable {
    /// Largest size that keeps the game's display aspect (3:4 for these games), sharp bilinear.
    case fit
    /// Whole-number multiples of the source pixels (square pixels), nearest neighbour.
    case integer
}

/// Pure placement math, kept separate from Metal so it can be unit-tested.
public enum GameLayout {
    /// Size of the picture as shown after applying the rotation (quarter turns).
    public static func displayedSourceSize(width: Int, height: Int, rotation: Int) -> CGSize {
        rotation % 2 == 0 ? CGSize(width: width, height: height) : CGSize(width: height, height: width)
    }

    /// - Parameters:
    ///   - aspectRatio: width / height of the delivered frame as libretro reports it.
    ///   - viewport: drawable size in pixels.
    /// - Returns: destination rectangle in pixels (origin top-left), centred, never larger than the viewport.
    public static func destination(
        sourceWidth: Int, sourceHeight: Int, aspectRatio: Double, rotation: Int,
        viewport: CGSize, mode: ScalingMode
    ) -> CGRect {
        guard sourceWidth > 0, sourceHeight > 0, viewport.width > 0, viewport.height > 0 else { return .zero }
        let shown = displayedSourceSize(width: sourceWidth, height: sourceHeight, rotation: rotation)
        let aspect = rotation % 2 == 0 ? aspectRatio : 1 / aspectRatio

        var size: CGSize
        switch mode {
        case .integer:
            let factor = floor(min(viewport.width / shown.width, viewport.height / shown.height))
            if factor >= 1 {
                size = CGSize(width: shown.width * factor, height: shown.height * factor)
            } else {
                size = fit(aspect: shown.width / shown.height, in: viewport)
            }
        case .fit:
            size = fit(aspect: aspect, in: viewport)
        }
        size.width = floor(size.width)
        size.height = floor(size.height)
        return CGRect(
            x: floor((viewport.width - size.width) / 2),
            y: floor((viewport.height - size.height) / 2),
            width: size.width, height: size.height)
    }

    private static func fit(aspect: Double, in viewport: CGSize) -> CGSize {
        if viewport.width / viewport.height > aspect {
            CGSize(width: viewport.height * aspect, height: viewport.height)
        } else {
            CGSize(width: viewport.width, height: viewport.width / aspect)
        }
    }
}
