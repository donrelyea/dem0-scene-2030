import XCTest
import Foundation
import simd
@testable import Dem0Core

final class UniformLayoutTests: XCTestCase {
    func testSceneUniformLayoutMatchesMetalFloat4Packing() {
        XCTAssertEqual(MemoryLayout<SceneUniforms>.alignment, 16)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.size, UniformLayout.sceneSize)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.stride, UniformLayout.sceneSize)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.palA), 0)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.palB), 16)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.palC), 32)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.palD), 48)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row0), 64)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row1), 80)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row2), 96)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row3), 112)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row4), 128)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row5), 144)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row6), 160)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row7), 176)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row8), 192)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row9), 208)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row10), 224)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row11), 240)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row12), 256)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row13), 272)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.offset(of: \.row14), 288)
    }

    func testPostUniformLayoutMatchesMetalFloat4Packing() {
        XCTAssertEqual(MemoryLayout<PostUniforms>.alignment, 16)
        XCTAssertEqual(MemoryLayout<PostUniforms>.size, UniformLayout.postSize)
        XCTAssertEqual(MemoryLayout<PostUniforms>.stride, UniformLayout.postSize)
        XCTAssertEqual(MemoryLayout<PostUniforms>.offset(of: \.row0), 0)
        XCTAssertEqual(MemoryLayout<PostUniforms>.offset(of: \.row1), 16)
        XCTAssertEqual(MemoryLayout<PostUniforms>.offset(of: \.row2), 32)
        XCTAssertEqual(MemoryLayout<PostUniforms>.offset(of: \.row3), 48)
        XCTAssertEqual(MemoryLayout<PostUniforms>.offset(of: \.row4), 64)
        XCTAssertEqual(MemoryLayout<PostUniforms>.offset(of: \.row5), 80)
    }

    func testSceneUniformsCarryPaletteChannels() {
        var preset = VisualizerPreset.default
        preset.palette = PalettePreset.plasmaSunset.palette
        let uniforms = SceneUniforms.make(
            size: SIMD2(1920, 1080),
            time: 1.5,
            preset: preset,
            audio: .zero
        )
        XCTAssertEqual(uniforms.palA.x, preset.palette.a.r, accuracy: 0.0001)
        XCTAssertEqual(uniforms.palB.y, preset.palette.b.g, accuracy: 0.0001)
        XCTAssertEqual(uniforms.palC.z, preset.palette.c.b, accuracy: 0.0001)
        XCTAssertEqual(uniforms.row5.z, preset.palette.saturation, accuracy: 0.0001)
        XCTAssertEqual(uniforms.row0.w, Float(SceneKind.hilbertTorus.rawValue), accuracy: 0.0001)
    }

    func testDisabledGlitchFXZerosDistressUniformsAndKeepsSliderValues() {
        var preset = VisualizerPreset.default
        preset.glitch.glitchFXEnabled = false
        preset.glitch.chromatic = 0.81
        preset.glitch.scanlines = 0.74
        preset.glitch.curvature = 0.66
        preset.glitch.vignette = 0.58
        preset.glitch.vhsTear = 0.91
        preset.glitch.tracking = 0.47
        preset.glitch.blockDisplace = 0.88
        preset.glitch.datamosh = 0.63
        preset.glitch.bitCrush = 0.52
        preset.glitch.dither = 0.44
        preset.glitch.grain = 0.39
        preset.glitch.feedback = 0.31
        preset.glitch.bloom = 0.42
        preset.modulation.glitchTrigger = 0.95
        preset.audioRoutes = [
            ParameterRoute(source: .bass, target: .chromatic, amount: 1, minValue: 0.2, maxValue: 1),
            ParameterRoute(source: .onset, target: .vhsTear, amount: 1, minValue: 0.2, maxValue: 1),
            ParameterRoute(source: .drumPulse, target: .blockDisplace, amount: 1, minValue: 0.2, maxValue: 1)
        ]

        let loud = BandLevels(sub: 0.9, bass: 0.95, mid: 0.7, highMid: 0.6, air: 0.4, onset: 0.92, rms: 0.88, drumPulse: 0.9)
        let uniforms = PostUniforms.make(
            size: SIMD2(1920, 1080),
            time: 2.5,
            preset: preset,
            audio: loud
        )

        XCTAssertEqual(uniforms.row1.z, 0, accuracy: 0.0001, "chromatic stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row1.w, 0, accuracy: 0.0001, "scanlines stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row2.x, 0, accuracy: 0.0001, "curvature stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row2.y, 0, accuracy: 0.0001, "vignette stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row2.z, 0, accuracy: 0.0001, "vhsTear stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row2.w, 0, accuracy: 0.0001, "tracking stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row3.x, 0, accuracy: 0.0001, "blockDisplace stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row3.y, 0, accuracy: 0.0001, "datamosh stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row3.z, 0, accuracy: 0.0001, "bitCrush stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row3.w, 0, accuracy: 0.0001, "dither stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row4.x, 0, accuracy: 0.0001, "grain stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row5.y, 0, accuracy: 0.0001, "glitchTrigger stayed live while Glitch & Tear FX was off")
        XCTAssertEqual(uniforms.row0.w, 0.31, accuracy: 0.0001, "feedback trails should stay independent of the tear toggle")
        XCTAssertEqual(uniforms.row4.y, 0.42, accuracy: 0.0001, "bloom should stay independent of the tear toggle")

        XCTAssertEqual(preset.glitch.chromatic, 0.81, accuracy: 0.0001)
        XCTAssertEqual(preset.glitch.vhsTear, 0.91, accuracy: 0.0001)
        XCTAssertEqual(preset.glitch.blockDisplace, 0.88, accuracy: 0.0001)
        XCTAssertEqual(preset.glitch.grain, 0.39, accuracy: 0.0001)
        XCTAssertEqual(preset.modulatedValue(for: .chromatic, levels: loud), 0, accuracy: 0.0001)
        XCTAssertEqual(preset.modulatedValue(for: .vhsTear, levels: loud), 0, accuracy: 0.0001)
        XCTAssertEqual(preset.modulatedValue(for: .blockDisplace, levels: loud), 0, accuracy: 0.0001)

        preset.glitch.glitchFXEnabled = true
        let restored = PostUniforms.make(
            size: SIMD2(1920, 1080),
            time: 2.5,
            preset: preset,
            audio: loud
        )
        XCTAssertGreaterThan(restored.row1.z, 0.2, "chromatic did not restore after Glitch & Tear FX was turned back on")
        XCTAssertGreaterThan(restored.row2.z, 0.2, "vhsTear did not restore after Glitch & Tear FX was turned back on")
        XCTAssertGreaterThan(restored.row3.x, 0.2, "blockDisplace did not restore after Glitch & Tear FX was turned back on")
        XCTAssertEqual(restored.row4.x, 0.39, accuracy: 0.0001)
        XCTAssertEqual(preset.glitch.chromatic, 0.81, accuracy: 0.0001)
        XCTAssertEqual(preset.glitch.vhsTear, 0.91, accuracy: 0.0001)
        XCTAssertEqual(preset.glitch.blockDisplace, 0.88, accuracy: 0.0001)
    }

    func testLegacyGlitchJSONDefaultsFXEnabled() throws {
        let json = """
        {
          "feedback": 0.28,
          "feedbackZoom": 0.12,
          "feedbackRotate": 0.08,
          "chromatic": 0.22,
          "scanlines": 0.35,
          "curvature": 0.18,
          "vignette": 0.30,
          "vhsTear": 0.16,
          "tracking": 0.12,
          "blockDisplace": 0.10,
          "datamosh": 0.20,
          "bitCrush": 0.08,
          "dither": 0.18,
          "grain": 0.16,
          "bloom": 0.40
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(GlitchParameters.self, from: json)
        XCTAssertTrue(decoded.glitchFXEnabled)
        XCTAssertEqual(decoded.vhsTear, 0.16, accuracy: 0.0001)
    }
}
