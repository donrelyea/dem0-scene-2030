import Foundation

public enum ExportResolution: String, CaseIterable, Codable, Sendable, Identifiable {
    case hd1080 = "1080p"
    case uhd4k = "4K"

    public var id: String { rawValue }
}

public enum ExportAspect: String, CaseIterable, Codable, Sendable, Identifiable {
    case widescreen = "16:9"
    case vertical = "9:16"
    case square = "1:1"

    public var id: String { rawValue }

    public var ratio: Float {
        switch self {
        case .widescreen: return 16 / 9
        case .vertical: return 9 / 16
        case .square: return 1
        }
    }
}

public enum ExportFrameRate: Int, CaseIterable, Codable, Sendable, Identifiable {
    case fps30 = 30
    case fps60 = 60

    public var id: Int { rawValue }
    public var title: String { "\(rawValue) fps" }
}

public enum ExportCodec: String, CaseIterable, Codable, Sendable, Identifiable {
    case h264 = "H.264 MP4"
    case hevc = "HEVC MOV"

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .h264: return "mp4"
        case .hevc: return "mov"
        }
    }
}

public struct ExportSettings: Equatable, Codable, Sendable {
    public var resolution: ExportResolution
    public var aspect: ExportAspect
    public var frameRate: ExportFrameRate
    public var codec: ExportCodec

    public init(
        resolution: ExportResolution = .hd1080,
        aspect: ExportAspect = .widescreen,
        frameRate: ExportFrameRate = .fps60,
        codec: ExportCodec = .h264
    ) {
        self.resolution = resolution
        self.aspect = aspect
        self.frameRate = frameRate
        self.codec = codec
    }

    public var pixelSize: (width: Int, height: Int) {
        ExportMath.pixelSize(resolution: resolution, aspect: aspect)
    }
}

public enum ExportMath {
    public static func pixelSize(
        resolution: ExportResolution,
        aspect: ExportAspect
    ) -> (width: Int, height: Int) {
        let longEdge = resolution == .uhd4k ? 3840 : 1920
        let shortEdge = resolution == .uhd4k ? 2160 : 1080
        switch aspect {
        case .widescreen:
            return (longEdge, shortEdge)
        case .vertical:
            return (shortEdge, longEdge)
        case .square:
            return (shortEdge, shortEdge)
        }
    }

    public static func frameCount(durationSeconds: Double, fps: Int) -> Int {
        guard durationSeconds.isFinite, durationSeconds > 0, fps > 0 else { return 0 }
        return max(1, Int((durationSeconds * Double(fps)).rounded(.toNearestOrAwayFromZero)))
    }

    public static func timeForFrame(_ frame: Int, fps: Int) -> Double {
        guard fps > 0 else { return 0 }
        return Double(frame) / Double(fps)
    }

    public static func sampleIndex(time: Double, sampleRate: Double) -> Int {
        guard sampleRate > 0, time.isFinite else { return 0 }
        return max(0, Int((time * sampleRate).rounded(.towardZero)))
    }

    /// Window of audio samples covering one video frame, centered on the frame time.
    public static func frameWindow(
        frame: Int,
        fps: Int,
        sampleRate: Double,
        totalSamples: Int,
        windowSize: Int = AudioAnalyzer.fftSize
    ) -> Range<Int> {
        let t = timeForFrame(frame, fps: fps)
        let center = sampleIndex(time: t, sampleRate: sampleRate)
        let half = windowSize / 2
        var start = center - half
        var end = start + windowSize
        if start < 0 {
            end -= start
            start = 0
        }
        if end > totalSamples {
            let overflow = end - totalSamples
            end = totalSamples
            start = max(0, start - overflow)
        }
        if end < start { end = start }
        return start..<end
    }
}
