import Foundation

public enum SceneKind: Int, CaseIterable, Codable, Sendable, Identifiable {
    case hilbertTorus = 0
    case lSystem
    case mandelbulb
    case kaleidoscopeIFS
    case apollonian
    case plasma
    case liquidChrome
    case fractalTunnel
    case mengerCathedral
    case truchetRotozoom
    case ferrofluidOrb
    case shockwaveTerrain
    case laserRibbon
    case cymaticMandala
    case spectrumArena
    case voronoiCrystal
    case solarCore
    case hyperbolicEscher
    case cyberVault
    case hilbertFlythrough

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .hilbertTorus: return "Hilbert Torus Flythrough"
        case .lSystem: return "Organic L-System Flythrough"
        case .mandelbulb: return "Mandelbulb Flythrough"
        case .kaleidoscopeIFS: return "Kaleidoscopic IFS Cathedral"
        case .apollonian: return "Apollonian / Kleinian Lattice"
        case .plasma: return "Domain-Warped 90s Plasma"
        case .liquidChrome: return "Liquid Chrome Metaballs"
        case .fractalTunnel: return "Infinite 90s Fractal Tunnel"
        case .mengerCathedral: return "Menger Sponge Cathedral"
        case .truchetRotozoom: return "Truchet Rotozoom Lattice"
        case .ferrofluidOrb: return "Spiked Ferrofluid Orb"
        case .shockwaveTerrain: return "Shockwave Cyber Terrain"
        case .laserRibbon: return "3D Laser Ribbon"
        case .cymaticMandala: return "Cymatic Ripple Mandala"
        case .spectrumArena: return "Circular 3D Spectrum Arena"
        case .voronoiCrystal: return "Voronoi Crystal Bio-Lattice"
        case .solarCore: return "Solar Flare Plasma Core"
        case .hyperbolicEscher: return "Hyperbolic Escher Kaleidoscope"
        case .cyberVault: return "Cyber Rain Vault"
        case .hilbertFlythrough: return "Hilbert Torus Fly-Through"
        }
    }

    public var badge: String {
        switch self {
        case .hilbertTorus: return "HILBERT"
        case .lSystem: return "L-SYSTEM"
        case .mandelbulb: return "MANDELBULB"
        case .kaleidoscopeIFS: return "IFS"
        case .apollonian: return "APOLLONIAN"
        case .plasma: return "PLASMA"
        case .liquidChrome: return "CHROME"
        case .fractalTunnel: return "TUNNEL"
        case .mengerCathedral: return "MENGER"
        case .truchetRotozoom: return "TRUCHET"
        case .ferrofluidOrb: return "FERRO"
        case .shockwaveTerrain: return "TERRAIN"
        case .laserRibbon: return "LASER"
        case .cymaticMandala: return "CYMATIC"
        case .spectrumArena: return "ARENA"
        case .voronoiCrystal: return "VORONOI"
        case .solarCore: return "SOLAR"
        case .hyperbolicEscher: return "ESCHER"
        case .cyberVault: return "VAULT"
        case .hilbertFlythrough: return "HILBERT-FLY"
        }
    }
}

public struct SceneParameters: Equatable, Codable, Sendable {
    public var scene: SceneKind
    public var cameraSpeed: Float
    public var warpFold: Float
    public var pulsateZoom: Float
    public var glow: Float
    public var foldRecursion: Float
    public var tubeRadius: Float
    public var twist: Float
    public var mandelbulbPower: Float
    public var ifsMode: Float
    public var ferrofluidSpikePulse: Float
    public var ferrofluidCorePulse: Float

    public init(
        scene: SceneKind = .hilbertTorus,
        cameraSpeed: Float = 0.55,
        warpFold: Float = 0.65,
        pulsateZoom: Float = 0.55,
        glow: Float = 0.70,
        foldRecursion: Float = 0.60,
        tubeRadius: Float = 0.45,
        twist: Float = 0.50,
        mandelbulbPower: Float = 8,
        ifsMode: Float = 1,
        ferrofluidSpikePulse: Float = 0.55,
        ferrofluidCorePulse: Float = 0.50
    ) {
        self.scene = scene
        self.cameraSpeed = cameraSpeed
        self.warpFold = warpFold
        self.pulsateZoom = pulsateZoom
        self.glow = glow
        self.foldRecursion = foldRecursion
        self.tubeRadius = tubeRadius
        self.twist = twist
        self.mandelbulbPower = mandelbulbPower
        self.ifsMode = ifsMode
        self.ferrofluidSpikePulse = ferrofluidSpikePulse
        self.ferrofluidCorePulse = ferrofluidCorePulse
    }

    enum CodingKeys: String, CodingKey {
        case scene, cameraSpeed, warpFold, pulsateZoom, glow, foldRecursion
        case tubeRadius, twist, mandelbulbPower, ifsMode
        case ferrofluidSpikePulse, ferrofluidCorePulse
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        scene = try container.decode(SceneKind.self, forKey: .scene)
        cameraSpeed = try container.decode(Float.self, forKey: .cameraSpeed)
        warpFold = try container.decode(Float.self, forKey: .warpFold)
        pulsateZoom = try container.decode(Float.self, forKey: .pulsateZoom)
        glow = try container.decode(Float.self, forKey: .glow)
        foldRecursion = try container.decode(Float.self, forKey: .foldRecursion)
        tubeRadius = try container.decode(Float.self, forKey: .tubeRadius)
        twist = try container.decode(Float.self, forKey: .twist)
        mandelbulbPower = try container.decode(Float.self, forKey: .mandelbulbPower)
        ifsMode = try container.decode(Float.self, forKey: .ifsMode)
        ferrofluidSpikePulse = try container.decodeIfPresent(Float.self, forKey: .ferrofluidSpikePulse) ?? 0.55
        ferrofluidCorePulse = try container.decodeIfPresent(Float.self, forKey: .ferrofluidCorePulse) ?? 0.50
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(scene, forKey: .scene)
        try container.encode(cameraSpeed, forKey: .cameraSpeed)
        try container.encode(warpFold, forKey: .warpFold)
        try container.encode(pulsateZoom, forKey: .pulsateZoom)
        try container.encode(glow, forKey: .glow)
        try container.encode(foldRecursion, forKey: .foldRecursion)
        try container.encode(tubeRadius, forKey: .tubeRadius)
        try container.encode(twist, forKey: .twist)
        try container.encode(mandelbulbPower, forKey: .mandelbulbPower)
        try container.encode(ifsMode, forKey: .ifsMode)
        try container.encode(ferrofluidSpikePulse, forKey: .ferrofluidSpikePulse)
        try container.encode(ferrofluidCorePulse, forKey: .ferrofluidCorePulse)
    }
}

public struct ModulationRouting: Equatable, Codable, Sendable {
    public var warpFold: Float
    public var cameraSpeed: Float
    public var pulsateZoom: Float
    public var paletteCycle: Float
    public var glow: Float
    public var glitchTrigger: Float
    public var sensitivity: Float
    public var smoothing: Float

    public init(
        warpFold: Float = 0.70,
        cameraSpeed: Float = 0.55,
        pulsateZoom: Float = 0.65,
        paletteCycle: Float = 0.50,
        glow: Float = 0.60,
        glitchTrigger: Float = 0.55,
        sensitivity: Float = 1.0,
        smoothing: Float = 0.55
    ) {
        self.warpFold = warpFold
        self.cameraSpeed = cameraSpeed
        self.pulsateZoom = pulsateZoom
        self.paletteCycle = paletteCycle
        self.glow = glow
        self.glitchTrigger = glitchTrigger
        self.sensitivity = sensitivity
        self.smoothing = smoothing
    }
}

public struct GlitchParameters: Equatable, Codable, Sendable {
    /// Master switch for glitch, tear, and distress post effects. Slider values stay stored when this is off.
    public var glitchFXEnabled: Bool
    public var feedback: Float
    public var feedbackZoom: Float
    public var feedbackRotate: Float
    public var chromatic: Float
    public var scanlines: Float
    public var curvature: Float
    public var vignette: Float
    public var vhsTear: Float
    public var tracking: Float
    public var blockDisplace: Float
    public var datamosh: Float
    public var bitCrush: Float
    public var dither: Float
    public var grain: Float
    public var bloom: Float

    public init(
        glitchFXEnabled: Bool = true,
        feedback: Float = 0.28,
        feedbackZoom: Float = 0.12,
        feedbackRotate: Float = 0.08,
        chromatic: Float = 0.22,
        scanlines: Float = 0.35,
        curvature: Float = 0.18,
        vignette: Float = 0.30,
        vhsTear: Float = 0.16,
        tracking: Float = 0.12,
        blockDisplace: Float = 0.10,
        datamosh: Float = 0.20,
        bitCrush: Float = 0.08,
        dither: Float = 0.18,
        grain: Float = 0.16,
        bloom: Float = 0.40
    ) {
        self.glitchFXEnabled = glitchFXEnabled
        self.feedback = feedback
        self.feedbackZoom = feedbackZoom
        self.feedbackRotate = feedbackRotate
        self.chromatic = chromatic
        self.scanlines = scanlines
        self.curvature = curvature
        self.vignette = vignette
        self.vhsTear = vhsTear
        self.tracking = tracking
        self.blockDisplace = blockDisplace
        self.datamosh = datamosh
        self.bitCrush = bitCrush
        self.dither = dither
        self.grain = grain
        self.bloom = bloom
    }

    enum CodingKeys: String, CodingKey {
        case glitchFXEnabled
        case feedback, feedbackZoom, feedbackRotate
        case chromatic, scanlines, curvature, vignette
        case vhsTear, tracking, blockDisplace, datamosh
        case bitCrush, dither, grain, bloom
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        glitchFXEnabled = try container.decodeIfPresent(Bool.self, forKey: .glitchFXEnabled) ?? true
        feedback = try container.decode(Float.self, forKey: .feedback)
        feedbackZoom = try container.decode(Float.self, forKey: .feedbackZoom)
        feedbackRotate = try container.decode(Float.self, forKey: .feedbackRotate)
        chromatic = try container.decode(Float.self, forKey: .chromatic)
        scanlines = try container.decode(Float.self, forKey: .scanlines)
        curvature = try container.decode(Float.self, forKey: .curvature)
        vignette = try container.decode(Float.self, forKey: .vignette)
        vhsTear = try container.decode(Float.self, forKey: .vhsTear)
        tracking = try container.decode(Float.self, forKey: .tracking)
        blockDisplace = try container.decode(Float.self, forKey: .blockDisplace)
        datamosh = try container.decode(Float.self, forKey: .datamosh)
        bitCrush = try container.decode(Float.self, forKey: .bitCrush)
        dither = try container.decode(Float.self, forKey: .dither)
        grain = try container.decode(Float.self, forKey: .grain)
        bloom = try container.decode(Float.self, forKey: .bloom)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(glitchFXEnabled, forKey: .glitchFXEnabled)
        try container.encode(feedback, forKey: .feedback)
        try container.encode(feedbackZoom, forKey: .feedbackZoom)
        try container.encode(feedbackRotate, forKey: .feedbackRotate)
        try container.encode(chromatic, forKey: .chromatic)
        try container.encode(scanlines, forKey: .scanlines)
        try container.encode(curvature, forKey: .curvature)
        try container.encode(vignette, forKey: .vignette)
        try container.encode(vhsTear, forKey: .vhsTear)
        try container.encode(tracking, forKey: .tracking)
        try container.encode(blockDisplace, forKey: .blockDisplace)
        try container.encode(datamosh, forKey: .datamosh)
        try container.encode(bitCrush, forKey: .bitCrush)
        try container.encode(dither, forKey: .dither)
        try container.encode(grain, forKey: .grain)
        try container.encode(bloom, forKey: .bloom)
    }

    /// Copy used for rendering. Distress sliders stay on `self` so re-enabling restores them.
    public func effectiveForPostProcess() -> GlitchParameters {
        guard !glitchFXEnabled else { return self }
        var next = self
        next.chromatic = 0
        next.scanlines = 0
        next.curvature = 0
        next.vignette = 0
        next.vhsTear = 0
        next.tracking = 0
        next.blockDisplace = 0
        next.datamosh = 0
        next.bitCrush = 0
        next.dither = 0
        next.grain = 0
        return next
    }
}

public struct VisualizerPreset: Equatable, Codable, Sendable {
    public var name: String
    public var scene: SceneParameters
    public var palette: CosinePalette
    public var palettePreset: PalettePreset?
    public var modulation: ModulationRouting
    public var glitch: GlitchParameters
    public var aspect: ExportAspect
    public var audioRoutes: [ParameterRoute]
    public var motionDamping: Float
    public var sequencer: SceneSequencerSettings

    public init(
        name: String = "Default",
        scene: SceneParameters = SceneParameters(),
        palette: CosinePalette = PalettePreset.cyberCyanMagenta.palette,
        palettePreset: PalettePreset? = .cyberCyanMagenta,
        modulation: ModulationRouting = ModulationRouting(),
        glitch: GlitchParameters = GlitchParameters(),
        aspect: ExportAspect = .widescreen,
        audioRoutes: [ParameterRoute] = [],
        motionDamping: Float = 0.55,
        sequencer: SceneSequencerSettings = SceneSequencerSettings()
    ) {
        self.name = name
        self.scene = scene
        self.palette = palette
        self.palettePreset = palettePreset
        self.modulation = modulation
        self.glitch = glitch
        self.aspect = aspect
        self.audioRoutes = audioRoutes
        self.motionDamping = motionDamping
        self.sequencer = sequencer
    }

    enum CodingKeys: String, CodingKey {
        case name, scene, palette, palettePreset, modulation, glitch, aspect, audioRoutes
        case motionDamping, sequencer
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        scene = try container.decode(SceneParameters.self, forKey: .scene)
        palette = try container.decode(CosinePalette.self, forKey: .palette)
        palettePreset = try container.decodeIfPresent(PalettePreset.self, forKey: .palettePreset)
        modulation = try container.decode(ModulationRouting.self, forKey: .modulation)
        glitch = try container.decode(GlitchParameters.self, forKey: .glitch)
        aspect = try container.decode(ExportAspect.self, forKey: .aspect)
        audioRoutes = try container.decodeIfPresent([ParameterRoute].self, forKey: .audioRoutes) ?? []
        motionDamping = try container.decodeIfPresent(Float.self, forKey: .motionDamping) ?? 0.55
        sequencer = try container.decodeIfPresent(SceneSequencerSettings.self, forKey: .sequencer) ?? SceneSequencerSettings()
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(name, forKey: .name)
        try container.encode(scene, forKey: .scene)
        try container.encode(palette, forKey: .palette)
        try container.encodeIfPresent(palettePreset, forKey: .palettePreset)
        try container.encode(modulation, forKey: .modulation)
        try container.encode(glitch, forKey: .glitch)
        try container.encode(aspect, forKey: .aspect)
        try container.encode(audioRoutes, forKey: .audioRoutes)
        try container.encode(motionDamping, forKey: .motionDamping)
        try container.encode(sequencer, forKey: .sequencer)
    }

    public func applyingAudioRoutes(_ levels: BandLevels) -> VisualizerPreset {
        var next = self
        for route in audioRoutes where route.enabled {
            switch route.target {
            case .mandelbulbPower:
                next.scene.mandelbulbPower = route.evaluate(base: next.scene.mandelbulbPower, levels: levels)
            case .cameraSpeed:
                next.scene.cameraSpeed = route.evaluate(base: next.scene.cameraSpeed, levels: levels)
            case .warpFold:
                next.scene.warpFold = route.evaluate(base: next.scene.warpFold, levels: levels)
            case .pulsateZoom:
                next.scene.pulsateZoom = route.evaluate(base: next.scene.pulsateZoom, levels: levels)
            case .glow:
                next.scene.glow = route.evaluate(base: next.scene.glow, levels: levels)
            case .foldRecursion:
                next.scene.foldRecursion = route.evaluate(base: next.scene.foldRecursion, levels: levels)
            case .tubeRadius:
                next.scene.tubeRadius = route.evaluate(base: next.scene.tubeRadius, levels: levels)
            case .twist:
                next.scene.twist = route.evaluate(base: next.scene.twist, levels: levels)
            case .paletteCycleSpeed:
                next.palette.cycleSpeed = route.evaluate(base: next.palette.cycleSpeed, levels: levels)
            case .palettePhaseOffset:
                next.palette.phaseOffset = route.evaluate(base: next.palette.phaseOffset, levels: levels)
            case .feedback:
                next.glitch.feedback = route.evaluate(base: next.glitch.feedback, levels: levels)
            case .chromatic:
                next.glitch.chromatic = route.evaluate(base: next.glitch.chromatic, levels: levels)
            case .vhsTear:
                next.glitch.vhsTear = route.evaluate(base: next.glitch.vhsTear, levels: levels)
            case .blockDisplace:
                next.glitch.blockDisplace = route.evaluate(base: next.glitch.blockDisplace, levels: levels)
            case .ferrofluidSpikes:
                next.scene.ferrofluidSpikePulse = route.evaluate(base: next.scene.ferrofluidSpikePulse, levels: levels)
            case .ferrofluidCore:
                next.scene.ferrofluidCorePulse = route.evaluate(base: next.scene.ferrofluidCorePulse, levels: levels)
            }
        }
        return next
    }

    public func modulatedValue(
        for target: ModulationTarget,
        levels: BandLevels,
        applyRoutes: Bool = true,
        respectGlitchFXGate: Bool = true
    ) -> Float {
        let applied = applyRoutes ? applyingAudioRoutes(levels) : self
        switch target {
        case .mandelbulbPower: return applied.scene.mandelbulbPower
        case .cameraSpeed: return applied.scene.cameraSpeed
        case .warpFold: return applied.scene.warpFold
        case .pulsateZoom: return applied.scene.pulsateZoom
        case .glow: return applied.scene.glow
        case .foldRecursion: return applied.scene.foldRecursion
        case .tubeRadius: return applied.scene.tubeRadius
        case .twist: return applied.scene.twist
        case .paletteCycleSpeed: return applied.palette.cycleSpeed
        case .palettePhaseOffset: return applied.palette.phaseOffset
        case .feedback: return applied.glitch.feedback
        case .chromatic:
            return (!respectGlitchFXGate || applied.glitch.glitchFXEnabled) ? applied.glitch.chromatic : 0
        case .vhsTear:
            return (!respectGlitchFXGate || applied.glitch.glitchFXEnabled) ? applied.glitch.vhsTear : 0
        case .blockDisplace:
            return (!respectGlitchFXGate || applied.glitch.glitchFXEnabled) ? applied.glitch.blockDisplace : 0
        case .ferrofluidSpikes: return applied.scene.ferrofluidSpikePulse
        case .ferrofluidCore: return applied.scene.ferrofluidCorePulse
        }
    }

    public static func recommendedGroove(for scene: SceneKind) -> [ParameterRoute] {
        switch scene {
        case .lSystem:
            return [
                ParameterRoute(source: .bass, target: .pulsateZoom, amount: 0.85, minValue: 0.25, maxValue: 1.0, attackMs: 40, releaseMs: 280),
                ParameterRoute(source: .bass, target: .warpFold, amount: 0.7, minValue: 0.2, maxValue: 1.0, attackMs: 50, releaseMs: 320),
                ParameterRoute(source: .drumPulse, target: .twist, amount: 0.8, minValue: 0.15, maxValue: 1.0, attackMs: 20, releaseMs: 220),
                ParameterRoute(source: .mid, target: .palettePhaseOffset, amount: 0.65, minValue: 0.0, maxValue: 1.0, attackMs: 60, releaseMs: 400)
            ]
        case .hilbertFlythrough:
            return [
                ParameterRoute(source: .bass, target: .pulsateZoom, amount: 0.8, minValue: 0.25, maxValue: 1.0, attackMs: 40, releaseMs: 280),
                ParameterRoute(source: .drumPulse, target: .twist, amount: 0.75, minValue: 0.15, maxValue: 1.0, attackMs: 20, releaseMs: 220),
                ParameterRoute(source: .mid, target: .palettePhaseOffset, amount: 0.75, minValue: 0.0, maxValue: 1.0, attackMs: 55, releaseMs: 360),
                ParameterRoute(source: .highMid, target: .glow, amount: 0.7, minValue: 0.35, maxValue: 1.0, attackMs: 30, releaseMs: 240)
            ]
        case .shockwaveTerrain:
            return [
                ParameterRoute(source: .sub, target: .pulsateZoom, amount: 0.9, minValue: 0.3, maxValue: 1.0, attackMs: 35, releaseMs: 260),
                ParameterRoute(source: .bass, target: .warpFold, amount: 0.85, minValue: 0.25, maxValue: 1.0, attackMs: 40, releaseMs: 280),
                ParameterRoute(source: .drumPulse, target: .glow, amount: 0.9, minValue: 0.4, maxValue: 1.0, attackMs: 16, releaseMs: 200),
                ParameterRoute(source: .mid, target: .palettePhaseOffset, amount: 0.7, minValue: 0.0, maxValue: 1.0, attackMs: 55, releaseMs: 360),
                ParameterRoute(source: .highMid, target: .twist, amount: 0.65, minValue: 0.1, maxValue: 1.0, attackMs: 30, releaseMs: 240)
            ]
        case .mengerCathedral:
            return [
                ParameterRoute(source: .sub, target: .warpFold, amount: 0.8, minValue: 0.2, maxValue: 1.0, attackMs: 45, releaseMs: 300),
                ParameterRoute(source: .bass, target: .warpFold, amount: 0.55, minValue: 0.25, maxValue: 1.0, attackMs: 40, releaseMs: 260),
                ParameterRoute(source: .mid, target: .twist, amount: 0.75, minValue: 0.1, maxValue: 1.0, attackMs: 50, releaseMs: 340),
                ParameterRoute(source: .highMid, target: .glow, amount: 0.8, minValue: 0.35, maxValue: 1.0, attackMs: 30, releaseMs: 240),
                ParameterRoute(source: .drumPulse, target: .cameraSpeed, amount: 0.7, minValue: 0.35, maxValue: 1.0, attackMs: 18, releaseMs: 200)
            ]
        case .ferrofluidOrb:
            return [
                ParameterRoute(source: .drumPulse, target: .ferrofluidSpikes, amount: 1.0, minValue: 0.25, maxValue: 1.0, attackMs: 16, releaseMs: 220),
                ParameterRoute(source: .bass, target: .ferrofluidCore, amount: 0.9, minValue: 0.2, maxValue: 1.0, attackMs: 35, releaseMs: 280)
            ]
        default:
            return []
        }
    }

    public static let `default` = VisualizerPreset()

    public func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    public static func decode(from data: Data) throws -> VisualizerPreset {
        try JSONDecoder().decode(VisualizerPreset.self, from: data)
    }
}
