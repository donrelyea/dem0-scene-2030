import XCTest
@testable import Dem0Core

final class ExportTimelineTests: XCTestCase {
    func testResolutionAspectCalculations() {
        XCTAssertEqual(ExportMath.pixelSize(resolution: .hd1080, aspect: .widescreen).width, 1920)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .hd1080, aspect: .widescreen).height, 1080)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .hd1080, aspect: .vertical).width, 1080)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .hd1080, aspect: .vertical).height, 1920)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .hd1080, aspect: .square).width, 1080)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .hd1080, aspect: .square).height, 1080)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .uhd4k, aspect: .widescreen).width, 3840)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .uhd4k, aspect: .widescreen).height, 2160)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .uhd4k, aspect: .vertical).width, 2160)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .uhd4k, aspect: .vertical).height, 3840)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .uhd4k, aspect: .square).width, 2160)
        XCTAssertEqual(ExportMath.pixelSize(resolution: .uhd4k, aspect: .square).height, 2160)
    }

    func testFrameCountAndTimelineSync() {
        XCTAssertEqual(ExportMath.frameCount(durationSeconds: 2.0, fps: 30), 60)
        XCTAssertEqual(ExportMath.frameCount(durationSeconds: 2.0, fps: 60), 120)
        XCTAssertEqual(ExportMath.timeForFrame(0, fps: 60), 0, accuracy: 1e-12)
        XCTAssertEqual(ExportMath.timeForFrame(30, fps: 60), 0.5, accuracy: 1e-12)

        let sampleRate = 44100.0
        let duration = 1.0
        let samples = SyntheticDemo(sampleRate: sampleRate).render(duration: duration)
        let timeline = TimelineBuilder.build(samples: samples, sampleRate: sampleRate, fps: 30)
        XCTAssertEqual(timeline.frameCount, 30)
        XCTAssertEqual(timeline.frames.count, ExportMath.frameCount(durationSeconds: duration, fps: 30))

        for frame in 0..<timeline.frameCount {
            let window = ExportMath.frameWindow(
                frame: frame,
                fps: 30,
                sampleRate: sampleRate,
                totalSamples: samples.count
            )
            XCTAssertGreaterThanOrEqual(window.lowerBound, 0)
            XCTAssertLessThanOrEqual(window.upperBound, samples.count)
            XCTAssertTrue(timeline.levels(atFrame: frame).isFiniteAndBounded)
            let t = ExportMath.timeForFrame(frame, fps: 30)
            XCTAssertEqual(timeline.levels(atTime: t), timeline.levels(atFrame: frame))
        }
    }

    func testWaveformPeaksLength() {
        let samples = SyntheticDemo().render(duration: 0.2)
        let peaks = WaveformPeaks.peaks(samples: samples, buckets: 128)
        XCTAssertEqual(peaks.count, 128)
        XCTAssertTrue(peaks.allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1 })
    }
}
