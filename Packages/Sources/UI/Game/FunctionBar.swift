import SwiftUI

/// Coin / 1P / 2P / Pause. Unobtrusive, but every target is at least 44 pt.
struct FunctionBar: View {
    enum Layout {
        /// Portrait: one row between picture and controls.
        case horizontal
        /// Landscape: Pause + Coin above the left controls, 1P + 2P above the right ones.
        case leftPanel, rightPanel
    }

    let controller: GameController
    let haptics: Haptics
    let theme: GameTheme
    let layout: Layout
    /// Set while tilt controls are active: shows a button that takes the current pose as neutral.
    var onRecenter: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            switch layout {
            case .horizontal:
                pause
                recenter
                Spacer(minLength: 0)
                coin
                start(1)
                start(2)
            case .leftPanel:
                pause
                coin
                recenter
            case .rightPanel:
                start(1)
                start(2)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Game controls must keep fitting next to the picture; the bar is not reading text.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder private var recenter: some View {
        if let onRecenter {
            BarButton(systemImage: "scope", title: nil, tint: theme.primary,
                      accessibility: String(localized: "Recenter tilt", bundle: .module), identifier: "recenterButton") {
                haptics.tap()
                onRecenter()
            }
        }
    }

    private var pause: some View {
        BarButton(systemImage: "pause.fill", title: nil, tint: .white,
                  accessibility: String(localized: "Pause", bundle: .module), identifier: "pauseButton") {
            haptics.tap()
            controller.togglePause()
        }
    }

    private var coin: some View {
        BarButton(systemImage: "centsign.circle", title: String(localized: "COIN", bundle: .module), tint: theme.primary,
                  accessibility: String(localized: "Insert coin", bundle: .module), identifier: "coinButton") {
            haptics.press()
            controller.insertCoin()
        }
    }

    private func start(_ player: Int) -> some View {
        BarButton(systemImage: nil, title: player == 1 ? "1P" : "2P", tint: theme.secondary,
                  accessibility: player == 1 ? String(localized: "Start one player", bundle: .module)
                                             : String(localized: "Start two players", bundle: .module),
                  identifier: "start\(player)Button") {
            haptics.press()
            controller.pressStart(player: player)
        }
    }
}

private struct BarButton: View {
    let systemImage: String?
    let title: String?
    let tint: Color
    let accessibility: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let systemImage { Image(systemName: systemImage) }
                if let title { Text(title).font(.system(.footnote, design: .monospaced, weight: .bold)) }
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .frame(minWidth: 44, minHeight: 44)
            .background(tint.opacity(0.12), in: .capsule)
            .overlay(Capsule().strokeBorder(tint.opacity(0.5), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibility)
        .accessibilityIdentifier(identifier)
    }
}
