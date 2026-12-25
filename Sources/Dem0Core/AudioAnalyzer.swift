import Foundation

/// Per-band adaptive AGC, logarithmic compression, asymmetric smoothing,
/// and spectral-flux onset detection tuned for electronic-rock mixes.
public final class AudioAnalyzer: @unchecked Sendable {
    public static let fftSize = 2048

    public var sensitivity: Float = 1.0
    public var smoothing: Float = 0.55

    private let window: [Float]
    private var previousSpectrum: [Float]
    private var agcPeak: [Float]
    private var envelope: [Float]
    private var spectrumEnvelope: [Float]
    private var spectrumPeak: [Float]
    private var onsetEnvelope: Float = 0
    private var rmsEnvelope: Float = 0

    /// Typical electronic-rock band energy shares used as AGC priors.
    private let energyPrior: [Float] = [0.04, 0.60, 0.27, 0.05, 0.01]
    /// Attack / release coefficients (higher = faster). Tuned per band.
    private let attack: [Float] = [0.55, 0.62, 0.48, 0.70, 0.78]
    private let release: [Float] = [0.08, 0.10, 0.14, 0.18, 0.22]
    private let logK: [Float] = [18, 12, 10, 14, 16]

    public init() {
        window = FFT.hannWindow(size: Self.fftSize)
        previousSpectrum = [Float](repeating: 0, count: Self.fftSize / 2)
        agcPeak = energyPrior.map { max(0.02, $0 * 0.35) }
        envelope = [Float](repeating: 0, count: 5)
        spectrumEnvelope = [Float](repeating: 0, count: BandLevels.spectrumBandCount)
        spectrumPeak = [Float](repeating: 0.04, count: BandLevels.spectrumBandCount)
    }

    public func reset() {
        previousSpectrum = [Float](repeating: 0, count: Self.fftSize / 2)
        agcPeak = energyPrior.map { max(0.02, $0 * 0.35) }
        envelope = [Float](repeating: 0, count: 5)
        spectrumEnvelope = [Float](repeating: 0, count: BandLevels.spectrumBandCount)
        spectrumPeak = [Float](repeating: 0.04, count: BandLevels.spectrumBandCount)
        onsetEnvelope = 0
        rmsEnvelope = 0
    }

    public func analyze(samples: [Float], sampleRate: Float) -> BandLevels {
        var frame = [Float](repeating: 0, count: Self.fftSize)
        let count = min(samples.count, Self.fftSize)
        var sumSq: Float = 0
        if count > 0 {
            let start = samples.count - count
            for i in 0..<count {
                let s = samples[start + i]
                let w = window[i]
                frame[i] = s * w
                sumSq += s * s
            }
        }
        let rmsRaw = count > 0 ? sqrt(sumSq / Float(count)) : 0
        let spectrum = FFT.magnitudeSpectrum(realInput: frame)
        return process(spectrum: spectrum, sampleRate: max(sampleRate, 1), rmsRaw: rmsRaw)
    }

    public func process(spectrum: [Float], sampleRate: Float, rmsRaw: Float) -> BandLevels {
        let binHz = sampleRate / Float(Self.fftSize)
        var raw = [Float](repeating: 0, count: 5)
        for band in AudioBand.allCases {
            let (lo, hi) = band.range
            let i0 = max(1, Int(lo / binHz))
            let i1 = min(spectrum.count - 1, Int(hi / binHz))
            if i1 >= i0 {
                var acc: Float = 0
                for i in i0...i1 {
                    acc += spectrum[i]
                }
                raw[band.rawValue] = acc / Float(i1 - i0 + 1)
            }
        }

        var flux: Float = 0
        var prevEnergy: Float = 0
        let n = min(spectrum.count, previousSpectrum.count)
        for i in 1..<n {
            let d = spectrum[i] - previousSpectrum[i]
            if d > 0 { flux += d }
            prevEnergy += previousSpectrum[i]
        }
        previousSpectrum = spectrum
        let fluxNorm = flux / max(prevEnergy, 0.05)

        var out = [Float](repeating: 0, count: 5)
        let smooth = clamp01(smoothing)
        for i in 0..<5 {
            let prior = energyPrior[i]
            let targetPeak = max(raw[i], prior * 0.015)
            // Slow upward AGC, faster downward so quiet intros stay alive.
            if targetPeak > agcPeak[i] {
                agcPeak[i] = lerp(agcPeak[i], targetPeak, 0.12)
            } else {
                agcPeak[i] = lerp(agcPeak[i], targetPeak, 0.025)
            }
            agcPeak[i] = max(agcPeak[i], 1e-5)

            var x = raw[i] / agcPeak[i]
            x *= sensitivity
            let k = logK[i]
            x = log(1 + k * max(0, x)) / log(1 + k)
            x = clamp01(x)

            let coeff: Float
            if x > envelope[i] {
                coeff = attack[i] * (1 - 0.45 * smooth)
            } else {
                coeff = release[i] * (1 - 0.35 * smooth)
            }
            envelope[i] = lerp(envelope[i], x, clamp01(coeff))
            out[i] = clamp01(envelope[i])
        }

        let onsetTarget = clamp01(log(1 + 6 * fluxNorm * sensitivity) / log(7))
        if onsetTarget > onsetEnvelope {
            onsetEnvelope = lerp(onsetEnvelope, onsetTarget, 0.75)
        } else {
            onsetEnvelope = lerp(onsetEnvelope, onsetTarget, 0.12)
        }

        let rmsTarget = clamp01(log(1 + 12 * rmsRaw * sensitivity) / log(13))
        rmsEnvelope = lerp(rmsEnvelope, rmsTarget, rmsTarget > rmsEnvelope ? 0.5 : 0.12)

        let spectrumBands = analyzeSpectrumBands(spectrum: spectrum, sampleRate: sampleRate)
        return BandLevels(
            sub: out[0],
            bass: out[1],
            mid: out[2],
            highMid: out[3],
            air: out[4],
            onset: clamp01(onsetEnvelope),
            rms: clamp01(rmsEnvelope),
            spectrum: spectrumBands
        ).clamped()
    }

    /// Sixteen log-spaced bands from 20 Hz to 16 kHz for per-spike frequency mapping.
    private func analyzeSpectrumBands(spectrum: [Float], sampleRate: Float) -> [Float] {
        let binHz = sampleRate / Float(AudioAnalyzer.fftSize)
        let count = BandLevels.spectrumBandCount
        let minHz: Float = 20
        let maxHz: Float = 16000
        let logMin = log(minHz)
        let logMax = log(maxHz)
        var bands = [Float](repeating: 0, count: count)
        let smooth = clamp01(smoothing)
        for i in 0..<count {
            let t0 = Float(i) / Float(count)
            let t1 = Float(i + 1) / Float(count)
            let lo = exp(logMin + (logMax - logMin) * t0)
            let hi = exp(logMin + (logMax - logMin) * t1)
            let i0 = max(1, Int(lo / binHz))
            let i1 = min(spectrum.count - 1, max(i0, Int(hi / binHz)))
            var acc: Float = 0
            if i1 >= i0 {
                for bin in i0...i1 {
                    acc += spectrum[bin]
                }
                acc /= Float(i1 - i0 + 1)
            }
            let targetPeak = max(acc, 0.012)
            if targetPeak > spectrumPeak[i] {
                spectrumPeak[i] = lerp(spectrumPeak[i], targetPeak, 0.14)
            } else {
                spectrumPeak[i] = lerp(spectrumPeak[i], targetPeak, 0.03)
            }
            spectrumPeak[i] = max(spectrumPeak[i], 1e-5)
            var x = acc / spectrumPeak[i]
            x *= sensitivity
            x = log(1 + 12 * max(0, x)) / log(13)
            x = clamp01(x)
            let coeff: Float = x > spectrumEnvelope[i] ? 0.55 * (1 - 0.4 * smooth) : 0.16 * (1 - 0.3 * smooth)
            spectrumEnvelope[i] = lerp(spectrumEnvelope[i], x, clamp01(coeff))
            bands[i] = clamp01(spectrumEnvelope[i])
        }
        return bands
    }
}
