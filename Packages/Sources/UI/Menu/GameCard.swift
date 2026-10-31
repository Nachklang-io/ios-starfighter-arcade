import Games
import SwiftUI

/// One game in the carousel. Pure SwiftUI vector art in the game's own neon palette;
/// no arcade artwork. A game whose ROMs are missing or wrong shows what is wrong
/// instead of a play button.
struct GameCard: View {
    let game: GameDescriptor
    let status: RomStatus?
    /// Installed ROM sets; a picker appears when there is more than one.
    let variants: [GameVariant]
    let selectedVariant: String?
    let onSelectVariant: (GameVariant) -> Void
    let hiscore: String?
    let isLastPlayed: Bool
    let namespace: Namespace.ID
    let onPlay: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var theme: GameTheme { GameTheme.of(game.id) }
    private var playable: Bool { status?.isPlayable == true }

    var body: some View {
        // At accessibility text sizes the content outgrows the card: scroll instead of clipping PLAY.
        GeometryReader { proxy in
            ScrollView(.vertical) {
                content
                    .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .background(background)
        .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(theme.primary.opacity(0.55), lineWidth: 1.5))
        .clipShape(RoundedRectangle(cornerRadius: 28))
        .shadow(color: theme.glow.opacity(0.35), radius: 24)
        .accessibilityElement(children: .contain)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 14) {
            emblem
                .frame(maxWidth: .infinity)
                .frame(height: 150)
                .matchedGeometryEffect(id: "emblem-\(game.id.rawValue)", in: namespace)

            VStack(alignment: .leading, spacing: 4) {
                Text(game.title)
                    .font(.system(.title, design: .monospaced, weight: .black))
                    .foregroundStyle(theme.primary)
                    .shadow(color: theme.glow.opacity(0.8), radius: 10)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                Text(verbatim: "\(game.year)")
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Text(info, bundle: .module)
                .font(.callout)
                .foregroundStyle(.white.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)

            if variants.count > 1 {
                Picker(selection: Binding(
                    get: { selectedVariant ?? variants[0].shortname },
                    set: { id in variants.first { $0.shortname == id }.map(onSelectVariant) }
                )) {
                    ForEach(variants) { Text($0.label).tag($0.shortname) }
                } label: { Text("ROM set", bundle: .module) }
                .pickerStyle(.segmented)
            }

            Spacer(minLength: 0)

            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout())
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text("HI-SCORE", bundle: .module)
                        .font(.system(.caption2, design: .monospaced, weight: .bold))
                        .foregroundStyle(theme.secondary)
                    Text(hiscore ?? "–")
                        .font(.system(.title3, design: .monospaced, weight: .bold))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                }
                Spacer()
                if isLastPlayed {
                    Label { Text("Last played", bundle: .module) } icon: { Image(systemName: "clock.arrow.circlepath") }
                        .font(.caption)
                        .foregroundStyle(theme.primary)
                        .labelStyle(.titleAndIcon)
                }
            }

            action
        }
        .padding(20)
    }

    private var background: some View {
        RoundedRectangle(cornerRadius: 28)
            .fill(LinearGradient(colors: [Palette.panel, Palette.background, theme.glow.opacity(0.18)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    @ViewBuilder private var action: some View {
        if playable {
            Button(action: onPlay) {
                Label { Text("PLAY", bundle: .module) } icon: { Image(systemName: "play.fill") }
                    .font(.system(.headline, design: .monospaced, weight: .black))
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.borderedProminent)
            .tint(theme.primary)
            .foregroundStyle(.black)
            .accessibilityLabel(Text("Play \(game.title)", bundle: .module))
            .accessibilityIdentifier("play-\(game.id.rawValue)")
        } else {
            Label { Text(problem) } icon: { Image(systemName: "exclamationmark.triangle.fill") }
                .font(.footnote)
                .foregroundStyle(.orange)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .accessibilityLabel(Text(problem))
        }
    }

    private var problem: String {
        switch status {
        case .missingFile?:
            String(localized: "ROM file \(game.zipFileName) is missing.", bundle: .module)
        case .unreadable?:
            String(localized: "\(game.zipFileName) is not a valid ZIP file.", bundle: .module)
        case .incomplete(let missing)?:
            String(localized: "\(game.zipFileName) does not match this version of the emulator (\(missing.count) files missing or different).", bundle: .module)
        default:
            String(localized: "Checking ROMs…", bundle: .module)
        }
    }

    private static func emblemPoints(_ id: GameID) -> Int {
        switch id {
        case .galaga: 4
        case .galaga3a: 5
        case .galaga88: 6
        case .arkanoid: 3
        case .arkanoid2: 7
        case .outrun: 8
        case .marble: 9
        }
    }

    private var info: LocalizedStringKey {
        switch game.id {
        case .galaga: "INFO_GALAGA"
        case .galaga3a: "INFO_GALAGA3"
        case .galaga88: "INFO_GALAGA88"
        case .arkanoid: "INFO_ARKANOID"
        case .arkanoid2: "INFO_ARKANOID2"
        case .outrun: "INFO_OUTRUN"
        case .marble: "INFO_MARBLE"
        }
    }

    /// Abstract emblem: a nested neon chevron fleet, drawn in code.
    private var emblem: some View {
        Canvas { context, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let id = game.id
            for ring in 0..<4 {
                let r = CGFloat(18 + ring * 20)
                var path = Path()
                let points = Self.emblemPoints(id)
                for i in 0..<points {
                    let a = Double(i) / Double(points) * .pi * 2 - .pi / 2 + Double(ring) * 0.18
                    let p = CGPoint(x: c.x + CGFloat(cos(a)) * r * 1.5, y: c.y + CGFloat(sin(a)) * r * 0.9)
                    if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                path.closeSubpath()
                context.stroke(path, with: .color((ring % 2 == 0 ? theme.primary : theme.secondary).opacity(1 - Double(ring) * 0.18)),
                               lineWidth: 2.5)
            }
            context.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(.white))
        }
        .shadow(color: theme.glow, radius: 8)
        .accessibilityHidden(true)
    }
}
