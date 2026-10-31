import SwiftUI

@main
struct StarfighterArcadeApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            DiagnosticsView(model: model)
                .task { model.prepareRoms() }
        }
    }
}
