import SwiftUI
import Metal
import MetalKit
import QuartzCore

struct MetalViewport: NSViewRepresentable {
    @ObservedObject var model: AppModel

    func makeCoordinator() -> Coordinator {
        Coordinator(model: model)
    }

    func makeNSView(context: Context) -> MTKView {
        let view = MTKView()
        let renderer = context.coordinator.renderer
        view.device = renderer?.device ?? MTLCreateSystemDefaultDevice()
        view.delegate = renderer
        view.framebufferOnly = true
        view.colorPixelFormat = .bgra8Unorm
        view.preferredFramesPerSecond = 60
        view.isPaused = renderer == nil
        view.enableSetNeedsDisplay = renderer == nil
        view.clearColor = MTLClearColor(red: 0.02, green: 0.02, blue: 0.04, alpha: 1)
        view.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        if let layer = view.layer as? CAMetalLayer {
            layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
            layer.wantsExtendedDynamicRangeContent = false
            layer.pixelFormat = .bgra8Unorm
        }
        context.coordinator.renderer?.onFrame = { [weak model] fps in
            DispatchQueue.main.async {
                model?.fps = fps
            }
        }
        context.coordinator.renderer?.onSceneChanged = { [weak model] scene in
            let apply: () -> Void = {
                model?.preset.scene.scene = scene
            }
            if Thread.isMainThread {
                apply()
            } else {
                DispatchQueue.main.async {
                    apply()
                }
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
