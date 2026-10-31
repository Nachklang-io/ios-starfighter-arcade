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
    private var scheme: ControlScheme { game?.controls ?? .stickAndFire }
    /// Width / height of the picture; portrait arcade games are 3:4, OutRun and Marble Madness 4:3.
    private var aspect: Double { game?.displayAspect ?? 0.75 }
    /// A game controller drives the stick-and-fire and driving games; a dial or trackball cannot be
    /// played with one, so those keep their touch surface.
    private var showsTouchControls: Bool { !gamepad.isConnected || scheme == .paddle || scheme == .trackball }
    private var tiltActive: Bool { scheme == .driving && (settings.tiltSteering || settings.tiltPedals) }

    public var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            ZStack {
                Palette.background.ignoresSafeArea()
                if settings.overlayControls {
                    // A tablet has no notch: let the picture use the whole screen, safe area included.
                    let insets = geo.safeAreaInsets
                    let full = CGSize(width: geo.size.width + insets.leading + insets.trailing,
                                      height: geo.size.height + insets.top + insets.bottom)
                    if min(full.width, full.height) >= 600 {
                        overlayLayout(full)
                            .frame(width: full.width, height: full.height)
                            .ignoresSafeArea()
                    } else {
                        overlayLayout(geo.size)
                    }
                } else if landscape {
                    landscapeLayout(geo.size)
                } else {
                    portraitLayout(geo.size)
                }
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
        .onChange(of: settings.tiltSteering) { applySettings() }
        .onChange(of: settings.tiltPedals) { applySettings() }
        .onChange(of: settings.tiltSensitivity) { applySettings() }
        .onAppear {
            gamepad.onMenu = { [controller] in controller.togglePause() }
            gamepad.drivingAnalog = scheme == .driving
        }
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
    }

    private func applySettings() {
        haptics.enabled = settings.haptics
        controller.applySettings(settings)
    }

    private func exit() {
        gamepad.drivingAnalog = false
        controller.stop()
        onExit()
    }

    private var recenterAction: (() -> Void)? {
        tiltActive ? { [controller] in controller.recenterTilt() } : nil
    }

    // MARK: Overlay

    /// The picture is as large as its aspect ratio allows on the whole screen; function bar and
    /// controls float over it. On a phone in portrait the controls land in the free area below
    /// a 3:4 picture, on a tablet they cover the picture's edges.
    private func overlayLayout(_ size: CGSize) -> some View {
        let landscape = size.width > size.height
        let pictureWidth = min(size.width, size.height * aspect)
        let pictureHeight = pictureWidth / aspect
        let controlsHeight: CGFloat = (scheme == .driving ? 240 : 190) * settings.controlSize
        let leftover = size.height - pictureHeight
        // Free room below the picture (a phone in portrait) takes the function bar and the controls;
        // otherwise the picture is centred and the bar floats over its top edge.
        let freeBelow = !landscape && leftover >= controlsHeight + 52
        let top = freeBelow ? 0 : leftover / 2
        let bar = FunctionBar(controller: controller, haptics: haptics, theme: theme, layout: .horizontal, onRecenter: recenterAction)
            .frame(height: 52)
        return ZStack {
            picture(width: pictureWidth)
                .frame(width: pictureWidth, height: pictureHeight)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, top)
            VStack(spacing: 0) {
                if !freeBelow { bar }
                Spacer(minLength: 0)
                if freeBelow { bar }
                if showsTouchControls && scheme != .trackball {
                    // Trackball games are played on the picture itself, so they need no extra surface.
                    controlsRow(pictureWidth: pictureWidth)
                        .frame(height: controlsHeight)
                }
            }
            .opacity(freeBelow ? 1 : 0.75)
        }
    }

    // MARK: Portrait

    private func portraitLayout(_ size: CGSize) -> some View {
        let barHeight: CGFloat = 52
        // Large windows (iPad) keep the touch zone compact so the picture gets the rest of the height.
        let large = size.width >= 600
        let compactControls: CGFloat = scheme == .driving ? 240 : 190
        let minControls = (large ? compactControls : min(max(size.height * 0.3, 210), 300)) * settings.controlSize
        let controlsHeight = showsTouchControls ? minControls : 0
        let pictureHeight = min(size.width / aspect, size.height - barHeight - controlsHeight)
        let pictureWidth = min(size.width, pictureHeight * aspect)
        return VStack(spacing: 0) {
            picture(width: pictureWidth)
                .frame(height: pictureHeight)
            FunctionBar(controller: controller, haptics: haptics, theme: theme, layout: .horizontal, onRecenter: recenterAction)
                .frame(height: barHeight)
            if showsTouchControls {
                controlsRow(pictureWidth: pictureWidth)
                    .frame(maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
            }
        }
    }

    @ViewBuilder private func controlsRow(pictureWidth: CGFloat) -> some View {
        if scheme == .trackball {
            pointerZone(pictureWidth: pictureWidth)
        } else if scheme == .paddle {
            // The paddle zone gets most of the width: a short sweep should cover the playfield.
            GeometryReader { geo in
                HStack(spacing: 0) {
                    if settings.leftHanded {
                        fireZone(mirrored: true).frame(width: geo.size.width * 0.3)
                        steeringZone(pictureWidth: pictureWidth)
                    } else {
                        steeringZone(pictureWidth: pictureWidth)
                        fireZone(mirrored: false).frame(width: geo.size.width * 0.3)
                    }
                }
            }
        } else {
            HStack(spacing: 0) {
                if settings.leftHanded {
                    fireZone(mirrored: true); steeringZone(pictureWidth: pictureWidth)
                } else {
                    steeringZone(pictureWidth: pictureWidth); fireZone(mirrored: false)
                }
            }
        }
    }

    // MARK: Landscape

    private func landscapeLayout(_ size: CGSize) -> some View {
        // The side panels need ~210 pt each (the OutRun button cluster is the widest); wide pictures
        // (4:3 games on an iPad) may use the rest. Never less than before: iPhones keep 60 %.
        let pictureWidth = min(size.height * aspect, max(size.width * 0.6, size.width - 420))
        return HStack(spacing: 0) {
            sidePanel(isLeft: true, pictureWidth: pictureWidth)
            picture(width: pictureWidth)
                .frame(width: pictureWidth)
            sidePanel(isLeft: false, pictureWidth: pictureWidth)
        }
    }

    private func sidePanel(isLeft: Bool, pictureWidth: CGFloat) -> some View {
        VStack(spacing: 0) {
            FunctionBar(controller: controller, haptics: haptics, theme: theme, layout: isLeft ? .leftPanel : .rightPanel,
                        onRecenter: isLeft ? recenterAction : nil)
                .frame(height: 64)
            if showsTouchControls {
                if scheme == .trackball {
                    pointerZone(pictureWidth: pictureWidth)
                } else if isLeft != settings.leftHanded {
                    // Left panel steers unless left-handed mode swaps the roles.
                    steeringZone(pictureWidth: pictureWidth)
                } else {
                    fireZone(mirrored: isLeft)
                }
            } else {
                Spacer()
            }
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: Pieces

    private func picture(width: CGFloat) -> some View {
        MetalGameView(controller: controller, accessibilityLabel: game?.title ?? "")
            .overlay {
                if case .failed(let message) = controller.phase {
                    Text(message).font(.footnote).foregroundStyle(.red).padding()
                }
            }
            .overlay {
                // Marble Madness: the finger rolls the ball directly on the picture.
                if scheme == .trackball, showsTouchControls, controller.phase != .paused, let game {
                    PointerPad(input: controller.input, haptics: haptics, axes: .both,
                               unitsPerPoint: unitsPerPoint(for: game, pictureWidth: width), sweepUnits: 0,
                               showsGuide: false, isometric: game.isometricPointer,
                               label: String(localized: "Trackball", bundle: .module), tint: theme.primary)
                }
            }
    }

    /// Core mouse units for one point of finger travel across a picture `pictureWidth` points wide,
    /// so that dragging over the picture moves the ball as far as the finger moved.
    private func unitsPerPoint(for game: GameDescriptor, pictureWidth: CGFloat) -> CGFloat {
        guard pictureWidth > 0 else { return 1 }
        return CGFloat(game.pointerUnitsPerPixel * game.nativePictureWidth * settings.pointerSensitivity) / pictureWidth
    }

    private func pointerZone(pictureWidth: CGFloat) -> some View {
        PointerPad(input: controller.input, haptics: haptics, axes: .both,
                   unitsPerPoint: game.map { unitsPerPoint(for: $0, pictureWidth: pictureWidth) }, sweepUnits: 0,
                   showsGuide: true, isometric: game?.isometricPointer ?? false,
                   label: String(localized: "Trackball pad", bundle: .module), tint: theme.primary)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder private func steeringZone(pictureWidth: CGFloat) -> some View {
        switch scheme {
        case .paddle:
            PointerPad(input: controller.input, haptics: haptics, axes: .horizontal, unitsPerPoint: nil,
                       sweepUnits: CGFloat((game?.paddleSweepUnits ?? 400) * settings.pointerSensitivity), showsGuide: true,
                       label: String(localized: "Paddle", bundle: .module), tint: theme.primary)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .driving where settings.tiltSteering:
            VStack(spacing: 8) {
                Image(systemName: "gyroscope").font(.largeTitle)
                Text("Tilt to steer", bundle: .module).font(.footnote)
            }
            .foregroundStyle(theme.primary.opacity(0.8))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .combine)
        default:
            SteeringPad(input: controller.input, haptics: haptics, stickMode: game?.stick ?? .horizontal,
                        style: settings.stickStyle, scale: settings.controlSize, tint: theme.primary)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func fireZone(mirrored: Bool) -> some View {
        FireButtons(input: controller.input, haptics: haptics,
                    buttons: game.map { FireButtonsView.Button.set(for: $0, showAll: settings.showAllButtons, tiltPedals: settings.tiltPedals) } ?? [],
                    scale: settings.controlSize, mirrored: mirrored, tint: theme.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
