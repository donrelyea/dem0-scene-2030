import XCTest
import simd
@testable import Dem0Core

final class DrumPulseTests: XCTestCase {
    func testPulseAttacksOnHitAndDecaysSmoothly() {
        var engine = DrumPulseEngine()
        let quiet = BandLevels.zero
        let hit = BandLevels(sub: 0.9, bass: 0.95, mid: 0.4, highMid: 0.7, air: 0.2, onset: 0.9, rms: 0.8)
        let dt: Float = 1.0 / 60.0

        _ = engine.step(dt: dt, levels: quiet)
        let launched = engine.step(dt: dt, levels: hit)
        XCTAssertGreaterThan(launched.pulse, 0.5)
        XCTAssertEqual(launched.waveAge0, dt, accuracy: 0.0001)

        var previous: Float = launched.pulse
        for _ in 0..<21 {
            let state = engine.step(dt: dt, levels: quiet)
            XCTAssertLessThanOrEqual(state.pulse, previous + 0.0001)
            previous = state.pulse
        }
        XCTAssertLessThan(previous, launched.pulse * 0.55)
        XCTAssertGreaterThan(previous, 0.05)
    }

    func testShockwaveRingsTravelMonotonicallyAndStayDeterministic() {
        let dt: Float = 1.0 / 60.0
        let hit = BandLevels(sub: 0.8, bass: 0.9, mid: 0.3, highMid: 0.6, air: 0.2, onset: 0.85, rms: 0.7)
        let quiet = BandLevels.zero

        var live = DrumPulseEngine()
        var export = DrumPulseEngine()
        var ages: [Float] = []

        for frame in 0..<24 {
            let levels = (frame == 0 || frame == 8 || frame == 16) ? hit : quiet
            let a = live.step(dt: dt, levels: levels)
            let b = export.step(dt: dt, levels: levels)
            XCTAssertEqual(a.pulse, b.pulse, accuracy: 0.00001)
            XCTAssertEqual(a.waveAge0, b.waveAge0, accuracy: 0.00001)
            XCTAssertEqual(a.waveAge1, b.waveAge1, accuracy: 0.00001)
            XCTAssertEqual(a.waveAge2, b.waveAge2, accuracy: 0.00001)
            let hitFrame = frame == 0 || frame == 8 || frame == 16
            if hitFrame {
                let launchedAge: Float
                switch frame {
                case 0: launchedAge = a.waveAge0
                case 8: launchedAge = a.waveAge1
                default: launchedAge = a.waveAge2
                }
                XCTAssertEqual(launchedAge, dt, accuracy: 0.0001, "Hit frame \(frame) should relaunch its ring at dt")
            }
            if frame > 0 && !hitFrame {
                XCTAssertGreaterThanOrEqual(a.waveAge0, ages[0])
                XCTAssertGreaterThanOrEqual(a.waveAge1, ages[1])
                XCTAssertGreaterThanOrEqual(a.waveAge2, ages[2])
                XCTAssertEqual(a.waveAge0 - ages[0], dt, accuracy: 0.0001)
                XCTAssertEqual(a.waveAge1 - ages[1], dt, accuracy: 0.0001)
                XCTAssertEqual(a.waveAge2 - ages[2], dt, accuracy: 0.0001)
            }
            ages = [a.waveAge0, a.waveAge1, a.waveAge2]
        }

        XCTAssertLessThan(ages[0], 1.0)
        XCTAssertLessThan(ages[1], 1.0)
        XCTAssertLessThan(ages[2], 1.0)
        XCTAssertNotEqual(ages[0], ages[1], accuracy: 0.0001)
    }

    func testMotionEngineResetsDrumStateForExportParity() {
        let engine = VisualMotionEngine()
        var preset = VisualizerPreset.default
        let hit = BandLevels(sub: 0.9, bass: 0.95, mid: 0.4, highMid: 0.6, air: 0.2, onset: 0.9, rms: 0.8)
        let dt: Float = 1.0 / 60.0
        engine.reset(preset: preset)
        engine.step(dt: dt, preset: preset, audio: .zero)
        engine.step(dt: dt, preset: preset, audio: hit)
        XCTAssertGreaterThan(engine.drums.pulse, 0.4)

        engine.reset(preset: preset)
        XCTAssertEqual(engine.drums.pulse, 0, accuracy: 0.0001)
        XCTAssertGreaterThan(engine.drums.waveAge0, 4)

        let uniforms = SceneUniforms.make(
            size: SIMD2(320, 180),
            time: 0,
            preset: preset,
            audio: hit,
            drums: DrumPulseState(pulse: 0.8, waveAge0: 0.2, waveAge1: 0.5, waveAge2: 1.1)
        )
        XCTAssertEqual(uniforms.row9.x, Float(0.8), accuracy: 0.0001)
        XCTAssertEqual(uniforms.row9.y, Float(0.2), accuracy: 0.0001)
        XCTAssertEqual(MemoryLayout<SceneUniforms>.stride, 304)
        XCTAssertEqual(UniformLayout.sceneSize, 304)
    }
}
