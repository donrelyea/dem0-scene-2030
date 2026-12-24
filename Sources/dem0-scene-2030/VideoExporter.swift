import Foundation
import AVFoundation
import CoreVideo
import CoreMedia
import VideoToolbox
import Dem0Core

final class VideoExporter: ObservableObject {
    @Published var isExporting = false
    @Published var progress: Double = 0
    @Published var etaText: String = ""
    @Published var status: String = ""
    @Published var lastOutput: URL?

    private let cancelLock = NSLock()
    private var cancelledFlag = false
    private let queue = DispatchQueue(label: "dem0.export", qos: .userInitiated)

    private var cancelled: Bool {
        get {
            cancelLock.lock()
            defer { cancelLock.unlock() }
            return cancelledFlag
        }
        set {
            cancelLock.lock()
            cancelledFlag = newValue
            cancelLock.unlock()
        }
    }

    func cancel() {
        cancelled = true
    }

    func export(
        audioURL: URL?,
        demo: Bool,
        preset: VisualizerPreset,
        settings: ExportSettings,
        destination: URL
    ) {
        cancelled = false
        isExporting = true
        progress = 0
        status = "Preparing audio timeline"
        etaText = ""
        lastOutput = nil

        queue.async { [weak self] in
            guard let self else { return }
            do {
                try self.runExport(
                    audioURL: audioURL,
                    demo: demo,
                    preset: preset,
                    settings: settings,
                    destination: destination
                )
                DispatchQueue.main.async {
                    self.isExporting = false
                    self.progress = 1
                    self.status = self.cancelled ? "Cancelled" : "Export complete"
                    self.lastOutput = self.cancelled ? nil : destination
                }
            } catch {
                DispatchQueue.main.async {
                    self.isExporting = false
                    if self.cancelled {
                        self.status = "Cancelled"
                    } else {
                        self.status = "Export failed: \(error.localizedDescription)"
                    }
                }
            }
        }
    }

    /// Synchronous export used by CI and the async UI path.
    func exportSynchronously(
        audioURL: URL?,
        demo: Bool,
        preset: VisualizerPreset,
        settings: ExportSettings,
        destination: URL,
        durationLimit: Double? = nil,
        sizeOverride: (width: Int, height: Int)? = nil
    ) throws {
        cancelled = false
        try runExport(
            audioURL: audioURL,
            demo: demo,
            preset: preset,
            settings: settings,
            destination: destination,
            durationLimit: durationLimit,
            sizeOverride: sizeOverride
        )
    }

    private func runExport(
        audioURL: URL?,
        demo: Bool,
        preset: VisualizerPreset,
        settings: ExportSettings,
        destination: URL,
        durationLimit: Double? = nil,
        sizeOverride: (width: Int, height: Int)? = nil
    ) throws {
        let samples: [Float]
        let sampleRate: Double
        if demo || audioURL == nil {
            let synth = SyntheticDemo()
            sampleRate = synth.sampleRate
            let duration = durationLimit ?? 8
            samples = synth.render(duration: duration)
        } else if let audioURL {
            let decoded = try AudioFileIO.decodeMono(url: audioURL)
            sampleRate = decoded.sampleRate
            if let durationLimit, durationLimit > 0 {
                let count = min(decoded.samples.count, max(1, Int((durationLimit * sampleRate).rounded())))
                samples = Array(decoded.samples.prefix(count))
            } else {
                samples = decoded.samples
            }
        } else {
            throw NSError(domain: "dem0", code: 20, userInfo: [NSLocalizedDescriptionKey: "No audio"])
        }

        let analyzer = AudioAnalyzer()
        analyzer.sensitivity = preset.modulation.sensitivity
        analyzer.smoothing = preset.modulation.smoothing
        let timeline = TimelineBuilder.build(
            samples: samples,
            sampleRate: sampleRate,
            fps: settings.frameRate.rawValue,
            analyzer: analyzer
        )

        let size = sizeOverride ?? settings.pixelSize
        try? FileManager.default.removeItem(at: destination)

        let fileType: AVFileType = settings.codec == .hevc ? .mov : .mp4
        let writer = try AVAssetWriter(outputURL: destination, fileType: fileType)

        let codec: AVVideoCodecType = settings.codec == .hevc ? .hevc : .h264
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: codec,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: settings.resolution == .uhd4k ? 40_000_000 : 16_000_000,
                AVVideoProfileLevelKey: settings.codec == .h264 ? AVVideoProfileLevelH264HighAutoLevel : (kVTProfileLevel_HEVC_Main_AutoLevel as String)
            ]
        ]
        let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        videoInput.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: videoInput,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA),
                kCVPixelBufferWidthKey as String: size.width,
                kCVPixelBufferHeightKey as String: size.height,
                kCVPixelBufferMetalCompatibilityKey as String: true
            ]
        )
        guard writer.canAdd(videoInput) else {
            throw NSError(domain: "dem0", code: 21, userInfo: [NSLocalizedDescriptionKey: "Cannot add video input"])
        }
        writer.add(videoInput)

        let audioSettings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: 2,
            AVEncoderBitRateKey: 192_000
        ]
        let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
        audioInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(audioInput) else {
            throw NSError(domain: "dem0", code: 22, userInfo: [NSLocalizedDescriptionKey: "Cannot add audio input"])
        }
        writer.add(audioInput)

        guard writer.startWriting() else {
            throw writer.error ?? NSError(domain: "dem0", code: 23, userInfo: [NSLocalizedDescriptionKey: "Writer failed to start"])
        }
        writer.startSession(atSourceTime: .zero)

        guard let renderer = MetalRenderer() else {
            throw NSError(domain: "dem0", code: 24, userInfo: [NSLocalizedDescriptionKey: "Metal renderer unavailable"])
        }
        renderer.preset = preset
        renderer.beginOffscreenExport()

        let fps = settings.frameRate.rawValue
        let frameCount = timeline.frameCount
        let start = Date()
        let session = ExportSession()
        let group = DispatchGroup()
        group.enter()
        group.enter()

        let videoQueue = DispatchQueue(label: "dem0.export.video")
        let audioQueue = DispatchQueue(label: "dem0.export.audio")

        videoInput.requestMediaDataWhenReady(on: videoQueue) { [weak self] in
            guard let self else {
                session.finishVideo(group)
                return
            }
            while videoInput.isReadyForMoreMediaData {
                if self.cancelled {
                    session.fail(Self.cancelledError())
                    videoInput.markAsFinished()
                    session.finishVideo(group)
                    return
                }
                if writer.status != .writing {
                    session.fail(writer.error ?? Self.writerFailedError(writer.status))
                    videoInput.markAsFinished()
                    session.finishVideo(group)
                    return
                }
                if session.videoFrame >= frameCount {
                    videoInput.markAsFinished()
                    session.finishVideo(group)
                    return
                }

                var frameError: Error?
                autoreleasepool {
                    guard let pool = adaptor.pixelBufferPool else {
                        frameError = NSError(domain: "dem0", code: 25, userInfo: [NSLocalizedDescriptionKey: "No pixel buffer pool"])
                        return
                    }
                    var buffer: CVPixelBuffer?
                    CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
                    guard let pixelBuffer = buffer else {
                        frameError = NSError(domain: "dem0", code: 26, userInfo: [NSLocalizedDescriptionKey: "Pixel buffer alloc failed"])
                        return
                    }
                    let frame = session.videoFrame
                    let t = Float(ExportMath.timeForFrame(frame, fps: fps))
                    let levels = timeline.levels(atFrame: frame)
                    renderer.renderOffscreen(
                        width: size.width,
                        height: size.height,
                        time: t,
                        preset: preset,
                        audio: levels,
                        into: pixelBuffer
                    )
                    let pts = CMTime(value: CMTimeValue(frame), timescale: CMTimeScale(fps))
                    if !adaptor.append(pixelBuffer, withPresentationTime: pts) {
                        frameError = writer.error ?? NSError(domain: "dem0", code: 27, userInfo: [NSLocalizedDescriptionKey: "Failed to append frame"])
                    }
                }
                if let frameError {
                    session.fail(frameError)
                    videoInput.markAsFinished()
                    session.finishVideo(group)
                    return
                }

                session.videoFrame += 1
                let rendered = session.videoFrame
                let done = Double(rendered) / Double(max(frameCount, 1))
                let elapsed = Date().timeIntervalSince(start)
                let eta = done > 0.01 ? elapsed / done - elapsed : 0
                DispatchQueue.main.async {
                    self.progress = done
                    self.status = "Rendering frame \(rendered) / \(frameCount)"
                    self.etaText = eta.isFinite ? String(format: "ETA %.0fs", max(eta, 0)) : ""
                }
            }
        }

        audioInput.requestMediaDataWhenReady(on: audioQueue) { [weak self] in
            guard let self else {
                session.finishAudio(group)
                return
            }
            while audioInput.isReadyForMoreMediaData {
                if self.cancelled {
                    session.fail(Self.cancelledError())
                    audioInput.markAsFinished()
                    session.finishAudio(group)
                    return
                }
                if writer.status != .writing {
                    session.fail(writer.error ?? Self.writerFailedError(writer.status))
                    audioInput.markAsFinished()
                    session.finishAudio(group)
                    return
                }
                if session.audioOffset >= samples.count {
                    audioInput.markAsFinished()
                    session.finishAudio(group)
                    return
                }

                do {
                    let appended = try self.appendInterleavedAudioChunk(
                        samples: samples,
                        sampleRate: sampleRate,
                        start: session.audioOffset,
                        input: audioInput,
                        writer: writer
                    )
                    if appended == 0 { break }
                    session.audioOffset += appended
                } catch {
                    session.fail(error)
                    audioInput.markAsFinished()
                    session.finishAudio(group)
                    return
                }
            }
        }

        while group.wait(timeout: .now() + 0.05) == .timedOut {
            if cancelled {
                writer.cancelWriting()
                throw Self.cancelledError()
            }
            if writer.status == .failed || writer.status == .cancelled {
                throw writer.error ?? Self.writerFailedError(writer.status)
            }
            if let error = session.error {
                writer.cancelWriting()
                throw error
            }
        }

        if cancelled {
            writer.cancelWriting()
            return
        }
        if let error = session.error {
            throw error
        }

        let finished = DispatchSemaphore(value: 0)
        writer.finishWriting {
            finished.signal()
        }
        finished.wait()
        if writer.status != .completed {
            throw writer.error ?? NSError(domain: "dem0", code: 28, userInfo: [NSLocalizedDescriptionKey: "Writer did not complete"])
        }
    }

    private func appendInterleavedAudioChunk(
        samples: [Float],
        sampleRate: Double,
        start: Int,
        input: AVAssetWriterInput,
        writer: AVAssetWriter
    ) throws -> Int {
        let remaining = samples.count - start
        guard remaining > 0 else { return 0 }
        if cancelled { throw Self.cancelledError() }
        if writer.status != .writing {
            throw writer.error ?? Self.writerFailedError(writer.status)
        }
        guard input.isReadyForMoreMediaData else { return 0 }

        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: sampleRate,
            channels: 2,
            interleaved: true
        ) else {
            throw NSError(domain: "dem0", code: 29, userInfo: [NSLocalizedDescriptionKey: "Unable to create interleaved PCM format"])
        }

        let n = min(4096, remaining)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n)) else {
            throw NSError(domain: "dem0", code: 30, userInfo: [NSLocalizedDescriptionKey: "Unable to allocate interleaved PCM buffer"])
        }
        buffer.frameLength = AVAudioFrameCount(n)
        guard let interleaved = buffer.floatChannelData?[0] else {
            throw NSError(domain: "dem0", code: 31, userInfo: [NSLocalizedDescriptionKey: "Interleaved PCM buffer has no channel data"])
        }
        for i in 0..<n {
            let sample = samples[start + i]
            interleaved[i * 2] = sample
            interleaved[i * 2 + 1] = sample
        }

        let audioTimescale = CMTimeScale(Int(sampleRate.rounded()))
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: audioTimescale),
            presentationTimeStamp: CMTime(value: CMTimeValue(start), timescale: audioTimescale),
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        var formatDesc: CMAudioFormatDescription?
        let formatStatus = CMAudioFormatDescriptionCreate(
            allocator: nil,
            asbd: format.streamDescription,
            layoutSize: 0,
            layout: nil,
            magicCookieSize: 0,
            magicCookie: nil,
            extensions: nil,
            formatDescriptionOut: &formatDesc
        )
        guard formatStatus == noErr, let formatDesc else {
            throw NSError(domain: "dem0", code: 32, userInfo: [NSLocalizedDescriptionKey: "Unable to create audio format description"])
        }
        let createStatus = CMSampleBufferCreate(
            allocator: nil,
            dataBuffer: nil,
            dataReady: false,
            makeDataReadyCallback: nil,
            refcon: nil,
            formatDescription: formatDesc,
            sampleCount: CMItemCount(n),
            sampleTimingEntryCount: 1,
            sampleTimingArray: &timing,
            sampleSizeEntryCount: 0,
            sampleSizeArray: nil,
            sampleBufferOut: &sampleBuffer
        )
        guard createStatus == noErr, let sampleBuffer else {
            throw NSError(domain: "dem0", code: 33, userInfo: [NSLocalizedDescriptionKey: "Unable to create audio sample buffer"])
        }
        let copyStatus = CMSampleBufferSetDataBufferFromAudioBufferList(
            sampleBuffer,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            bufferList: buffer.audioBufferList
        )
        guard copyStatus == noErr else {
            throw NSError(domain: "dem0", code: 34, userInfo: [NSLocalizedDescriptionKey: "Unable to copy interleaved PCM into sample buffer"])
        }
        CMSampleBufferSetDataReady(sampleBuffer)
        guard input.append(sampleBuffer) else {
            throw writer.error ?? NSError(domain: "dem0", code: 35, userInfo: [NSLocalizedDescriptionKey: "Failed to append audio samples"])
        }
        return n
    }

    private static func cancelledError() -> NSError {
        NSError(domain: "dem0", code: 36, userInfo: [NSLocalizedDescriptionKey: "Export cancelled"])
    }

    private static func writerFailedError(_ status: AVAssetWriter.Status) -> NSError {
        NSError(domain: "dem0", code: 37, userInfo: [NSLocalizedDescriptionKey: "Writer left the writing state (\(status.rawValue))"])
    }
}

private final class ExportSession: @unchecked Sendable {
    private let lock = NSLock()
    var videoFrame = 0
    var audioOffset = 0
    private var storedError: Error?
    private var videoFinished = false
    private var audioFinished = false

    var error: Error? {
        lock.lock()
        defer { lock.unlock() }
        return storedError
    }

    func fail(_ error: Error) {
        lock.lock()
        if storedError == nil {
            storedError = error
        }
        lock.unlock()
    }

    func finishVideo(_ group: DispatchGroup) {
        lock.lock()
        let shouldLeave = !videoFinished
        videoFinished = true
        lock.unlock()
        if shouldLeave { group.leave() }
    }

    func finishAudio(_ group: DispatchGroup) {
        lock.lock()
        let shouldLeave = !audioFinished
        audioFinished = true
        lock.unlock()
        if shouldLeave { group.leave() }
    }
}
