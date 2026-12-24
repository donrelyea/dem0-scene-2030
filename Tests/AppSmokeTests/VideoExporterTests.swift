import XCTest
import AVFoundation
import Metal
import Dem0Core
@testable import dem0_scene_2030

final class VideoExporterTests: XCTestCase {
    func testOneSecondDemoExportWritesVideoAndAudioTracks() throws {
        guard MTLCreateSystemDefaultDevice() != nil else {
            throw XCTSkip("Metal device unavailable")
        }

        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("dem0-export-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: destination) }

        let exporter = VideoExporter()
        let settings = ExportSettings(
            resolution: .hd1080,
            aspect: .widescreen,
            frameRate: .fps30,
            codec: .h264
        )

        let finished = expectation(description: "export finishes")
        var exportError: Error?
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try exporter.exportSynchronously(
                    audioURL: nil,
                    demo: true,
                    preset: .default,
                    settings: settings,
                    destination: destination,
                    durationLimit: 1.0,
                    sizeOverride: (width: 320, height: 180)
                )
            } catch {
                exportError = error
            }
            finished.fulfill()
        }

        wait(for: [finished], timeout: 45)
        if let exportError {
            XCTFail("Export failed: \(exportError)")
            return
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: destination.path))
        let attrs = try FileManager.default.attributesOfItem(atPath: destination.path)
        let size = attrs[.size] as? NSNumber
        XCTAssertGreaterThan(size?.intValue ?? 0, 0, "Exported file is empty")

        let asset = AVURLAsset(url: destination)
        let videoTracks = asset.tracks(withMediaType: .video)
        let audioTracks = asset.tracks(withMediaType: .audio)
        XCTAssertFalse(videoTracks.isEmpty, "Exported file is missing a video track")
        XCTAssertFalse(audioTracks.isEmpty, "Exported file is missing an audio track")
        XCTAssertGreaterThan(asset.duration.seconds, 0, "Exported duration should be positive")
        XCTAssertGreaterThan(videoTracks[0].timeRange.duration.seconds, 0)
        XCTAssertGreaterThan(audioTracks[0].timeRange.duration.seconds, 0)
    }
}
