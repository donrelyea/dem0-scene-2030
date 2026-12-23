import Foundation

public enum ModulationSource: String, CaseIterable, Codable, Sendable, Identifiable {
    case loudnessDB
    case sub
    case bass
    case mid
    case highMid
    case air
    case onset

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .loudnessDB: return "Loudness (dB)"
        case .sub: return "Sub Bass (20–60 Hz)"
        case .bass: return "Bass (60–250 Hz)"
        case .mid: return "Mid (250 Hz–2 kHz)"
        case .highMid: return "High-Mid (2–6 kHz)"
        case .air: return "Air / Treble (6–16 kHz)"
        case .onset: return "Beat / Onset"
        }
    }

    public func value(in levels: BandLevels) -> Float {
        switch self {
        case .loudnessDB: return levels.loudnessNormalized
        case .sub: return clamp01(levels.sub)
        case .bass: return clamp01(levels.bass)
        case .mid: return clamp01(levels.mid)
        case .highMid: return clamp01(levels.highMid)
        case .air: return clamp01(levels.air)
        case .onset: return clamp01(levels.onset)
        }
    }
}

public enum ModulationTarget: String, CaseIterable, Codable, Sendable, Identifiable {
    case mandelbulbPower
    case cameraSpeed
    case warpFold
    case pulsateZoom
    case glow
    case foldRecursion
    case tubeRadius
    case twist
    case paletteCycleSpeed
    case palettePhaseOffset
    case feedback
    case chromatic
    case vhsTear
    case blockDisplace

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .mandelbulbPower: return "Mandelbulb Power"
        case .cameraSpeed: return "Camera Speed"
        case .warpFold: return "Warp / Fold"
        case .pulsateZoom: return "Pulsate / Zoom"
        case .glow: return "Glow"
        case .foldRecursion: return "Fold Recursion"
        case .tubeRadius: return "Tube Radius"
        case .twist: return "Twist"
        case .paletteCycleSpeed: return "Palette Cycle Speed"
        case .palettePhaseOffset: return "Palette Phase"
        case .feedback: return "Feedback"
        case .chromatic: return "Chromatic Aberration"
        case .vhsTear: return "VHS Tear"
        case .blockDisplace: return "Block Displace"
        }
    }

    public var defaultRange: ClosedRange<Float> {
        switch self {
        case .mandelbulbPower: return 4...12
        case .feedback: return 0...0.9
        default: return 0...1
        }
    }
}

public struct ParameterRoute: Identifiable, Equatable, Codable, Sendable {
    public var id: UUID
    public var enabled: Bool
    public var source: ModulationSource
    public var target: ModulationTarget
    public var amount: Float
    public var invert: Bool
    public var minValue: Float
    public var maxValue: Float

    public init(
        id: UUID = UUID(),
        enabled: Bool = true,
        source: ModulationSource = .loudnessDB,
        target: ModulationTarget = .mandelbulbPower,
        amount: Float = 1.0,
        invert: Bool = false,
        minValue: Float? = nil,
        maxValue: Float? = nil
    ) {
        self.id = id
        self.enabled = enabled
        self.source = source
        self.target = target
        self.amount = amount
        self.invert = invert
        self.minValue = minValue ?? target.defaultRange.lowerBound
        self.maxValue = maxValue ?? target.defaultRange.upperBound
    }

    public static func mandelbulbDBDuck() -> ParameterRoute {
        ParameterRoute(
            enabled: true,
            source: .loudnessDB,
            target: .mandelbulbPower,
            amount: 1.0,
            invert: true,
            minValue: 4,
            maxValue: 12
        )
    }

    public func evaluate(base: Float, levels: BandLevels) -> Float {
        guard enabled else { return clamp(base, to: target.defaultRange) }
        let raw = source.value(in: levels)
        let shaped = invert ? (1 - raw) : raw
        let lo = min(minValue, maxValue)
        let hi = max(minValue, maxValue)
        let targetVal = lo + (hi - lo) * shaped
        let blended = base + (targetVal - base) * clamp01(amount)
        return clamp(blended, to: target.defaultRange)
    }

    private func clamp(_ value: Float, to range: ClosedRange<Float>) -> Float {
        min(range.upperBound, max(range.lowerBound, value.isFinite ? value : range.lowerBound))
    }
}
