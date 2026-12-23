import SwiftUI
import MetalKit

struct MetalViewport: NSViewRepresentable {
    @ObservedObject var model: AppModel

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView()
        view.device = context.coordinator.renderer?.device
        view.delegate = context.coordinator.renderer
        view.framebufferOnly = true
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 60
        view.isPaused = false
        view.enableSetNeedsDisplay = false
        view.clearColor = MTLClearColor(red: 0.02, green: 0.02, blue: 0.04, alpha: 1)
        context.coordinator.renderer?.onFrame = { [weak model] fps in
            DispatchQueue.main.async {
                model?.fps = fps
            }
        }
        return view
    }

    func updateNSView(_ nsView: MTKView, context: Context) {
        context.coordinator.model = model
        context.coordinator.renderer?.preset = model.preset
        context.coordinator.renderer?.audio = model.audioLevels
        context.coordinator.renderer?.time = Float(model.visualTime)
    }

    final class Coordinator {
        var model: AppModel
        let renderer: MetalRenderer?

        init(model: AppModel) {
            self.model = model
            self.renderer = MetalRenderer()
        }
    }
}
