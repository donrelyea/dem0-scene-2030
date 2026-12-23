import Foundation
import AVFoundation
import CoreVideo
import VideoToolbox
import Dem0Core

final class VideoExporter: ObservableObject {
    @Published var isExporting = false
    @Published var progress: Double = 0
    @Published var etaText: String = ""
    @Published var status: String = ""
    @Published var lastOutput: URL?

    private var cancelled = false
    private let queue = DispatchQueue(label: "dem0.export", qos: .userInitiated)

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
                    self.status = "Export failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func runExport(
        audioURL: URL?,
        demo: Bool,
        preset: VisualizerPreset,
        settings: ExportSettings,
        destination: URL
    ) throws {
        let samples: [Float]
        let sampleRate: Double
        let duration: Double
        if demo || audioURL == nil {
            let synth = SyntheticDemo()
            sampleRate = synth.sampleRate
            duration = 8
            samples = synth.render(duration: duration)
        } else if let audioURL {
            let decoded = try AudioFileIO.decodeMono(url: audioURL)
            samples = decoded.samples
            sampleRate = decoded.sampleRate
            duration = decoded.duration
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

        let size = settings.pixelSize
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

        let fps = settings.frameRate.rawValue
        let frameCount = timeline.frameCount
        let start = Date()
        var audioOffset = 0
        let samplesPerFrame = max(1, Int((sampleRate / Double(fps)).rounded()))

        for frame in 0..<frameCount {
            if cancelled {
                writer.cancelWriting()
                return
            }
            let audioEnd = frame == frameCount - 1 ? samples.count : min(samples.count, audioOffset + samplesPerFrame)
            try appendAudioChunk(
                samples: samples,
                sampleRate: sampleRate,
                start: audioOffset,
                count: max(0, audioEnd - audioOffset),
                input: audioInput
            )
            audioOffset = audioEnd
            while !videoInput.isReadyForMoreMediaData {
                Thread.sleep(forTimeInterval: 0.002)
            }
            guard let pool = adaptor.pixelBufferPool else {
                throw NSError(domain: "dem0", code: 25, userInfo: [NSLocalizedDescriptionKey: "No pixel buffer pool"])
            }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let pixelBuffer = buffer else {
                throw NSError(domain: "dem0", code: 26, userInfo: [NSLocalizedDescriptionKey: "Pixel buffer alloc failed"])
            }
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
                throw writer.error ?? NSError(domain: "dem0", code: 27, userInfo: [NSLocalizedDescriptionKey: "Failed to append frame"])
            }

            let done = Double(frame + 1) / Double(max(frameCount, 1))
            let elapsed = Date().timeIntervalSince(start)
            let eta = done > 0.01 ? elapsed / done - elapsed : 0
            DispatchQueue.main.async {
                self.progress = done
                self.status = "Rendering frame \(frame + 1) / \(frameCount)"
                self.etaText = eta.isFinite ? String(format: "ETA %.0fs", max(eta, 0)) : ""
            }
        }

        videoInput.markAsFinished()
        audioInput.markAsFinished()
        let finished = DispatchSemaphore(value: 0)
        writer.finishWriting {
            finished.signal()
        }
        finished.wait()
        if writer.status != .completed {
            throw writer.error ?? NSError(domain: "dem0", code: 28, userInfo: [NSLocalizedDescriptionKey: "Writer did not complete"])
        }
    }

    private func appendAudioChunk(
        samples: [Float],
        sampleRate: Double,
        start: Int,
        count: Int,
        input: AVAssetWriterInput
    ) throws {
        guard count > 0 else { return }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else { return }
        var offset = 0
        while offset < count {
            if cancelled { return }
            while !input.isReadyForMoreMediaData {
                Thread.sleep(forTimeInterval: 0.002)
            }
            let n = min(4096, count - offset)
            let absolute = start + offset
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n)) else { break }
            buffer.frameLength = AVAudioFrameCount(n)
            if let channels = buffer.floatChannelData {
                for i in 0..<n {
                    let s = samples[absolute + i]
                    channels[0][i] = s
                    channels[1][i] = s
                }
            }
            let audioTimescale = CMTimeScale(Int(sampleRate.rounded()))
            var timing = CMSampleTimingInfo(
                duration: CMTime(value: 1, timescale: audioTimescale),
                presentationTimeStamp: CMTime(value: CMTimeValue(absolute), timescale: audioTimescale),
                decodeTimeStamp: .invalid
            )
            var sampleBuffer: CMSampleBuffer?
            var formatDesc: CMAudioFormatDescription?
            CMAudioFormatDescriptionCreate(
                allocator: nil,
                asbd: format.streamDescription,
                layoutSize: 0,
                layout: nil,
                magicCookieSize: 0,
                magicCookie: nil,
                extensions: nil,
                formatDescriptionOut: &formatDesc
            )
            if let formatDesc {
                CMSampleBufferCreate(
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
                if let sampleBuffer {
                    CMSampleBufferSetDataBufferFromAudioBufferList(
                        sampleBuffer,
                        blockBufferAllocator: nil,
                        blockBufferMemoryAllocator: nil,
                        flags: 0,
                        bufferList: buffer.audioBufferList
                    )
                    CMSampleBufferSetDataReady(sampleBuffer)
                    input.append(sampleBuffer)
                }
            }
            offset += n
        }
    }
}
