import XCTest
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
}
