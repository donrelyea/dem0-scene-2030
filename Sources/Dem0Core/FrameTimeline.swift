import Foundation

public struct FrameTimeline: Equatable, Sendable {
    public var sampleRate: Double
    public var fps: Int
    public var duration: Double
    public var frames: [BandLevels]

    public init(sampleRate: Double, fps: Int, duration: Double, frames: [BandLevels]) {
        self.sampleRate = sampleRate
        self.fps = fps
        self.duration = duration
        self.frames = frames
    }

    public var frameCount: Int { frames.count }

    public func levels(atFrame frame: Int) -> BandLevels {
        guard !frames.isEmpty else { return .zero }
        let i = min(max(frame, 0), frames.count - 1)
        return frames[i]
    }

    public func levels(atTime time: Double) -> BandLevels {
        let frame = Int((time * Double(fps)).rounded(.towardZero))
        return levels(atFrame: frame)
    }
}

public enum TimelineBuilder {
    public static func build(
        samples: [Float],
        sampleRate: Double,
        fps: Int,
        analyzer: AudioAnalyzer = AudioAnalyzer()
    ) -> FrameTimeline {
        analyzer.reset()
        let duration = sampleRate > 0 ? Double(samples.count) / sampleRate : 0
        let count = ExportMath.frameCount(durationSeconds: duration, fps: fps)
        var frames: [BandLevels] = []
        frames.reserveCapacity(count)
        for frame in 0..<count {
            let window = ExportMath.frameWindow(
                frame: frame,
                fps: fps,
                sampleRate: sampleRate,
                totalSamples: samples.count
            )
            let slice: [Float]
            if window.isEmpty {
                slice = []
            } else {
                slice = Array(samples[window])
            }
            frames.append(analyzer.analyze(samples: slice, sampleRate: Float(sampleRate)))
        }
        return FrameTimeline(
            sampleRate: sampleRate,
            fps: fps,
            duration: duration,
            frames: frames
        )
    }
}
