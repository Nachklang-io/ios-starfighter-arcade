import Audio
import Emulator
import QuartzCore
import Rendering

/// Routes the session's video to the Metal renderer and its audio to the ring buffer.
/// All methods run on the emulation thread.
final class GameOutput: EmulationOutput, @unchecked Sendable {
    let renderer: GameRenderer
    let audio: AudioOutput
    /// Set from the main thread when the view appears/disappears; read on the emulation thread.
    private let layerBox = LayerBox()

    init(renderer: GameRenderer, audio: AudioOutput) {
        self.renderer = renderer
        self.audio = audio
    }

    func attach(_ layer: CAMetalLayer) { layerBox.set(layer) }

    /// Only clears the target if `layer` is still the current one: when SwiftUI rebuilds the
    /// view (e.g. rotation), the old view is torn down after the new one has attached.
    func detach(_ layer: CAMetalLayer) { layerBox.clear(ifCurrent: layer) }

    func upload(_ frame: VideoFrame) {
        renderer.upload(frame)
    }

    func present(rotation: Int, displayAspectRatio: Double) {
        guard let layer = layerBox.get() else { return }
        renderer.draw(to: layer, rotation: rotation, displayAspectRatio: displayAspectRatio)
    }

    func playAudio(_ samples: UnsafePointer<Int16>, frames: Int) {
        audio.write(samples, frames: frames)
    }
}

/// CAMetalLayer.nextDrawable() may be called from any thread; only the reference itself
/// needs synchronising.
private final class LayerBox: @unchecked Sendable {
    private let lock = NSLock()
    private var layer: CAMetalLayer?

    func set(_ layer: CAMetalLayer?) { lock.withLock { self.layer = layer } }
    func clear(ifCurrent layer: CAMetalLayer) { lock.withLock { if self.layer === layer { self.layer = nil } } }
    func get() -> CAMetalLayer? { lock.withLock { layer } }
}
