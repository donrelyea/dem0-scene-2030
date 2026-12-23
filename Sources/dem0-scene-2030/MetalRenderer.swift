import Foundation
import Metal
import MetalKit
import CoreVideo
import simd
import Dem0Core

final class MetalRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice
    private let queue: MTLCommandQueue
    private var scenePipeline: MTLRenderPipelineState!
    private var feedbackPipeline: MTLRenderPipelineState!
    private var postPipeline: MTLRenderPipelineState!
    private var sceneTexture: MTLTexture?
    private var ping: MTLTexture?
    private var pong: MTLTexture?
    private var usePingAsPrev = true
    private var textureSize: CGSize = .zero

    var preset: VisualizerPreset = .default
    var audio: BandLevels = .zero
    var time: Float = 0
    var onFrame: ((Double) -> Void)?

    private var lastTimestamp: CFTimeInterval = CACurrentMediaTime()
    private var fpsAccum: Double = 0
    private var fpsFrames: Int = 0
    private(set) var fps: Double = 0

    init?(device: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        guard let device, let queue = device.makeCommandQueue() else { return nil }
        self.device = device
        self.queue = queue
        super.init()
        do {
            try buildPipelines()
        } catch {
            NSLog("Metal pipeline error: \(error)")
            return nil
        }
    }

    private func buildPipelines() throws {
        let library = try ShaderLoader.makeLibrary(device: device)
        guard
            let vertex = library.makeFunction(name: "fullscreenVertex"),
            let sceneFn = library.makeFunction(name: "sceneFragment"),
            let feedbackFn = library.makeFunction(name: "feedbackFragment"),
            let postFn = library.makeFunction(name: "postFragment")
        else {
            throw NSError(domain: "dem0", code: 2, userInfo: [NSLocalizedDescriptionKey: "Missing Metal functions"])
        }

        func pipeline(fragment: MTLFunction, pixelFormat: MTLPixelFormat) throws -> MTLRenderPipelineState {
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = vertex
            desc.fragmentFunction = fragment
            desc.colorAttachments[0].pixelFormat = pixelFormat
            return try device.makeRenderPipelineState(descriptor: desc)
        }

        scenePipeline = try pipeline(fragment: sceneFn, pixelFormat: .rgba16Float)
        feedbackPipeline = try pipeline(fragment: feedbackFn, pixelFormat: .rgba16Float)
        postPipeline = try pipeline(fragment: postFn, pixelFormat: .bgra8Unorm)
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        rebuildTextures(size: size)
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = now - lastTimestamp
        lastTimestamp = now
        fpsAccum += dt
        fpsFrames += 1
        if fpsAccum >= 0.4 {
            fps = Double(fpsFrames) / fpsAccum
            fpsAccum = 0
            fpsFrames = 0
            onFrame?(fps)
        }

        let size = view.drawableSize
        if sceneTexture == nil || textureSize != size {
            rebuildTextures(size: size)
        }
        guard
            let drawable = view.currentDrawable,
            let sceneTexture,
            let ping,
            let pong,
            let cmd = queue.makeCommandBuffer()
        else { return }

        encodeFrame(
            commandBuffer: cmd,
            sceneTexture: sceneTexture,
            ping: ping,
            pong: pong,
            destination: drawable.texture,
            size: size,
            time: time
        )
        cmd.present(drawable)
        cmd.commit()
        usePingAsPrev.toggle()
    }

    func renderOffscreen(
        width: Int,
        height: Int,
        time: Float,
        preset: VisualizerPreset,
        audio: BandLevels,
        into pixelBuffer: CVPixelBuffer
    ) {
        self.preset = preset
        self.audio = audio
        self.time = time
        let size = CGSize(width: width, height: height)
        rebuildTextures(size: size)
        guard
            let sceneTexture,
            let ping,
            let pong,
            let cmd = queue.makeCommandBuffer()
        else { return }

        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .managed
        guard let dest = device.makeTexture(descriptor: desc) else { return }

        encodeFrame(
            commandBuffer: cmd,
            sceneTexture: sceneTexture,
            ping: ping,
            pong: pong,
            destination: dest,
            size: size,
            time: time
        )
        if dest.storageMode == .managed, let blit = cmd.makeBlitCommandEncoder() {
            blit.synchronize(resource: dest)
            blit.endEncoding()
        }
        cmd.commit()
        cmd.waitUntilCompleted()
        usePingAsPrev.toggle()

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        dest.getBytes(
            base,
            bytesPerRow: bytesPerRow,
            from: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0
        )
    }

    private func encodeFrame(
        commandBuffer: MTLCommandBuffer,
        sceneTexture: MTLTexture,
        ping: MTLTexture,
        pong: MTLTexture,
        destination: MTLTexture,
        size: CGSize,
        time: Float
    ) {
        var sceneU = SceneUniforms.make(
            size: SIMD2(Float(size.width), Float(size.height)),
            time: time,
            preset: preset,
            audio: audio
        )
        var postU = PostUniforms.make(
            size: SIMD2(Float(size.width), Float(size.height)),
            time: time,
            preset: preset,
            audio: audio
        )

        let prev = usePingAsPrev ? ping : pong
        let next = usePingAsPrev ? pong : ping

        if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: pass(sceneTexture, clear: true)) {
            enc.setRenderPipelineState(scenePipeline)
            enc.setFragmentBytes(&sceneU, length: MemoryLayout<SceneUniforms>.stride, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }

        if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: pass(next, clear: false)) {
            enc.setRenderPipelineState(feedbackPipeline)
            enc.setFragmentBytes(&postU, length: MemoryLayout<PostUniforms>.stride, index: 0)
            enc.setFragmentTexture(sceneTexture, index: 0)
            enc.setFragmentTexture(prev, index: 1)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }

        if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: pass(destination, clear: true)) {
            enc.setRenderPipelineState(postPipeline)
            enc.setFragmentBytes(&postU, length: MemoryLayout<PostUniforms>.stride, index: 0)
            enc.setFragmentTexture(next, index: 0)
            enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            enc.endEncoding()
        }
    }

    private func pass(_ texture: MTLTexture, clear: Bool) -> MTLRenderPassDescriptor {
        let desc = MTLRenderPassDescriptor()
        desc.colorAttachments[0].texture = texture
        desc.colorAttachments[0].loadAction = clear ? .clear : .dontCare
        desc.colorAttachments[0].storeAction = .store
        desc.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        return desc
    }

    private func rebuildTextures(size: CGSize) {
        let w = max(Int(size.width), 1)
        let h = max(Int(size.height), 1)
        textureSize = CGSize(width: w, height: h)
        sceneTexture = makeHDR(width: w, height: h)
        ping = makeHDR(width: w, height: h)
        pong = makeHDR(width: w, height: h)
        usePingAsPrev = true
    }

    private func makeHDR(width: Int, height: Int) -> MTLTexture? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .private
        return device.makeTexture(descriptor: desc)
    }
}
