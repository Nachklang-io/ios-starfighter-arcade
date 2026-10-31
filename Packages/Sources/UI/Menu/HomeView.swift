import Games
import SwiftUI

/// Main menu: animated sky behind a horizontally paging card carousel.
public struct HomeView: View {
    let statuses: [GameID: RomStatus]
    let hiscores: [GameID: String]
    let lastPlayed: GameID?
    let uiSounds: Bool
    let variants: [GameID: [GameVariant]]
    let selectedVariants: [GameID: String]
    let onSelectVariant: (GameID, GameVariant) -> Void
    let onPlay: (GameID) -> Void
    let onSettings: () -> Void

    @Namespace private var namespace
    @State private var scrollOffset: CGFloat = 0
    @State private var selection: GameID?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(statuses: [GameID: RomStatus], hiscores: [GameID: String], lastPlayed: GameID?, uiSounds: Bool,
                variants: [GameID: [GameVariant]], selectedVariants: [GameID: String],
                onSelectVariant: @escaping (GameID, GameVariant) -> Void,
                onPlay: @escaping (GameID) -> Void, onSettings: @escaping () -> Void) {
        self.statuses = statuses
        self.hiscores = hiscores
        self.lastPlayed = lastPlayed
        self.uiSounds = uiSounds
        self.variants = variants
        self.selectedVariants = selectedVariants
        self.onSelectVariant = onSelectVariant
        self.onPlay = onPlay
        self.onSettings = onSettings
    }

    public var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > 700
            let reduce = reduceMotion
            // Phones: one big card with the next one peeking. iPad/landscape: several cards.
            let cardWidth = wide ? min(380, (geo.size.width - 120) / 3) : geo.size.width * 0.82
            ZStack {
                Palette.background.ignoresSafeArea()
                StarfieldView(parallax: scrollOffset).ignoresSafeArea()
                VStack(spacing: 0) {
                    header
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 18) {
                            ForEach(GameCatalog.all) { game in
                                GameCard(game: game, status: statuses[game.id], variants: variants[game.id] ?? [],
                                         selectedVariant: selectedVariants[game.id], onSelectVariant: { onSelectVariant(game.id, $0) },
                                         hiscore: hiscores[game.id],
                                         isLastPlayed: lastPlayed == game.id, namespace: namespace) {
                                    UISounds.shared.play(.confirm, enabled: uiSounds)
                                    onPlay(game.id)
                                }
                                .frame(width: cardWidth)
                                .frame(maxHeight: min(geo.size.height * 0.72, 560))
                                .id(game.id)
                                .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                                    content.scaleEffect(phase.isIdentity || reduce ? 1 : 0.92).opacity(phase.isIdentity ? 1 : 0.7)
                                }
                            }
                        }
                        .scrollTargetLayout()
                        .padding(.horizontal, (geo.size.width - cardWidth) / 2)
                        .padding(.vertical, 24)
                    }
                    .scrollTargetBehavior(.viewAligned)
                    .scrollPosition(id: $selection)
                    .scrollIndicators(.hidden)
                    .trackingHorizontalOffset($scrollOffset)
                    .frame(maxHeight: .infinity)
                    pageDots
                        .padding(.bottom, 12)
                }
            }
        }
        .onChange(of: selection) { old, _ in
            if old != nil { UISounds.shared.play(.select, enabled: uiSounds) }
        }
        .onAppear { selection = lastPlayed ?? GameCatalog.all.first?.id }
        .statusBarHidden()
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("STARFIGHTER", bundle: .module)
                    .font(.system(.title2, design: .monospaced, weight: .black))
                    .foregroundStyle(LinearGradient(colors: [.cyan, .pink], startPoint: .leading, endPoint: .trailing))
                    .shadow(color: .cyan.opacity(0.6), radius: 10)
                Text("A R C A D E", bundle: .module)
                    .font(.system(.caption, design: .monospaced, weight: .bold))
                    .foregroundStyle(.secondary)
                    .tracking(6)
            }
            Spacer()
            Button {
                UISounds.shared.play(.select, enabled: uiSounds)
                onSettings()
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.title3)
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.1), in: .circle)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            .accessibilityLabel(Text("Settings", bundle: .module))
            .accessibilityIdentifier("settingsButton")
        }
        .padding(.horizontal, 24)
        .padding(.top, 12)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var pageDots: some View {
        HStack(spacing: 8) {
            ForEach(GameCatalog.all) { game in
                Capsule()
                    .fill(selection == game.id ? GameTheme.of(game.id).primary : Color.white.opacity(0.25))
                    .frame(width: selection == game.id ? 22 : 8, height: 8)
                    .animation(.easeOut(duration: 0.2), value: selection)
            }
        }
        .accessibilityHidden(true)
    }
}


private extension View {
    /// Feeds the horizontal scroll offset to the starfield's parallax. iOS 18+ only
    /// (`onScrollGeometryChange`); on iOS 17 the sky simply does not shift.
    @ViewBuilder func trackingHorizontalOffset(_ offset: Binding<CGFloat>) -> some View {
        if #available(iOS 18.0, *) {
            onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, new in
                offset.wrappedValue = new
            }
        } else {
            self
        }
    }
}
