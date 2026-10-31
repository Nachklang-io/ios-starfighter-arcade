import Games
import SwiftUI
import UI

@main
struct StarfighterArcadeApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            Group {
                if let controller = model.gameController, controller.game != nil {
                    GameDebugScreen(controller: controller)
                } else {
                    DiagnosticsView(model: model)
                }
            }
            .preferredColorScheme(.dark)
            .task { model.launch() }
        }
    }
}
