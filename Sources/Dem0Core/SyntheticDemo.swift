import Foundation

/// Built-in electronic-rock-ish pulse so reactivity can be previewed without a file.
public struct SyntheticDemo: Sendable {
    public var bpm: Double
    public var sampleRate: Double

    public init(bpm: Double = 120, sampleRate: Double = 44100) {
        self.bpm = bpm
        self.sampleRate = sampleRate
    }

    public func sample(at time: Double) -> Float {
        let beat = time * bpm / 60
        let phase = beat - floor(beat)
        let bar = Int(floor(beat)) % 4

        // Kick: 55 Hz decaying sine on every beat, stronger on 1.
        let kickEnv = Float(exp(-phase * (bar == 0 ? 7.5 : 9.5)))
        let kick = kickEnv * sin(Float(2 * Double.pi * 55 * time)) * (bar == 0 ? 0.95 : 0.72)

        // Sub rumble.
        let sub = 0.22 * sin(Float(2 * Double.pi * 36 * time)) * (0.55 + 0.45 * kickEnv)

        // Bass ostinato around 82 / 98 Hz.
        let bassFreq = (Int(floor(beat * 2)) % 2 == 0) ? 82.4 : 98.0
        let bassEnv = Float(0.45 + 0.55 * exp(-phase * 3))
        let bass = bassEnv * 0.38 * sin(Float(2 * Double.pi * bassFreq * time))

        // Mid body: detuned saw-ish via summed sines.
        let mid = 0.12 * (
            sin(Float(2 * Double.pi * 330 * time))
                + 0.6 * sin(Float(2 * Double.pi * 495 * time))
                + 0.3 * sin(Float(2 * Double.pi * 660 * time))
        )

        // High-mid guitar-like bite on offbeats.
        let off = (phase > 0.48 && phase < 0.62) ? Float(1 - abs(phase - 0.55) / 0.07) : 0
        let high = off * 0.18 * sin(Float(2 * Double.pi * 2800 * time))

        // Air hats: 16th-note noise bursts.
        let sixteenth = beat * 4
        let hatPhase = sixteenth - floor(sixteenth)
        let hatEnv = Float(exp(-hatPhase * 28))
        let noise = hashNoise(time)
        let air = hatEnv * 0.10 * noise

        let mix = kick + sub + bass + mid + high + air
        return max(-1, min(1, mix * 0.85))
    }

    public func render(duration: Double) -> [Float] {
        let n = max(0, Int(duration * sampleRate))
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            out[i] = sample(at: Double(i) / sampleRate)
        }
        return out
    }

    private func hashNoise(_ time: Double) -> Float {
        let x = sin(time * 12_989.8) * 43_758.5453
        return Float(x - floor(x)) * 2 - 1
    }
}
