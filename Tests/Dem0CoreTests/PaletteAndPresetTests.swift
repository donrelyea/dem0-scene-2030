import XCTest
@testable import Dem0Core

final class PaletteAndPresetTests: XCTestCase {
    func testCosinePaletteIsBoundedAndFinite() {
        for preset in PalettePreset.allCases {
            let pal = preset.palette
            for i in 0..<32 {
                let c = pal.color(at: Float(i) / 31, time: 1.25, audioEnergy: 0.7)
                XCTAssertTrue(c.r.isFinite && c.g.isFinite && c.b.isFinite, preset.rawValue)
                XCTAssertGreaterThanOrEqual(c.r, 0)
                XCTAssertLessThanOrEqual(c.r, 1)
                XCTAssertGreaterThanOrEqual(c.g, 0)
                XCTAssertLessThanOrEqual(c.g, 1)
                XCTAssertGreaterThanOrEqual(c.b, 0)
                XCTAssertLessThanOrEqual(c.b, 1)
            }
            XCTAssertEqual(pal.previewStrip(samples: 16).count, 16)
        }
    }

    func testKnownCosinePaletteFormula() {
        let pal = CosinePalette(
            a: RGB(0.5, 0.5, 0.5),
            b: RGB(0.5, 0.5, 0.5),
            c: RGB(1, 1, 1),
            d: RGB(0, 0, 0),
            cycleSpeed: 0,
            phaseOffset: 0,
            gradientFrequency: 1,
            saturation: 1,
            contrast: 1,
            gamma: 1,
            audioColorShift: 0
        )
        let c0 = pal.color(at: 0)
        XCTAssertEqual(c0.r, 1, accuracy: 0.001)
        let cHalf = pal.color(at: 0.5)
        XCTAssertEqual(cHalf.r, 0, accuracy: 0.001)
    }

    func testPresetSerializationRoundTrip() throws {
        var preset = VisualizerPreset.default
        preset.name = "Night Bus"
        preset.scene.scene = .mandelbulb
        preset.scene.mandelbulbPower = 9.5
        preset.palette = PalettePreset.ultravioletVoid.palette
        preset.glitch.datamosh = 0.42
        preset.modulation.sensitivity = 1.3
        let data = try preset.jsonData()
        let decoded = try VisualizerPreset.decode(from: data)
        XCTAssertEqual(decoded, preset)
        XCTAssertFalse(String(data: data, encoding: .utf8)?.contains("\\u") ?? true)
    }

    func testEightCuratedPalettePresets() {
        XCTAssertEqual(PalettePreset.allCases.count, 8)
        XCTAssertEqual(SceneKind.allCases.count, 6)
    }
}
