import Foundation
import simd
import Dem0Core

struct SceneUniforms {
    var palA: SIMD4<Float>
    var palB: SIMD4<Float>
    var palC: SIMD4<Float>
    var palD: SIMD4<Float>
    var resolution: SIMD2<Float>
    var time: Float
    var sceneIndex: Float
    var cameraSpeed: Float
    var warp: Float
    var pulsate: Float
    var glow: Float
    var fold: Float
    var tubeRadius: Float
    var twist: Float
    var power: Float
    var ifsMode: Float
    var audioSub: Float
    var audioBass: Float
    var audioMid: Float
    var audioHigh: Float
    var audioAir: Float
    var onset: Float
    var palCycle: Float
    var palPhase: Float
    var palFreq: Float
    var saturation: Float
    var contrast: Float
    var gamma: Float
    var audioColorShift: Float
    var modWarp: Float
    var modCamera: Float
    var modPulse: Float
    var modPalette: Float
    var modGlow: Float
    var pad0: Float
    var pad1: Float
    var pad2: Float

    static func make(
        size: SIMD2<Float>,
        time: Float,
        preset: VisualizerPreset,
        audio: BandLevels
    ) -> SceneUniforms {
        let p = preset.palette
        let s = preset.scene
        let m = preset.modulation
        return SceneUniforms(
            palA: SIMD4(p.a.r, p.a.g, p.a.b, 0),
            palB: SIMD4(p.b.r, p.b.g, p.b.b, 0),
            palC: SIMD4(p.c.r, p.c.g, p.c.b, 0),
            palD: SIMD4(p.d.r, p.d.g, p.d.b, 0),
            resolution: size,
            time: time,
            sceneIndex: Float(s.scene.rawValue),
            cameraSpeed: s.cameraSpeed,
            warp: s.warpFold,
            pulsate: s.pulsateZoom,
            glow: s.glow,
            fold: s.foldRecursion,
            tubeRadius: s.tubeRadius,
            twist: s.twist,
            power: s.mandelbulbPower,
            ifsMode: s.ifsMode,
            audioSub: audio.sub,
            audioBass: audio.bass,
            audioMid: audio.mid,
            audioHigh: audio.highMid,
            audioAir: audio.air,
            onset: audio.onset,
            palCycle: p.cycleSpeed,
            palPhase: p.phaseOffset,
            palFreq: p.gradientFrequency,
            saturation: p.saturation,
            contrast: p.contrast,
            gamma: p.gamma,
            audioColorShift: p.audioColorShift,
            modWarp: m.warpFold,
            modCamera: m.cameraSpeed,
            modPulse: m.pulsateZoom,
            modPalette: m.paletteCycle,
            modGlow: m.glow,
            pad0: 0,
            pad1: 0,
            pad2: 0
        )
    }
}

struct PostUniforms {
    var resolution: SIMD2<Float>
    var time: Float
    var feedback: Float
    var feedbackZoom: Float
    var feedbackRotate: Float
    var chromatic: Float
    var scanlines: Float
    var curvature: Float
    var vignette: Float
    var vhsTear: Float
    var tracking: Float
    var blockDisplace: Float
    var datamosh: Float
    var bitCrush: Float
    var dither: Float
    var grain: Float
    var bloom: Float
    var onset: Float
    var audioBass: Float
    var audioAir: Float
    var glitchTrigger: Float
    var pad0: Float
    var pad1: Float

    static func make(
        size: SIMD2<Float>,
        time: Float,
        preset: VisualizerPreset,
        audio: BandLevels
    ) -> PostUniforms {
        let g = preset.glitch
        return PostUniforms(
            resolution: size,
            time: time,
            feedback: g.feedback,
            feedbackZoom: g.feedbackZoom,
            feedbackRotate: g.feedbackRotate,
            chromatic: g.chromatic,
            scanlines: g.scanlines,
            curvature: g.curvature,
            vignette: g.vignette,
            vhsTear: g.vhsTear,
            tracking: g.tracking,
            blockDisplace: g.blockDisplace,
            datamosh: g.datamosh,
            bitCrush: g.bitCrush,
            dither: g.dither,
            grain: g.grain,
            bloom: g.bloom,
            onset: audio.onset,
            audioBass: audio.bass,
            audioAir: audio.air,
            glitchTrigger: preset.modulation.glitchTrigger,
            pad0: 0,
            pad1: 0
        )
    }
}
