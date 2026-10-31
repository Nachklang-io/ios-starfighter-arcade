import SwiftUI

struct PauseOverlay: View {
    let controller: GameController
    let theme: GameTheme
    let onSettings: () -> Void
    let onExit: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.7).ignoresSafeArea()
            ScrollView {
                panel
            }
            .defaultScrollAnchor(.center)
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .frame(maxWidth: 340 + 56)
        }
        .accessibilityAddTraits(.isModal)
    }

    private var panel: some View {
        VStack(spacing: 14) {
            Text("PAUSED", bundle: .module)
                .font(.system(.title, design: .monospaced, weight: .black))
                .foregroundStyle(theme.primary)
                .shadow(color: theme.glow, radius: 12)
            if let reason = reasonText {
                Text(reason).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            item("Resume", "play.fill", prominent: true, id: "resumeButton") { controller.resume() }
            item("Restart", "arrow.counterclockwise") {
                controller.restart()
                controller.resume()
            }
            item("Settings", "slider.horizontal.3", action: onSettings)
            item("Back to menu", "square.grid.2x2", action: onExit)
        }
        .padding(28)
        .frame(maxWidth: 340)
        .background(Palette.panel.opacity(0.95), in: .rect(cornerRadius: 24))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(theme.primary.opacity(0.5)))
        .padding()
    }

    private var reasonText: String? {
        switch controller.systemPauseReason {
        case .interrupted?: String(localized: "Paused because of an interruption (call, alarm).", bundle: .module)
        case .outputLost?: String(localized: "Paused because the headphones were disconnected.", bundle: .module)
        default: nil
        }
    }

    private func item(_ title: LocalizedStringKey, _ icon: String, prominent: Bool = false, id: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label { Text(title, bundle: .module) } icon: { Image(systemName: icon) }
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 48)
        }
        .buttonStyle(.borderedProminent)
        .tint(prominent ? theme.primary : Color.white.opacity(0.14))
        .foregroundStyle(prominent ? Color.black : Color.white)
        .accessibilityIdentifier(id ?? "")
    }
}
