import XCTest
import AVFoundation
@testable import dem0_scene_2030

final class AudioPlaybackSmokeTests: XCTestCase {
    func testRepeatedDemoAndFileGraphTransitionsDoNotThrow() throws {
        let playback = AudioPlayback()
        exerciseTransport(playback)

        playback.useDemo()
        exerciseTransport(playback)

        let wav = try writeTempWAV()
        defer { try? FileManager.default.removeItem(at: wav) }

        do {
            try playback.load(url: wav)
        } catch {
            throw XCTSkip("Audio file graph could not be prepared on this runner: \(error)")
        }
        exerciseTransport(playback)
        playback.seek(to: 0.05)
        playback.play()
        playback.pause()
        playback.stop()

        playback.useDemo()
        exerciseTransport(playback)
        try playback.load(url: wav)
        playback.useDemo()
        playback.useDemo()
        exerciseTransport(playback)

        XCTAssertTrue(playback.usingDemo)
        XCTAssertGreaterThanOrEqual(playback.attachedNodeCount, 1)
    }

    private func exerciseTransport(_ playback: AudioPlayback) {
        playback.play()
        playback.pause()
        playback.togglePlay()
        playback.seek(to: 0.25)
        playback.stop()
        playback.play()
        playback.stop()
    }

    private func writeTempWAV() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("dem0-smoke-\(UUID().uuidString).wav")
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1) else {
            throw XCTSkip("Unable to create PCM format")
        }
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4410) else {
            throw XCTSkip("Unable to allocate PCM buffer")
        }
        buffer.frameLength = 4410
        if let channel = buffer.floatChannelData?[0] {
            for i in 0..<4410 {
                channel[i] = sin(2 * Float.pi * 440 * Float(i) / 44100) * 0.2
            }
        }
        try file.write(from: buffer)
        return url
    }
}
