import Foundation
import simd

/// Shared scene uniform buffer. Every field is packed into 16-byte `float4`
/// rows so Swift and Metal agree on offsets with no hidden padding.
public struct SceneUniforms {
    public var palA: SIMD4<Float>
    public var palB: SIMD4<Float>
    public var palC: SIMD4<Float>
    public var palD: SIMD4<Float>
    /// resolution.xy, time, sceneIndex
    public var row0: SIMD4<Float>
    /// cameraSpeed, warp, pulsate, glow
    public var row1: SIMD4<Float>
    /// fold, tubeRadius, twist, power
    public var row2: SIMD4<Float>
    /// ifsMode, audioSub, audioBass, audioMid
    public var row3: SIMD4<Float>
    /// audioHigh, audioAir, onset, palCycle
    public var row4: SIMD4<Float>
    /// palPhase, palFreq, saturation, contrast
    public var row5: SIMD4<Float>
    /// gamma, audioColorShift, modWarp, modCamera
    public var row6: SIMD4<Float>
    /// modPulse, modPalette, modGlow, cameraPhase
    public var row7: SIMD4<Float>
    /// palettePhase, crossfade, outgoingScene, pad
    public var row8: SIMD4<Float>
    /// drumPulse, waveAge0, waveAge1, waveAge2
    public var row9: SIMD4<Float>
    /// ferrofluidSpikePulse, ferrofluidCorePulse, pad, pad
    public var row10: SIMD4<Float>
    /// spectrum bands 0-3
    public var row11: SIMD4<Float>
    /// spectrum bands 4-7
    public var row12: SIMD4<Float>
    /// spectrum bands 8-11
    public var row13: SIMD4<Float>
    /// spectrum bands 12-15
    public var row14: SIMD4<Float>

    public init(
        palA: SIMD4<Float> = .zero,
        palB: SIMD4<Float> = .zero,
        palC: SIMD4<Float> = .zero,
        palD: SIMD4<Float> = .zero,
        row0: SIMD4<Float> = .zero,
        row1: SIMD4<Float> = .zero,
        row2: SIMD4<Float> = .zero,
        row3: SIMD4<Float> = .zero,
        row4: SIMD4<Float> = .zero,
        row5: SIMD4<Float> = .zero,
        row6: SIMD4<Float> = .zero,
        row7: SIMD4<Float> = .zero,
        row8: SIMD4<Float> = .zero,
        row9: SIMD4<Float> = .zero,
        row10: SIMD4<Float> = .zero,
        row11: SIMD4<Float> = .zero,
        row12: SIMD4<Float> = .zero,
        row13: SIMD4<Float> = .zero,
        row14: SIMD4<Float> = .zero
    ) {
        self.palA = palA
        self.palB = palB
        self.palC = palC
        self.palD = palD
        self.row0 = row0
        self.row1 = row1
        self.row2 = row2
        self.row3 = row3
        self.row4 = row4
        self.row5 = row5
        self.row6 = row6
        self.row7 = row7
        self.row8 = row8
        self.row9 = row9
        self.row10 = row10
        self.row11 = row11
        self.row12 = row12
        self.row13 = row13
        self.row14 = row14
    }

    public static func make(
        size: SIMD2<Float>,
        time: Float,
        preset: VisualizerPreset,
        audio: BandLevels,
        phases: MotionPhases? = nil,
        blend: SceneBlendState? = nil,
        drums: DrumPulseState? = nil,
        applyRoutes: Bool = true
    ) -> SceneUniforms {
        let preset = applyRoutes ? preset.applyingAudioRoutes(audio) : preset
        let phases = phases ?? MotionPhases(
            cameraPhase: time * (0.35 + preset.scene.cameraSpeed),
            palettePhase: time * preset.palette.cycleSpeed,
            elapsed: time
        )
        let blend = blend ?? SceneBlendState(current: preset.scene.scene)
        let drums = drums ?? DrumPulseState(pulse: audio.drumPulse)
        let p = preset.palette
        let s = preset.scene
        let m = preset.modulation
        return SceneUniforms(
            palA: SIMD4(p.a.r, p.a.g, p.a.b, 1),
            palB: SIMD4(p.b.r, p.b.g, p.b.b, 1),
            palC: SIMD4(p.c.r, p.c.g, p.c.b, 1),
            palD: SIMD4(p.d.r, p.d.g, p.d.b, 1),
            row0: SIMD4(size.x, size.y, time, Float(blend.current.rawValue)),
            row1: SIMD4(s.cameraSpeed, s.warpFold, s.pulsateZoom, s.glow),
            row2: SIMD4(s.foldRecursion, s.tubeRadius, s.twist, s.mandelbulbPower),
            row3: SIMD4(s.ifsMode, audio.sub, audio.bass, audio.mid),
            row4: SIMD4(audio.highMid, audio.air, audio.onset, p.cycleSpeed),
            row5: SIMD4(p.phaseOffset, p.gradientFrequency, p.saturation, p.contrast),
            row6: SIMD4(p.gamma, p.audioColorShift, m.warpFold, m.cameraSpeed),
            row7: SIMD4(m.pulsateZoom, m.paletteCycle, m.glow, phases.cameraPhase),
            row8: SIMD4(phases.palettePhase, blend.blend, Float(blend.outgoing.rawValue), 0),
            row9: SIMD4(drums.pulse, drums.waveAge0, drums.waveAge1, drums.waveAge2),
            row10: SIMD4(s.ferrofluidSpikePulse, s.ferrofluidCorePulse, 0, 0),
            row11: SIMD4(audio.spectrum[0], audio.spectrum[1], audio.spectrum[2], audio.spectrum[3]),
            row12: SIMD4(audio.spectrum[4], audio.spectrum[5], audio.spectrum[6], audio.spectrum[7]),
            row13: SIMD4(audio.spectrum[8], audio.spectrum[9], audio.spectrum[10], audio.spectrum[11]),
            row14: SIMD4(audio.spectrum[12], audio.spectrum[13], audio.spectrum[14], audio.spectrum[15])
        )
    }
}

/// Shared post-process uniform buffer, packed as 16-byte `float4` rows.
public struct PostUniforms {
    /// resolution.xy, time, feedback
    public var row0: SIMD4<Float>
    /// feedbackZoom, feedbackRotate, chromatic, scanlines
    public var row1: SIMD4<Float>
    /// curvature, vignette, vhsTear, tracking
    public var row2: SIMD4<Float>
    /// blockDisplace, datamosh, bitCrush, dither
    public var row3: SIMD4<Float>
    /// grain, bloom, onset, audioBass
    public var row4: SIMD4<Float>
    /// audioAir, glitchTrigger, pad, pad
    public var row5: SIMD4<Float>

    public init(
        row0: SIMD4<Float> = .zero,
        row1: SIMD4<Float> = .zero,
        row2: SIMD4<Float> = .zero,
        row3: SIMD4<Float> = .zero,
        row4: SIMD4<Float> = .zero,
        row5: SIMD4<Float> = .zero
    ) {
        self.row0 = row0
        self.row1 = row1
        self.row2 = row2
        self.row3 = row3
        self.row4 = row4
        self.row5 = row5
    }

    public static func make(
        size: SIMD2<Float>,
        time: Float,
        preset: VisualizerPreset,
        audio: BandLevels,
        applyRoutes: Bool = true
    ) -> PostUniforms {
        let preset = applyRoutes ? preset.applyingAudioRoutes(audio) : preset
        let g = preset.glitch.effectiveForPostProcess()
        let glitchTrigger = preset.glitch.glitchFXEnabled ? preset.modulation.glitchTrigger : 0
        return PostUniforms(
            row0: SIMD4(size.x, size.y, time, g.feedback),
            row1: SIMD4(g.feedbackZoom, g.feedbackRotate, g.chromatic, g.scanlines),
            row2: SIMD4(g.curvature, g.vignette, g.vhsTear, g.tracking),
            row3: SIMD4(g.blockDisplace, g.datamosh, g.bitCrush, g.dither),
            row4: SIMD4(g.grain, g.bloom, audio.onset, audio.bass),
            row5: SIMD4(audio.air, glitchTrigger, 0, 0)
        )
    }
}

public enum UniformLayout {
    public static let sceneSize = 304
    public static let postSize = 96

    public static let sceneOffsets: [(String, Int)] = [
        ("palA", 0), ("palB", 16), ("palC", 32), ("palD", 48),
        ("row0", 64), ("row1", 80), ("row2", 96), ("row3", 112),
        ("row4", 128), ("row5", 144),         ("row6", 160), ("row7", 176), ("row8", 192), ("row9", 208), ("row10", 224),
        ("row11", 240), ("row12", 256), ("row13", 272), ("row14", 288)
    ]

    public static let postOffsets: [(String, Int)] = [
        ("row0", 0), ("row1", 16), ("row2", 32),
        ("row3", 48), ("row4", 64), ("row5", 80)
    ]
}
