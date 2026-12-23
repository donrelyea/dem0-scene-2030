import Foundation

public enum SceneKind: Int, CaseIterable, Codable, Sendable, Identifiable {
    case hilbertTorus = 0
    case lSystem
    case mandelbulb
    case kaleidoscopeIFS
    case apollonian
    case plasma

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .hilbertTorus: return "Hilbert Torus Flythrough"
        case .lSystem: return "Organic L-System Flythrough"
        case .mandelbulb: return "Mandelbulb Flythrough"
        case .kaleidoscopeIFS: return "Kaleidoscopic IFS Cathedral"
        case .apollonian: return "Apollonian / Kleinian Lattice"
        case .plasma: return "Domain-Warped 90s Plasma"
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
        ifsMode: Float = 1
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
}

public struct VisualizerPreset: Equatable, Codable, Sendable {
    public var name: String
    public var scene: SceneParameters
    public var palette: CosinePalette
    public var palettePreset: PalettePreset?
    public var modulation: ModulationRouting
    public var glitch: GlitchParameters
    public var aspect: ExportAspect

    public init(
        name: String = "Default",
        scene: SceneParameters = SceneParameters(),
        palette: CosinePalette = PalettePreset.cyberCyanMagenta.palette,
        palettePreset: PalettePreset? = .cyberCyanMagenta,
        modulation: ModulationRouting = ModulationRouting(),
        glitch: GlitchParameters = GlitchParameters(),
        aspect: ExportAspect = .widescreen
    ) {
        self.name = name
        self.scene = scene
        self.palette = palette
        self.palettePreset = palettePreset
        self.modulation = modulation
        self.glitch = glitch
        self.aspect = aspect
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
