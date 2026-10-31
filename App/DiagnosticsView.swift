import Emulator
import Games
import SwiftUI

/// Milestone 1 placeholder: proves the core is linked and the ROM sets validate.
struct DiagnosticsView: View {
    let model: AppModel
    private let core = CoreInfo.current

    var body: some View {
        List {
            Section("Core") {
                LabeledContent("Name", value: core.name)
                LabeledContent("Version", value: core.version)
                LabeledContent("libretro API", value: "\(core.apiVersion)")
                LabeledContent("Extensions", value: core.validExtensions.joined(separator: ", "))
            }
            Section("ROMs") {
                ForEach(GameCatalog.all) { game in
                    Button { model.play(game.id) } label: {
                        LabeledContent(game.title, value: label(for: model.statuses[game.id]))
                    }
                    .disabled(model.statuses[game.id]?.isPlayable != true)
                }
                if let error = model.setupError {
                    Text(error).foregroundStyle(.red)
                }
            }
        }
    }

    private func label(for status: RomStatus?) -> String {
        switch status {
        case nil: "…"
        case .ready: "OK"
        case .missingFile: "missing"
        case .unreadable: "unreadable"
        case .incomplete(let missing): "\(missing.count) ROMs missing"
        }
    }
}
