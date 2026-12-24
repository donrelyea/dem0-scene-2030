import XCTest
import simd
@testable import Dem0Core

final class AudioRoutingTests: XCTestCase {
    func testSilenceAndFullScaleLoudness() {
        let silence = BandLevels.zero
        XCTAssertEqual(silence.dBFS, -60, accuracy: 0.001)
        XCTAssertEqual(silence.loudnessNormalized, 0, accuracy: 0.001)

        let full = BandLevels(sub: 1, bass: 1, mid: 1, highMid: 1, air: 1, onset: 1, rms: 1)
        XCTAssertEqual(full.dBFS, 0, accuracy: 0.001)
        XCTAssertEqual(full.loudnessNormalized, 1, accuracy: 0.001)
    }

    func testNormalAndInvertedRouteEvaluation() {
        let loud = BandLevels(sub: 0, bass: 0, mid: 0, highMid: 0, air: 0, onset: 0, rms: 1)
        let quiet = BandLevels.zero
        let normal = ParameterRoute(
            source: .loudnessDB,
            target: .glow,
            amount: 1,
            invert: false,
            minValue: 0,
            maxValue: 1
        )
        XCTAssertEqual(normal.evaluate(base: 0.4, levels: loud), 1, accuracy: 0.0001)
        XCTAssertEqual(normal.evaluate(base: 0.4, levels: quiet), 0, accuracy: 0.0001)

        let inverted = ParameterRoute(
            source: .loudnessDB,
            target: .glow,
            amount: 0.5,
            invert: true,
            minValue: 0,
            maxValue: 1
        )
        XCTAssertEqual(inverted.evaluate(base: 0.2, levels: loud), 0.1, accuracy: 0.0001)
        XCTAssertEqual(inverted.evaluate(base: 0.2, levels: quiet), 0.6, accuracy: 0.0001)
    }

    func testMandelbulbPowerDucksWithLoudness() {
        var preset = VisualizerPreset.default
        preset.scene.mandelbulbPower = 8
        preset.audioRoutes = [.mandelbulbDBDuck()]

        let loud = BandLevels(sub: 0.2, bass: 0.2, mid: 0.2, highMid: 0.2, air: 0.2, onset: 0, rms: 1)
        let quiet = BandLevels.zero
        XCTAssertEqual(preset.applyingAudioRoutes(loud).scene.mandelbulbPower, 6.5, accuracy: 0.0001)
        XCTAssertEqual(preset.applyingAudioRoutes(quiet).scene.mandelbulbPower, 8.5, accuracy: 0.0001)

        let loudUniforms = SceneUniforms.make(
            size: SIMD2(320, 180),
            time: 0,
            preset: preset,
            audio: loud
        )
        let quietUniforms = SceneUniforms.make(
            size: SIMD2(320, 180),
            time: 0,
            preset: preset,
            audio: quiet
        )
        XCTAssertEqual(loudUniforms.row2.w, 6.5, accuracy: 0.0001)
        XCTAssertEqual(quietUniforms.row2.w, 8.5, accuracy: 0.0001)

        preset.audioRoutes[0].minValue = 4
        preset.audioRoutes[0].maxValue = 12
        XCTAssertEqual(preset.applyingAudioRoutes(loud).scene.mandelbulbPower, 4, accuracy: 0.0001)
        XCTAssertEqual(preset.applyingAudioRoutes(quiet).scene.mandelbulbPower, 12, accuracy: 0.0001)
    }

    func testPresetJSONWithoutAudioRoutesDecodesAsEmpty() throws {
        let preset = VisualizerPreset.default
        let data = try preset.jsonData()
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        object.removeValue(forKey: "audioRoutes")
        let stripped = try JSONSerialization.data(withJSONObject: object)
        let decoded = try VisualizerPreset.decode(from: stripped)
        XCTAssertEqual(decoded.audioRoutes, [])
        XCTAssertEqual(decoded.scene.mandelbulbPower, preset.scene.mandelbulbPower)
    }
}
