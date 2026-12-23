import Foundation

public struct BandLevels: Equatable, Codable, Sendable {
    public var sub: Float
    public var bass: Float
    public var mid: Float
    public var highMid: Float
    public var air: Float
    public var onset: Float
    public var rms: Float

    public static let zero = BandLevels(
        sub: 0, bass: 0, mid: 0, highMid: 0, air: 0, onset: 0, rms: 0
    )

    public init(
        sub: Float,
        bass: Float,
        mid: Float,
        highMid: Float,
        air: Float,
        onset: Float,
        rms: Float
    ) {
        self.sub = sub
        self.bass = bass
        self.mid = mid
        self.highMid = highMid
        self.air = air
        self.onset = onset
        self.rms = rms
    }

    public var values: [Float] { [sub, bass, mid, highMid, air] }

    public var energy: Float {
        (sub + bass + mid + highMid + air) / 5
    }

    /// Track loudness in dBFS, derived from RMS and clamped to `-60...0`.
    public var dBFS: Float {
        let db = 20 * log10(max(rms, 1e-6))
        return min(0, max(-60, db))
    }

    /// `0` at `-60 dBFS`, `1` at `0 dBFS`.
    public var loudnessNormalized: Float {
        clamp01((dBFS + 60) / 60)
    }

    public var isFiniteAndBounded: Bool {
        values.allSatisfy { isFiniteBounded($0) }
            && isFiniteBounded(onset)
            && isFiniteBounded(rms)
    }

    public func clamped() -> BandLevels {
        BandLevels(
            sub: clamp01(sub.isFinite ? sub : 0),
            bass: clamp01(bass.isFinite ? bass : 0),
            mid: clamp01(mid.isFinite ? mid : 0),
            highMid: clamp01(highMid.isFinite ? highMid : 0),
            air: clamp01(air.isFinite ? air : 0),
            onset: clamp01(onset.isFinite ? onset : 0),
            rms: clamp01(rms.isFinite ? rms : 0)
        )
    }
}

public enum AudioBand: Int, CaseIterable, Codable, Sendable {
    case sub = 0
    case bass
    case mid
    case highMid
    case air

    public var title: String {
        switch self {
        case .sub: return "Sub 20-60 Hz"
        case .bass: return "Bass 60-250 Hz"
        case .mid: return "Mid 250-2k Hz"
        case .highMid: return "High-Mid 2-6k Hz"
        case .air: return "Air 6-16k Hz"
        }
    }

    public var shortTitle: String {
        switch self {
        case .sub: return "SUB"
        case .bass: return "BASS"
        case .mid: return "MID"
        case .highMid: return "HI"
        case .air: return "AIR"
        }
    }

    /// Inclusive-exclusive Hz range.
    public var range: (Float, Float) {
        switch self {
        case .sub: return (20, 60)
        case .bass: return (60, 250)
        case .mid: return (250, 2000)
        case .highMid: return (2000, 6000)
        case .air: return (6000, 16000)
        }
    }
}
