import SwiftUI

/// Three-layer parallax starfield drawn with Canvas. Stars are generated once from a
/// seeded generator, so the sky is identical on every launch. With Reduce Motion the
/// sky stays still.
struct StarfieldView: View {
    /// Horizontal offset of the content in front (carousel scroll), in points; shifts the layers by different factors.
    var parallax: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Star {
        let x: Double, y: Double, size: Double, phase: Double, hue: Double
    }

    private static let layers: [(stars: [Star], speed: Double, drift: Double)] = {
        var rng = SeededGenerator(seed: 0x57A2F1E1D)
        func make(_ count: Int, _ size: ClosedRange<Double>) -> [Star] {
            (0..<count).map { _ in
                Star(x: .random(in: 0...1, using: &rng), y: .random(in: 0...1, using: &rng),
                     size: .random(in: size, using: &rng), phase: .random(in: 0...6.28, using: &rng),
                     hue: .random(in: 0.5...0.9, using: &rng))
            }
        }
        return [(make(70, 0.8...1.4), 0.04, 6), (make(40, 1.2...2.0), 0.10, 14), (make(18, 1.8...2.8), 0.22, 30)]
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
                for layer in Self.layers {
                    for star in layer.stars {
                        let drift = (t * layer.drift).truncatingRemainder(dividingBy: size.height)
                        var y = star.y * size.height + drift
                        y = y.truncatingRemainder(dividingBy: size.height)
                        var x = star.x * size.width - Double(parallax) * layer.speed
                        x = x.truncatingRemainder(dividingBy: size.width)
                        if x < 0 { x += size.width }
                        let twinkle = reduceMotion ? 0.8 : 0.55 + 0.45 * sin(t * 1.6 + star.phase)
                        let rect = CGRect(x: x, y: y, width: star.size, height: star.size)
                        context.fill(Path(ellipseIn: rect),
                                     with: .color(Color(hue: star.hue, saturation: 0.35, brightness: 1).opacity(twinkle)))
                    }
                }
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

/// Small deterministic PRNG (SplitMix64) so the starfield never changes between launches.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
