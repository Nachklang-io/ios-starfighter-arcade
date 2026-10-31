import Rendering
import SwiftUI
import UIKit

/// UIView backed by a CAMetalLayer. The renderer draws into it from the emulation thread;
/// this view only keeps the drawable size in sync with its bounds.
final class MetalLayerView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metalLayer: CAMetalLayer { layer as! CAMetalLayer }
    var onAttach: ((CAMetalLayer) -> Void)?
    var onDetach: ((CAMetalLayer) -> Void)?

    init(device: MTLDevice) {
        super.init(frame: .zero)
        metalLayer.device = device
        metalLayer.pixelFormat = GameRenderer.colorFormat
        metalLayer.framebufferOnly = true
        metalLayer.isOpaque = false
        backgroundColor = .clear
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .image
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = window?.screen.scale ?? traitCollection.displayScale
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = CGSize(width: bounds.width * scale, height: bounds.height * scale)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { onDetach?(metalLayer) } else { onAttach?(metalLayer) }
    }
}

struct MetalGameView: UIViewRepresentable {
    let controller: GameController
    let accessibilityLabel: String

    func makeUIView(context: Context) -> MetalLayerView {
        let view = MetalLayerView(device: controller.renderer.device)
        view.accessibilityLabel = accessibilityLabel
        view.onAttach = { [weak controller] layer in controller?.attach(layer) }
        view.onDetach = { [weak controller] layer in controller?.detach(layer) }
        return view
    }

    func updateUIView(_ view: MetalLayerView, context: Context) {
        view.accessibilityLabel = accessibilityLabel
    }

    static func dismantleUIView(_ view: MetalLayerView, coordinator: ()) {
        view.onDetach?(view.metalLayer)
    }
}
