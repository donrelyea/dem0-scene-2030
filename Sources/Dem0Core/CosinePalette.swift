import Foundation

public struct RGB: Equatable, Codable, Sendable {
    public var r: Float
    public var g: Float
    public var b: Float

    public init(_ r: Float, _ g: Float, _ b: Float) {
        self.r = r
        self.g = g
        self.b = b
    }

    public var array: [Float] { [r, g, b] }

    public func clamped() -> RGB {
        RGB(clamp01(r), clamp01(g), clamp01(b))
    }
}

public struct CosinePalette: Equatable, Codable, Sendable {
    public var a: RGB
    public var b: RGB
    public var c: RGB
    public var d: RGB
    public var cycleSpeed: Float
    public var phaseOffset: Float
    public var gradientFrequency: Float
    public var saturation: Float
    public var contrast: Float
    public var gamma: Float
    public var audioColorShift: Float

    public init(
        a: RGB,
        b: RGB,
        c: RGB,
        d: RGB,
        cycleSpeed: Float = 0.12,
        phaseOffset: Float = 0,
        gradientFrequency: Float = 1,
        saturation: Float = 1,
        contrast: Float = 1,
        gamma: Float = 1,
        audioColorShift: Float = 0.35
    ) {
        self.a = a
        self.b = b
        self.c = c
        self.d = d
        self.cycleSpeed = cycleSpeed
        self.phaseOffset = phaseOffset
        self.gradientFrequency = gradientFrequency
        self.saturation = saturation
        self.contrast = contrast
        self.gamma = gamma
        self.audioColorShift = audioColorShift
    }

    /// Iñigo Quilez cosine palette: col(t) = a + b * cos(2π (c t + d))
    public func color(at t: Float, time: Float = 0, audioEnergy: Float = 0) -> RGB {
        let phase = phaseOffset + time * cycleSpeed + audioEnergy * audioColorShift
        let tt = t * gradientFrequency + phase
        var col = RGB(
            a.r + b.r * cos(2 * Float.pi * (c.r * tt + d.r)),
            a.g + b.g * cos(2 * Float.pi * (c.g * tt + d.g)),
            a.b + b.b * cos(2 * Float.pi * (c.b * tt + d.b))
        )
        col = applySaturation(col, saturation)
        col = applyContrast(col, contrast)
        let g = max(gamma, 0.05)
        col = RGB(
            pow(max(col.r, 0), 1 / g),
            pow(max(col.g, 0), 1 / g),
            pow(max(col.b, 0), 1 / g)
        )
        return col.clamped()
    }

    public func previewStrip(samples: Int = 64, time: Float = 0) -> [RGB] {
        (0..<samples).map { i in
            color(at: Float(i) / Float(max(samples - 1, 1)), time: time)
        }
    }
}

private func applySaturation(_ c: RGB, _ s: Float) -> RGB {
    let l = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
    return RGB(
        l + (c.r - l) * s,
        l + (c.g - l) * s,
        l + (c.b - l) * s
    )
}

private func applyContrast(_ c: RGB, _ k: Float) -> RGB {
    RGB(
        (c.r - 0.5) * k + 0.5,
        (c.g - 0.5) * k + 0.5,
        (c.b - 0.5) * k + 0.5
    )
}

public enum PalettePreset: String, CaseIterable, Codable, Sendable, Identifiable {
    case amigaNeon = "Amiga Neon"
    case phosphorAmber = "Phosphor Amber"
    case cyberCyanMagenta = "Cyber Cyan/Magenta"
    case acidThermal = "Acid Thermal"
    case crtGreen = "CRT Monochrome Green"
    case solarizedGold = "Solarized Gold"
    case ultravioletVoid = "Ultraviolet Void"
    case plasmaSunset = "Plasma Sunset"
    case amigaCopper = "Amiga Copper"
    case electricNeon = "Electric Neon"
    case bioluminescentReef = "Bioluminescent Reef"
    case iridescentOil = "Iridescent Oil Slick"
    case synthwaveHorizon = "Synthwave Horizon"
    case prismaticCycle = "Prismatic Cycle"
    case moltenAurora = "Molten Aurora"
    case vaporwaveChrome = "Vaporwave Chrome"

    public var id: String { rawValue }

    public var palette: CosinePalette {
        switch self {
        case .amigaNeon:
            return CosinePalette(
                a: RGB(0.50, 0.50, 0.50),
                b: RGB(0.50, 0.50, 0.50),
                c: RGB(1.00, 1.00, 1.00),
                d: RGB(0.00, 0.33, 0.67)
            )
        case .phosphorAmber:
            return CosinePalette(
                a: RGB(0.45, 0.28, 0.05),
                b: RGB(0.50, 0.35, 0.10),
                c: RGB(1.00, 0.80, 0.40),
                d: RGB(0.00, 0.10, 0.20),
                saturation: 0.85,
                gamma: 1.1
            )
        case .cyberCyanMagenta:
            return CosinePalette(
                a: RGB(0.50, 0.50, 0.55),
                b: RGB(0.50, 0.45, 0.50),
                c: RGB(1.00, 1.00, 0.50),
                d: RGB(0.80, 0.90, 0.30)
            )
        case .acidThermal:
            return CosinePalette(
                a: RGB(0.55, 0.35, 0.20),
                b: RGB(0.45, 0.40, 0.30),
                c: RGB(1.00, 0.70, 0.40),
                d: RGB(0.00, 0.15, 0.20),
                saturation: 1.2
            )
        case .crtGreen:
            return CosinePalette(
                a: RGB(0.05, 0.35, 0.08),
                b: RGB(0.05, 0.45, 0.10),
                c: RGB(0.20, 1.00, 0.20),
                d: RGB(0.00, 0.00, 0.00),
                saturation: 0.7,
                contrast: 1.15
            )
        case .solarizedGold:
            return CosinePalette(
                a: RGB(0.55, 0.42, 0.18),
                b: RGB(0.40, 0.32, 0.18),
                c: RGB(1.00, 0.85, 0.45),
                d: RGB(0.00, 0.08, 0.18),
                saturation: 0.95
            )
        case .ultravioletVoid:
            return CosinePalette(
                a: RGB(0.18, 0.08, 0.28),
                b: RGB(0.35, 0.20, 0.50),
                c: RGB(1.00, 0.80, 1.20),
                d: RGB(0.10, 0.20, 0.40),
                saturation: 1.15,
                gamma: 0.95
            )
        case .plasmaSunset:
            return CosinePalette(
                a: RGB(0.55, 0.30, 0.35),
                b: RGB(0.45, 0.30, 0.30),
                c: RGB(1.00, 0.80, 0.60),
                d: RGB(0.00, 0.25, 0.50)
            )
        case .amigaCopper:
            return CosinePalette(
                a: RGB(0.52, 0.42, 0.28),
                b: RGB(0.48, 0.40, 0.32),
                c: RGB(1.00, 1.00, 1.00),
                d: RGB(0.00, 0.15, 0.35),
                cycleSpeed: 0.18,
                saturation: 1.15
            )
        case .electricNeon:
            return CosinePalette(
                a: RGB(0.42, 0.38, 0.62),
                b: RGB(0.45, 0.40, 0.48),
                c: RGB(1.00, 1.00, 2.00),
                d: RGB(0.55, 0.70, 0.15),
                cycleSpeed: 0.20,
                saturation: 1.25
            )
        case .bioluminescentReef:
            return CosinePalette(
                a: RGB(0.12, 0.28, 0.38),
                b: RGB(0.18, 0.42, 0.40),
                c: RGB(1.00, 1.00, 1.00),
                d: RGB(0.45, 0.20, 0.55),
                cycleSpeed: 0.14,
                saturation: 1.20,
                gamma: 0.95
            )
        case .iridescentOil:
            return CosinePalette(
                a: RGB(0.28, 0.26, 0.30),
                b: RGB(0.32, 0.30, 0.34),
                c: RGB(2.00, 2.00, 2.00),
                d: RGB(0.00, 0.33, 0.67),
                cycleSpeed: 0.16,
                saturation: 1.10,
                contrast: 1.15
            )
        case .synthwaveHorizon:
            return CosinePalette(
                a: RGB(0.55, 0.28, 0.38),
                b: RGB(0.45, 0.32, 0.28),
                c: RGB(1.00, 1.00, 1.00),
                d: RGB(0.05, 0.25, 0.55),
                cycleSpeed: 0.15,
                saturation: 1.20
            )
        case .prismaticCycle:
            return CosinePalette(
                a: RGB(0.50, 0.50, 0.50),
                b: RGB(0.50, 0.50, 0.50),
                c: RGB(1.00, 1.00, 1.00),
                d: RGB(0.00, 0.33, 0.67),
                cycleSpeed: 0.24,
                saturation: 1.30
            )
        case .moltenAurora:
            return CosinePalette(
                a: RGB(0.48, 0.32, 0.22),
                b: RGB(0.46, 0.38, 0.30),
                c: RGB(1.00, 1.00, 2.00),
                d: RGB(0.00, 0.20, 0.45),
                cycleSpeed: 0.17,
                saturation: 1.22
            )
        case .vaporwaveChrome:
            return CosinePalette(
                a: RGB(0.62, 0.55, 0.68),
                b: RGB(0.32, 0.30, 0.28),
                c: RGB(1.00, 1.00, 1.00),
                d: RGB(0.50, 0.20, 0.80),
                cycleSpeed: 0.13,
                saturation: 0.95,
                contrast: 1.05
            )
        }
    }
}
