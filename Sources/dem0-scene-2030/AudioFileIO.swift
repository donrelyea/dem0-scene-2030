import Foundation
import AVFoundation

enum AudioFileIO {
    static let supportedExtensions = ["wav", "aiff", "aif", "mp3", "m4a", "flac", "aac", "caf"]

    static func isSupported(_ url: URL) -> Bool {
        supportedExtensions.contains(url.pathExtension.lowercased())
    }

    static func decodeMono(url: URL) throws -> (samples: [Float], sampleRate: Double, duration: Double) {
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        let frameCount = AVAudioFrameCount(file.length)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else {
            throw NSError(domain: "dem0", code: 10, userInfo: [NSLocalizedDescriptionKey: "Unable to allocate audio buffer"])
        }
        try file.read(into: buffer)
        let frames = Int(buffer.frameLength)
        let channels = Int(format.channelCount)
        var samples = [Float](repeating: 0, count: frames)
        if let data = buffer.floatChannelData {
            for i in 0..<frames {
                var acc: Float = 0
                for c in 0..<channels {
                    acc += data[c][i]
                }
                samples[i] = acc / Float(max(channels, 1))
            }
        }
        let duration = format.sampleRate > 0 ? Double(frames) / format.sampleRate : 0
        return (samples, format.sampleRate, duration)
    }
}
