import Emulator
import SwiftUI

/// Milestone-2 test screen: game picture on top, plain test buttons below.
/// Replaced by the real control layout in milestone 4.
public struct GameDebugScreen: View {
    let controller: GameController

    public init(controller: GameController) {
        self.controller = controller
    }

    public var body: some View {
        VStack(spacing: 12) {
            MetalGameView(controller: controller, accessibilityLabel: controller.game?.title ?? "")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            statusLine
            HStack {
                Button("Coin") { controller.insertCoin() }
                Button("1P Start") { controller.pressStart(player: 1) }
                HoldButton(title: "Fire", buttons: .b, controller: controller)
            }
            .buttonStyle(.borderedProminent)
            HStack {
                HoldButton(title: "◀︎", buttons: .left, controller: controller)
                HoldButton(title: "▶︎", buttons: .right, controller: controller)
            }
        }
        .padding()
        .background(Color.black)
    }

    private var statusLine: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let stats = controller.audioStatistics
            Text(String(format: "%@  %.1f fps  audio %d/%d  underruns %llu",
                        String(describing: controller.phase), controller.measuredFPS,
                        stats.bufferedFrames, stats.capacityFrames, stats.underruns))
                .font(.caption.monospaced())
                .foregroundStyle(.green)
                .accessibilityIdentifier("debugStatus")
        }
    }
}

private struct HoldButton: View {
    let title: String
    let buttons: JoypadButtons
    let controller: GameController
    @State private var pressed = false

    var body: some View {
        Text(title)
            .frame(minWidth: 64, minHeight: 44)
            .background(pressed ? Color.orange : Color.gray.opacity(0.5), in: .rect(cornerRadius: 8))
            .foregroundStyle(.white)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !pressed else { return }
                    pressed = true
                    controller.input.update(from: .touch) { $0.formUnion(buttons) }
                }
                .onEnded { _ in
                    pressed = false
                    controller.input.update(from: .touch) { $0.subtract(buttons) }
                })
    }
}
