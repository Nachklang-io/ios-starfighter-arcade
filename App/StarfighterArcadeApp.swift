import Games
import SwiftUI
import UI

@main
struct StarfighterArcadeApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            Group {
                if let controller = model.gameController, let gamepad = model.gamepad, controller.game != nil {
                    GameScreen(controller: controller, settings: model.settings, gamepad: gamepad) {}
                } else {
                    DiagnosticsView(model: model)
                }
            }
            .preferredColorScheme(.dark)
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
