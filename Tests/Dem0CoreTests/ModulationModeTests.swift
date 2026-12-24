import XCTest
@testable import Dem0Core

final class ModulationModeTests: XCTestCase {
    func testLegacyRouteJSONDecodesAsDirect() throws {
        let route = ParameterRoute(
            source: .bass,
            target: .twist,
            amount: 0.8,
            mode: .additive,
            driftRate: 0.7
        )
        let data = try JSONEncoder().encode(route)
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        object.removeValue(forKey: "mode")
        object.removeValue(forKey: "driftRate")
        let stripped = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(ParameterRoute.self, from: stripped)
        XCTAssertEqual(decoded.mode, .direct)
        XCTAssertEqual(decoded.driftRate, 0.40, accuracy: 0.0001)
        XCTAssertEqual(decoded.target, .twist)
    }

    func testAdditiveTwistDriftsUpAndSubtractiveDriftsDown() {
        let dt: Float = 1.0 / 60.0
        let loud = BandLevels(sub: 0.8, bass: 0.9, mid: 0.6, highMid: 0.4, air: 0.3, onset: 0.2, rms: 0.8)

        var additivePreset = VisualizerPreset.default
        additivePreset.scene.twist = 0.40
        additivePreset.motionDamping = 0
        additivePreset.audioRoutes = [
            ParameterRoute(
                source: .bass,
                target: .twist,
                amount: 1,
                minValue: 0,
                maxValue: 1,
                attackMs: 10,
                releaseMs: 50,
                mode: .additive,
                driftRate: 0.8
            )
        ]

        var subtractivePreset = additivePreset
        subtractivePreset.audioRoutes[0].mode = .subtractive

        var additive = RouteSmoother()
        var subtractive = RouteSmoother()
        var lastAdd: Float = additivePreset.scene.twist
        var lastSub: Float = subtractivePreset.scene.twist
        for _ in 0..<24 {
            let add = additive.apply(preset: additivePreset, levels: loud, dt: dt).scene.twist
            let sub = subtractive.apply(preset: subtractivePreset, levels: loud, dt: dt).scene.twist
            XCTAssertGreaterThan(add, lastAdd - 0.00001, "Additive twist should keep drifting upward")
            XCTAssertLessThan(sub, lastSub + 0.00001, "Subtractive twist should keep drifting downward")
            XCTAssertTrue(add.isFinite && sub.isFinite)
            lastAdd = add
            lastSub = sub
        }
        XCTAssertGreaterThan(lastAdd, 0.40)
        XCTAssertLessThan(lastSub, 0.40)
    }

    func testAdditivePowerPingPongsInsideSafeRangeForAThousandFrames() {
        let dt: Float = 1.0 / 60.0
        let loud = BandLevels(sub: 1, bass: 1, mid: 1, highMid: 1, air: 1, onset: 1, rms: 1)
        var preset = VisualizerPreset.default
        preset.scene.mandelbulbPower = 8
        preset.motionDamping = 0.2
        preset.audioRoutes = [
            ParameterRoute(
                source: .loudnessDB,
                target: .mandelbulbPower,
                amount: 1,
                minValue: 6.5,
                maxValue: 8.5,
                attackMs: 10,
                releaseMs: 40,
                mode: .additive,
                driftRate: 1.6
            )
        ]

        var smoother = RouteSmoother()
        var sawRise = false
        var previous: Float = 8
        for frame in 0..<1000 {
            let power = smoother.apply(preset: preset, levels: loud, dt: dt).scene.mandelbulbPower
            XCTAssertTrue(power.isFinite, "Power became NaN at frame \(frame)")
            XCTAssertGreaterThanOrEqual(power, 6.5 - 0.001)
            XCTAssertLessThanOrEqual(power, 8.5 + 0.001)
            if frame < 20 && power > previous + 0.00001 {
                sawRise = true
            }
            previous = power
        }
        XCTAssertTrue(sawRise, "Additive power never drifted upward before the safe reverse")
    }

    func testAdditiveAndSubtractiveMatchAcrossLiveAndExportSteppers() {
        let dt: Float = 1.0 / 60.0
        var preset = VisualizerPreset.default
        preset.scene.twist = 0.5
        preset.scene.mandelbulbPower = 8
        preset.palette.phaseOffset = 0.2
        preset.audioRoutes = [
            ParameterRoute(source: .bass, target: .twist, amount: 0.9, mode: .additive, driftRate: 0.55),
            ParameterRoute(
                source: .loudnessDB,
                target: .mandelbulbPower,
                amount: 1,
                minValue: 6,
                maxValue: 10,
                mode: .subtractive,
                driftRate: 0.7
            ),
            ParameterRoute(source: .mid, target: .palettePhaseOffset, amount: 0.6, mode: .additive, driftRate: 0.4)
        ]
        let audio = BandLevels(sub: 0.5, bass: 0.7, mid: 0.4, highMid: 0.3, air: 0.2, onset: 0.3, rms: 0.6)

        let live = VisualMotionEngine()
        let export = VisualMotionEngine()
        live.reset(preset: preset)
        export.reset(preset: preset)

        for _ in 0..<90 {
            let a = live.step(dt: dt, preset: preset, audio: audio)
            let b = export.step(dt: dt, preset: preset, audio: audio)
            XCTAssertEqual(a.scene.twist, b.scene.twist, accuracy: 0.00001)
            XCTAssertEqual(a.scene.mandelbulbPower, b.scene.mandelbulbPower, accuracy: 0.00001)
            XCTAssertEqual(a.palette.phaseOffset, b.palette.phaseOffset, accuracy: 0.00001)
        }

        live.reset(preset: preset)
        let replay = live.step(dt: dt, preset: preset, audio: audio)
        export.reset(preset: preset)
        let fresh = export.step(dt: dt, preset: preset, audio: audio)
        XCTAssertEqual(replay.scene.twist, fresh.scene.twist, accuracy: 0.00001)
        XCTAssertEqual(replay.scene.mandelbulbPower, fresh.scene.mandelbulbPower, accuracy: 0.00001)
    }
}
