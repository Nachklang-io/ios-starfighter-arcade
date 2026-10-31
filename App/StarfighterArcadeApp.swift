import Games
import SwiftUI
import UI

@main
struct StarfighterArcadeApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSettings = false

    var body: some Scene {
        WindowGroup {
            Group {
                if let controller = model.gameController, let gamepad = model.gamepad, controller.game != nil {
                    GameScreen(controller: controller, settings: model.settings, gamepad: gamepad) {}
                } else {
                    HomeView(statuses: model.statuses, hiscores: model.hiscores, lastPlayed: model.settings.lastPlayed,
                             uiSounds: model.settings.uiSounds,
                             variants: model.variants, selectedVariants: model.selectedVariants,
                             onSelectVariant: { id, variant in model.settings.choose(variant, for: GameCatalog.descriptor(for: id)) },
                             onPlay: model.play, onSettings: { showSettings = true })
                }
            }
            .preferredColorScheme(.dark)
            .sheet(isPresented: $showSettings) { SettingsView(settings: model.settings) }
            .task { model.launch() }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background: model.gameController?.enterBackground()
                case .active: model.gameController?.enterForeground()
                default: break
                }
            }
        }
    }
}
