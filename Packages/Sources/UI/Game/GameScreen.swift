import Emulator
import Games
import Input
import SwiftUI

/// In-game screen. Portrait: picture on top, slim function bar, controls below.
/// Landscape: picture full height in the centre, steering and fire on either side.
/// Left-handed mode mirrors steering and fire in both orientations.
public struct GameScreen: View {
    let controller: GameController
    let settings: SettingsStore
    let gamepad: GameControllerService
    let onExit: () -> Void

    @State private var haptics = Haptics()
    @State private var showSettings = false

    public init(controller: GameController, settings: SettingsStore, gamepad: GameControllerService, onExit: @escaping () -> Void) {
        self.controller = controller
        self.settings = settings
        self.gamepad = gamepad
        self.onExit = onExit
    }

    private var game: GameDescriptor? { controller.game }
    private var theme: GameTheme { GameTheme.of(game?.id ?? .galaga) }
    private var showsTouchControls: Bool { !gamepad.isConnected }

    public var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            ZStack {
                Palette.background.ignoresSafeArea()
                if landscape { landscapeLayout(geo.size) } else { portraitLayout(geo.size) }
                if controller.phase == .paused {
                    PauseOverlay(controller: controller, theme: theme, onSettings: { showSettings = true }, onExit: exit)
                        .transition(.opacity)
                }
            }
        }
        .animation(.easeOut(duration: 0.15), value: controller.phase == .paused)
        .sheet(isPresented: $showSettings) {
            SettingsView(settings: settings)
        }
        .onAppear(perform: applySettings)
        .onChange(of: settings.autofire) { applySettings() }
        .onChange(of: settings.crt) { applySettings() }
        .onChange(of: settings.scaling) { applySettings() }
        .onChange(of: settings.volume) { applySettings() }
        .onChange(of: settings.haptics) { applySettings() }
        .onAppear { gamepad.onMenu = { [controller] in controller.togglePause() } }
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
    }

    private func applySettings() {
        haptics.enabled = settings.haptics
        controller.applySettings(settings)
    }

    private func exit() {
        controller.stop()
        onExit()
    }

    // MARK: Portrait

    private func portraitLayout(_ size: CGSize) -> some View {
        let barHeight: CGFloat = 52
        let minControls = min(max(size.height * 0.3, 210), 300) * settings.controlSize
        let controlsHeight = showsTouchControls ? minControls : 0
        let pictureHeight = min(size.width / 0.75, size.height - barHeight - controlsHeight)
        return VStack(spacing: 0) {
            picture
                .frame(height: pictureHeight)
            FunctionBar(controller: controller, haptics: haptics, theme: theme, layout: .horizontal)
                .frame(height: barHeight)
            if showsTouchControls {
                controlsRow
                    .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    private var controlsRow: some View {
        HStack(spacing: 0) {
            if settings.leftHanded { fireZone(mirrored: true); steeringZone } else { steeringZone; fireZone(mirrored: false) }
        }
    }

    // MARK: Landscape

    private func landscapeLayout(_ size: CGSize) -> some View {
        HStack(spacing: 0) {
            sidePanel(isLeft: true)
            picture
                .frame(width: min(size.height * 0.75, size.width * 0.6))
            sidePanel(isLeft: false)
        }
    }

    private func sidePanel(isLeft: Bool) -> some View {
        VStack(spacing: 0) {
            FunctionBar(controller: controller, haptics: haptics, theme: theme, layout: isLeft ? .leftPanel : .rightPanel)
                .frame(height: 64)
            if showsTouchControls {
                // Left panel steers unless left-handed mode swaps the roles.
                if isLeft != settings.leftHanded { steeringZone } else { fireZone(mirrored: isLeft) }
            } else {
                Spacer()
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Pieces

    private var picture: some View {
        MetalGameView(controller: controller, accessibilityLabel: game?.title ?? "")
            .overlay {
                if case .failed(let message) = controller.phase {
                    Text(message).font(.footnote).foregroundStyle(.red).padding()
                }
            }
    }

    private var steeringZone: some View {
        SteeringPad(input: controller.input, haptics: haptics, stickMode: game?.stick ?? .horizontal,
                    style: settings.stickStyle, scale: settings.controlSize, tint: theme.primary)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func fireZone(mirrored: Bool) -> some View {
        FireButtons(input: controller.input, haptics: haptics,
                    buttons: game.map { FireButtonsView.Button.set(for: $0, showAll: settings.showAllButtons) } ?? [],
                    scale: settings.controlSize, mirrored: mirrored, tint: theme.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
