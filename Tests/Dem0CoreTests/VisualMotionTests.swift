import XCTest
@testable import Dem0Core

final class VisualMotionTests: XCTestCase {
    func testCameraPhaseDoesNotJumpWhenSpeedChangesAtSixtySeconds() {
        let engine = VisualMotionEngine()
        var preset = VisualizerPreset.default
        preset.scene.cameraSpeed = 0.4
        engine.reset(preset: preset)

        let dt: Float = 1.0 / 60.0
        let frames = 60 * 60
        for _ in 0..<frames {
            engine.step(dt: dt, preset: preset, audio: .zero)
        }
        let before = engine.phases.cameraPhase
        preset.scene.cameraSpeed = 1.0
        engine.step(dt: dt, preset: preset, audio: .zero)
        let after = engine.phases.cameraPhase
        let expected: Float = dt * (0.35 + 1.0)
        XCTAssertEqual(after - before, expected, accuracy: 0.0002)
        XCTAssertLessThan(after - before, 0.05, "A speed change teleported camera phase")

        let jumped: Float = 60 * (0.35 + 1.0)
        XCTAssertGreaterThan(abs(jumped - after), 10, "Phase still looks like time * speed")
    }

    func testEnvelopeAndSlewAreDeterministicAndLimited() {
        var preset = VisualizerPreset.default
        preset.scene.mandelbulbPower = 8
        preset.motionDamping = 0.55
        preset.audioRoutes = [.mandelbulbDBDuck()]

        let quiet = BandLevels.zero
        let loud = BandLevels(sub: 0.8, bass: 0.8, mid: 0.5, highMid: 0.3, air: 0.2, onset: 0.4, rms: 1)
        let dt: Float = 1.0 / 60.0

        var a = RouteSmoother()
        var b = RouteSmoother()
        var lastA: Float = 8
        var lastB: Float = 8
        for i in 0..<30 {
            let levels = i < 10 ? quiet : loud
            lastA = a.apply(preset: preset, levels: levels, dt: dt).scene.mandelbulbPower
            lastB = b.apply(preset: preset, levels: levels, dt: dt).scene.mandelbulbPower
            XCTAssertEqual(lastA, lastB, accuracy: 0.00001)
        }

        var smoother = RouteSmoother()
        _ = smoother.apply(preset: preset, levels: quiet, dt: dt)
        let afterQuiet = smoother.apply(preset: preset, levels: quiet, dt: dt).scene.mandelbulbPower
        let afterSpike = smoother.apply(preset: preset, levels: loud, dt: dt).scene.mandelbulbPower
        XCTAssertLessThan(abs(afterSpike - afterQuiet), 0.35, "Structural power rewrote itself in one frame")
        XCTAssertGreaterThan(afterQuiet, 7.5)
    }

    func testCrossfadeAndAutoCycleAdvanceScenes() {
        let engine = VisualMotionEngine()
        var preset = VisualizerPreset.default
        preset.scene.scene = .hilbertTorus
        preset.sequencer.crossfadeSeconds = 1.0
        preset.sequencer.autoCycle = true
        preset.sequencer.intervalSeconds = 8
        preset.sequencer.sceneList = [.hilbertTorus, .plasma, .liquidChrome]
        engine.reset(preset: preset)

        preset.scene.scene = .plasma
        engine.step(dt: 1.0 / 60.0, preset: preset, audio: .zero)
        XCTAssertTrue(engine.blend.isTransitioning)
        XCTAssertEqual(engine.blend.outgoing, .hilbertTorus)
        XCTAssertEqual(engine.blend.current, .plasma)
        XCTAssertLessThan(engine.blend.blend, 0.1)

        for _ in 0..<70 {
            engine.step(dt: 1.0 / 60.0, preset: preset, audio: .zero)
        }
        XCTAssertFalse(engine.blend.isTransitioning)
        XCTAssertEqual(engine.blend.current, .plasma)
        XCTAssertEqual(engine.blend.blend, 1, accuracy: 0.001)

        for _ in 0..<(8 * 60 + 2) {
            let applied = engine.step(dt: 1.0 / 60.0, preset: preset, audio: .zero)
            preset.scene.scene = applied.scene.scene
        }
        XCTAssertEqual(engine.blend.current, .liquidChrome)
    }

    func testCrossfadeFirstFrameStaysOnOutgoingSceneAndProgressIsMonotonic() {
        let engine = VisualMotionEngine()
        var preset = VisualizerPreset.default
        preset.scene.scene = .plasma
        preset.sequencer.crossfadeSeconds = 1.0
        preset.sequencer.autoCycle = false
        engine.reset(preset: preset)

        preset.scene.scene = .mandelbulb
        engine.step(dt: 1.0 / 60.0, preset: preset, audio: .zero)
        XCTAssertEqual(engine.blend.outgoing, .plasma)
        XCTAssertEqual(engine.blend.current, .mandelbulb)
        XCTAssertEqual(engine.blend.blend, 0, accuracy: 0.0001)

        // A stale host preset still naming the outgoing scene must not reverse the fade.
        preset.scene.scene = .plasma
        engine.step(dt: 1.0 / 60.0, preset: preset, audio: .zero)
        XCTAssertEqual(engine.blend.outgoing, .plasma)
        XCTAssertEqual(engine.blend.current, .mandelbulb)
        XCTAssertGreaterThan(engine.blend.blend, 0)

        var previous = engine.blend.blend
        preset.scene.scene = .mandelbulb
        for _ in 0..<70 {
            engine.step(dt: 1.0 / 60.0, preset: preset, audio: .zero)
            if engine.blend.isTransitioning {
                XCTAssertGreaterThanOrEqual(engine.blend.blend, previous - 0.0001)
                previous = engine.blend.blend
            }
        }
        XCTAssertFalse(engine.blend.isTransitioning)
        XCTAssertEqual(engine.blend.current, .mandelbulb)
        XCTAssertEqual(engine.blend.blend, 1, accuracy: 0.001)
    }
}
