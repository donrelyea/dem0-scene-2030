import XCTest
@testable import Dem0Core

final class AudioAnalyzerTests: XCTestCase {
    func testSilenceIsBoundedAndNearZero() {
        let analyzer = AudioAnalyzer()
        let silence = [Float](repeating: 0, count: AudioAnalyzer.fftSize)
        var last = BandLevels.zero
        for _ in 0..<12 {
            last = analyzer.analyze(samples: silence, sampleRate: 44100)
            XCTAssertTrue(last.isFiniteAndBounded, "Silence produced non-finite or unbounded levels: \(last)")
        }
        XCTAssertLessThan(last.energy, 0.25)
        XCTAssertLessThan(last.onset, 0.35)
    }

    func testSineWaveIsBounded() {
        let analyzer = AudioAnalyzer()
        let sr: Float = 44100
        var samples = [Float](repeating: 0, count: AudioAnalyzer.fftSize)
        for i in 0..<samples.count {
            samples[i] = sin(2 * Float.pi * 440 * Float(i) / sr) * 0.6
        }
        var last = BandLevels.zero
        for _ in 0..<16 {
            last = analyzer.analyze(samples: samples, sampleRate: sr)
            XCTAssertTrue(last.isFiniteAndBounded)
        }
        XCTAssertGreaterThan(last.mid, last.sub)
    }

    func testImpulseTriggersOnsetWithoutNaN() {
        let analyzer = AudioAnalyzer()
        let silence = [Float](repeating: 0, count: AudioAnalyzer.fftSize)
        _ = analyzer.analyze(samples: silence, sampleRate: 44100)
        var impulse = silence
        for i in 0..<impulse.count {
            impulse[i] = (i % 2 == 0) ? 0.95 : -0.9
        }
        let quiet = analyzer.analyze(samples: silence, sampleRate: 44100)
        let levels = analyzer.analyze(samples: impulse, sampleRate: 44100)
        XCTAssertTrue(levels.isFiniteAndBounded)
        XCTAssertGreaterThan(levels.onset, quiet.onset)
        XCTAssertGreaterThan(levels.onset, 0.05)
    }

    func testBassHeavySignalPrefersLowBands() {
        let analyzer = AudioAnalyzer()
        let sr: Float = 44100
        var samples = [Float](repeating: 0, count: AudioAnalyzer.fftSize)
        for i in 0..<samples.count {
            let t = Float(i) / sr
            samples[i] = 0.7 * sin(2 * Float.pi * 80 * t) + 0.25 * sin(2 * Float.pi * 40 * t)
        }
        var last = BandLevels.zero
        for _ in 0..<20 {
            last = analyzer.analyze(samples: samples, sampleRate: sr)
            XCTAssertTrue(last.isFiniteAndBounded)
        }
        XCTAssertGreaterThan(last.bass + last.sub, last.air)
        XCTAssertGreaterThan(last.bass, last.highMid)
        XCTAssertEqual(last.spectrum.count, BandLevels.spectrumBandCount)
        let lowSpectrum = last.spectrum.prefix(4).reduce(0, +)
        let highSpectrum = last.spectrum.suffix(4).reduce(0, +)
        XCTAssertGreaterThan(lowSpectrum, highSpectrum, "Bass-heavy audio should light the low spectrum bands")
    }

    func testSyntheticDemoStaysInRange() {
        let demo = SyntheticDemo()
        let analyzer = AudioAnalyzer()
        let rendered = demo.render(duration: 0.25)
        var offset = 0
        while offset + AudioAnalyzer.fftSize <= rendered.count {
            let slice = Array(rendered[offset..<(offset + AudioAnalyzer.fftSize)])
            let levels = analyzer.analyze(samples: slice, sampleRate: Float(demo.sampleRate))
            XCTAssertTrue(levels.isFiniteAndBounded)
            offset += 512
        }
    }
}
