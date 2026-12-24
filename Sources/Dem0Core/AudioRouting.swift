import Foundation

public enum ModulationSource: String, CaseIterable, Codable, Sendable, Identifiable {
    case loudnessDB
    case sub
    case bass
    case mid
    case highMid
    case air
    case onset
    case drumPulse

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
        case .drumPulse: return "Drum Pulse"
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
        case .drumPulse: return clamp01(levels.drumPulse)
        }
    }
}

public enum ModulationMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case direct
    case additive
    case subtractive

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .direct: return "Direct"
        case .additive: return "Additive (+)"
        case .subtractive: return "Subtractive (−)"
        }
    }

    public var sign: Float {
        switch self {
        case .direct: return 0
        case .additive: return 1
        case .subtractive: return -1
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
    case ferrofluidSpikes
    case ferrofluidCore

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
        case .ferrofluidSpikes: return "Ferrofluid Spikes"
        case .ferrofluidCore: return "Ferrofluid Core"
        }
    }

    public var defaultRange: ClosedRange<Float> {
        switch self {
        case .mandelbulbPower: return 4...12
        case .feedback: return 0...0.9
        default: return 0...1
        }
    }

    /// Angular / cyclic targets can keep drifting in one direction.
    public var isCyclic: Bool {
        switch self {
        case .twist, .warpFold, .palettePhaseOffset:
            return true
        default:
            return false
        }
    }
}

public enum ModulationMapping {
    public static func cosinePingPong(_ accumulator: Float, lo: Float, hi: Float) -> Float {
        let width = hi - lo
        guard width > Float(1e-6), accumulator.isFinite else { return lo }
        let unit = Float(0.5) - Float(0.5) * cos(Float.pi * accumulator / width)
        let mapped = lo + width * unit
        return mapped.isFinite ? min(hi, max(lo, mapped)) : lo
    }

    public static func cosinePingPongSeed(_ value: Float, lo: Float, hi: Float) -> Float {
        let width = hi - lo
        guard width > Float(1e-6) else { return lo }
        let unit = min(Float(1), max(Float(0), value.isFinite ? (value - lo) / width : Float(0)))
        let cosine = min(Float(1), max(Float(-1), Float(1) - Float(2) * unit))
        return acos(cosine) / Float.pi * width
    }

    public static func wrap(_ accumulator: Float, lo: Float, hi: Float) -> Float {
        let width = hi - lo
        guard width > Float(1e-6), accumulator.isFinite else { return lo }
        var t = (accumulator - lo).truncatingRemainder(dividingBy: width)
        if t < 0 { t += width }
        let mapped = lo + t
        return mapped.isFinite ? mapped : lo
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
    public var attackMs: Float
    public var releaseMs: Float
    public var mode: ModulationMode
    public var driftRate: Float

    public init(
        id: UUID = UUID(),
        enabled: Bool = true,
        source: ModulationSource = .loudnessDB,
        target: ModulationTarget = .mandelbulbPower,
        amount: Float = 1.0,
        invert: Bool = false,
        minValue: Float? = nil,
        maxValue: Float? = nil,
        attackMs: Float = 80,
        releaseMs: Float = 650,
        mode: ModulationMode = .direct,
        driftRate: Float = 0.40
    ) {
        self.id = id
        self.enabled = enabled
        self.source = source
        self.target = target
        self.amount = amount
        self.invert = invert
        self.minValue = minValue ?? target.defaultRange.lowerBound
        self.maxValue = maxValue ?? target.defaultRange.upperBound
        self.attackMs = attackMs
        self.releaseMs = releaseMs
        self.mode = mode
        self.driftRate = driftRate
    }

    enum CodingKeys: String, CodingKey {
        case id, enabled, source, target, amount, invert, minValue, maxValue, attackMs, releaseMs
        case mode, driftRate
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        enabled = try container.decode(Bool.self, forKey: .enabled)
        source = try container.decode(ModulationSource.self, forKey: .source)
        target = try container.decode(ModulationTarget.self, forKey: .target)
        amount = try container.decode(Float.self, forKey: .amount)
        invert = try container.decode(Bool.self, forKey: .invert)
        minValue = try container.decode(Float.self, forKey: .minValue)
        maxValue = try container.decode(Float.self, forKey: .maxValue)
        attackMs = try container.decodeIfPresent(Float.self, forKey: .attackMs) ?? 80
        releaseMs = try container.decodeIfPresent(Float.self, forKey: .releaseMs) ?? 650
        mode = try container.decodeIfPresent(ModulationMode.self, forKey: .mode) ?? .direct
        driftRate = try container.decodeIfPresent(Float.self, forKey: .driftRate) ?? 0.40
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(enabled, forKey: .enabled)
        try container.encode(source, forKey: .source)
        try container.encode(target, forKey: .target)
        try container.encode(amount, forKey: .amount)
        try container.encode(invert, forKey: .invert)
        try container.encode(minValue, forKey: .minValue)
        try container.encode(maxValue, forKey: .maxValue)
        try container.encode(attackMs, forKey: .attackMs)
        try container.encode(releaseMs, forKey: .releaseMs)
        try container.encode(mode, forKey: .mode)
        try container.encode(driftRate, forKey: .driftRate)
    }

    public var rangeWidth: Float {
        abs(maxValue - minValue)
    }

    public var usesTightRange: Bool {
        let full = target.defaultRange.upperBound - target.defaultRange.lowerBound
        return rangeWidth < max(full * Float(0.45), Float(1e-4))
    }

    /// Map an integrated accumulator onto the route's safe output.
    public func mapDrift(_ accumulator: Float) -> Float {
        let lo = min(minValue, maxValue)
        let hi = max(minValue, maxValue)
        if (target == .twist || target == .palettePhaseOffset) && !usesTightRange {
            // Unbounded phase: shaders treat these as continuous angles / cosine phases.
            return accumulator.isFinite ? accumulator : lo
        }
        return ModulationMapping.cosinePingPong(accumulator, lo: lo, hi: hi)
    }

    public func seedDrift(base: Float) -> Float {
        let lo = min(minValue, maxValue)
        let hi = max(minValue, maxValue)
        if (target == .twist || target == .palettePhaseOffset) && !usesTightRange {
            return base.isFinite ? base : lo
        }
        return ModulationMapping.cosinePingPongSeed(base, lo: lo, hi: hi)
    }

    public static func mandelbulbDBDuck() -> ParameterRoute {
        ParameterRoute(
            enabled: true,
            source: .loudnessDB,
            target: .mandelbulbPower,
            amount: 1.0,
            invert: true,
            minValue: 6.5,
            maxValue: 8.5,
            attackMs: 80,
            releaseMs: 650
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
