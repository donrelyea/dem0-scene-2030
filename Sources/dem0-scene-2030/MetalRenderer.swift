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
    private var needsFeedbackClear = true
    private var lastScene: SceneKind = .hilbertTorus
    private var offscreenDestTexture: MTLTexture?
    private var offscreenDestSize: CGSize = .zero
    private let motion = VisualMotionEngine()
    private var lastMotionTime: Float = 0
    private var motionPrimed = false

    var preset: VisualizerPreset = .default
    var audio: BandLevels = .zero
    var time: Float = 0
    var onFrame: ((Double) -> Void)?
    var onSceneChanged: ((SceneKind) -> Void)?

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
        rebuildTextures(size: internalRenderSize(for: size))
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

        let drawableSize = view.drawableSize
        let size = internalRenderSize(for: drawableSize)
        if sceneTexture == nil || textureSize != size {
            rebuildTextures(size: size)
        }
        stepMotion(dt: Float(dt), time: time)
        guard
            let drawable = view.currentDrawable,
            let sceneTexture,
            let ping,
            let pong,
            let cmd = queue.makeCommandBuffer()
        else { return }

        clearFeedbackIfNeeded(commandBuffer: cmd, ping: ping, pong: pong)
        encodeFrame(
            commandBuffer: cmd,
            sceneTexture: sceneTexture,
            ping: ping,
            pong: pong,
            destination: drawable.texture,
            sceneSize: size,
            outputSize: drawableSize,
            time: time
        )
        cmd.present(drawable)
        cmd.commit()
        usePingAsPrev.toggle()
    }

    /// Call once at the start of an export so feedback trails accumulate across frames.
    func beginOffscreenExport() {
        needsFeedbackClear = true
        motion.reset(preset: preset)
        lastMotionTime = 0
        motionPrimed = false
    }

    private func stepMotion(dt: Float, time: Float) {
        let step = motionPrimed ? max(dt, 1.0 / 240.0) : 1.0 / 60.0
        let applied = motion.step(dt: step, preset: preset, audio: audio)
        motionPrimed = true
        lastMotionTime = time
        if applied.scene.scene != preset.scene.scene {
            // Keep the renderer on the destination scene even if the host preset lags a frame.
            preset.scene.scene = applied.scene.scene
            onSceneChanged?(applied.scene.scene)
        }
        lastScene = applied.scene.scene
    }

    var sceneBlend: SceneBlendState { motion.blend }

    func renderOffscreen(
        width: Int,
        height: Int,
        time: Float,
        preset: VisualizerPreset,
        audio: BandLevels,
        into pixelBuffer: CVPixelBuffer
    ) {
        autoreleasepool {
            self.preset = preset
            self.audio = audio
            self.time = time
            let size = CGSize(width: width, height: height)
            if sceneTexture == nil || textureSize != size {
                rebuildTextures(size: size)
            }
            let dt = motionPrimed ? max(time - lastMotionTime, 1.0 / 240.0) : 1.0 / 60.0
            stepMotion(dt: dt, time: time)
            guard
                let sceneTexture,
                let ping,
                let pong,
                let cmd = queue.makeCommandBuffer(),
                let dest = cachedOffscreenDest(width: width, height: height)
            else { return }

            clearFeedbackIfNeeded(commandBuffer: cmd, ping: ping, pong: pong)
            encodeFrame(
                commandBuffer: cmd,
                sceneTexture: sceneTexture,
                ping: ping,
                pong: pong,
                destination: dest,
                sceneSize: size,
                outputSize: size,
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
    }

    private func cachedOffscreenDest(width: Int, height: Int) -> MTLTexture? {
        let size = CGSize(width: width, height: height)
        if let offscreenDestTexture, offscreenDestSize == size {
            return offscreenDestTexture
        }
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = device.hasUnifiedMemory ? .shared : .managed
        let texture = device.makeTexture(descriptor: desc)
        offscreenDestTexture = texture
        offscreenDestSize = size
        return texture
    }

    private func encodeFrame(
        commandBuffer: MTLCommandBuffer,
        sceneTexture: MTLTexture,
        ping: MTLTexture,
        pong: MTLTexture,
        destination: MTLTexture,
        sceneSize: CGSize,
        outputSize: CGSize,
        time: Float
    ) {
        var sceneU = SceneUniforms.make(
            size: SIMD2(Float(sceneSize.width), Float(sceneSize.height)),
            time: time,
            preset: motion.appliedPreset,
            audio: audio,
            phases: motion.phases,
            blend: motion.blend,
            drums: motion.drums,
            applyRoutes: false
        )
        var postU = PostUniforms.make(
            size: SIMD2(Float(outputSize.width), Float(outputSize.height)),
            time: time,
            preset: motion.appliedPreset,
            audio: audio,
            applyRoutes: false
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

    private func internalRenderSize(for drawable: CGSize) -> CGSize {
        let longest = max(drawable.width, drawable.height, 1)
        let scale = min(1.0, max(0.5, 1152.0 / longest))
        let width = max(Int((drawable.width * scale).rounded()), 1)
        let height = max(Int((drawable.height * scale).rounded()), 1)
        return CGSize(width: width, height: height)
    }

    private func rebuildTextures(size: CGSize) {
        let w = max(Int(size.width), 1)
        let h = max(Int(size.height), 1)
        textureSize = CGSize(width: w, height: h)
        sceneTexture = makeHDR(width: w, height: h)
        ping = makeHDR(width: w, height: h)
        pong = makeHDR(width: w, height: h)
        usePingAsPrev = true
        needsFeedbackClear = true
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

    private func clearFeedbackIfNeeded(commandBuffer: MTLCommandBuffer, ping: MTLTexture, pong: MTLTexture) {
        guard needsFeedbackClear else { return }
        for texture in [ping, pong] {
            if let enc = commandBuffer.makeRenderCommandEncoder(descriptor: pass(texture, clear: true)) {
                enc.endEncoding()
            }
        }
        needsFeedbackClear = false
        usePingAsPrev = true
    }

    /// Test helper: render `frames` of the current preset and return BGRA8 pixels.
    func renderBGRAFrames(
        width: Int,
        height: Int,
        frames: Int,
        preset: VisualizerPreset,
        audio: BandLevels
    ) -> [UInt8] {
        renderBGRAFrames(width: width, height: height, frames: frames, preset: preset) { _ in audio }
    }

    /// Render `frames` through the live scene, feedback, and post-process passes.
    /// `audioForFrame` is sampled once per frame so a drum hit can land just before capture.
    func renderBGRAFrames(
        width: Int,
        height: Int,
        frames: Int,
        preset: VisualizerPreset,
        audioForFrame: (Int) -> BandLevels
    ) -> [UInt8] {
        renderBGRAFrames(width: width, height: height, frames: frames, preset: preset, presetForFrame: { _ in preset }, audioForFrame: audioForFrame)
    }

    /// Advance the motion clock to `time` without shading every intermediate frame, then render one frame.
    func renderBGRAFrame(
        width: Int,
        height: Int,
        time: Float,
        preset: VisualizerPreset,
        audio: BandLevels
    ) -> [UInt8] {
        self.preset = preset
        self.audio = audio
        rebuildTextures(size: CGSize(width: width, height: height))
        motion.reset(preset: preset)
        lastMotionTime = 0
        motionPrimed = false
        lastScene = preset.scene.scene
        let dt: Float = 1.0 / 60.0
        let steps = max(Int((max(time, 0) / dt).rounded()), 1)
        for step in 0..<steps {
            self.time = Float(step) * dt
            stepMotion(dt: dt, time: self.time)
        }
        return renderCurrentBGRA(width: width, height: height)
    }

    private func renderCurrentBGRA(width: Int, height: Int) -> [UInt8] {
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = device.hasUnifiedMemory ? .shared : .managed
        guard
            let dest = device.makeTexture(descriptor: desc),
            let sceneTexture,
            let ping,
            let pong,
            let cmd = queue.makeCommandBuffer()
        else { return [] }

        clearFeedbackIfNeeded(commandBuffer: cmd, ping: ping, pong: pong)
        encodeFrame(
            commandBuffer: cmd,
            sceneTexture: sceneTexture,
            ping: ping,
            pong: pong,
            destination: dest,
            sceneSize: CGSize(width: width, height: height),
            outputSize: CGSize(width: width, height: height),
            time: time
        )
        if dest.storageMode == .managed, let blit = cmd.makeBlitCommandEncoder() {
            blit.synchronize(resource: dest)
            blit.endEncoding()
        }
        cmd.commit()
        cmd.waitUntilCompleted()
        usePingAsPrev.toggle()

        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        dest.getBytes(
            &pixels,
            bytesPerRow: width * 4,
            from: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0
        )
        return pixels
    }

    func renderBGRAFrames(
        width: Int,
        height: Int,
        frames: Int,
        preset: VisualizerPreset,
        presetForFrame: (Int) -> VisualizerPreset,
        audioForFrame: (Int) -> BandLevels
    ) -> [UInt8] {
        self.preset = preset
        self.audio = audioForFrame(0)
        rebuildTextures(size: CGSize(width: width, height: height))
        motion.reset(preset: preset)
        lastMotionTime = 0
        motionPrimed = false
        lastScene = preset.scene.scene
        let desc = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm,
            width: width,
            height: height,
            mipmapped: false
        )
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = device.hasUnifiedMemory ? .shared : .managed
        guard
            let dest = device.makeTexture(descriptor: desc),
            let sceneTexture,
            let ping,
            let pong
        else { return [] }

        for frame in 0..<max(frames, 1) {
            guard let cmd = queue.makeCommandBuffer() else { return [] }
            self.preset = presetForFrame(frame)
            self.audio = audioForFrame(frame)
            time = Float(frame) / 60
            stepMotion(dt: 1.0 / 60.0, time: time)
            clearFeedbackIfNeeded(commandBuffer: cmd, ping: ping, pong: pong)
            encodeFrame(
                commandBuffer: cmd,
                sceneTexture: sceneTexture,
                ping: ping,
                pong: pong,
                destination: dest,
                sceneSize: CGSize(width: width, height: height),
                outputSize: CGSize(width: width, height: height),
                time: time
            )
            if dest.storageMode == .managed, let blit = cmd.makeBlitCommandEncoder() {
                blit.synchronize(resource: dest)
                blit.endEncoding()
            }
            cmd.commit()
            cmd.waitUntilCompleted()
            usePingAsPrev.toggle()
        }

        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        dest.getBytes(
            &pixels,
            bytesPerRow: width * 4,
            from: MTLRegionMake2D(0, 0, width, height),
            mipmapLevel: 0
        )
        return pixels
    }
}
