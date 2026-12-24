import Foundation

public enum WaveformPeaks {
    public static func peaks(samples: [Float], buckets: Int) -> [Float] {
        guard buckets > 0 else { return [] }
        guard !samples.isEmpty else { return [Float](repeating: 0, count: buckets) }
        var out = [Float](repeating: 0, count: buckets)
        let n = samples.count
        for b in 0..<buckets {
            let start = b * n / buckets
            let end = max(start + 1, (b + 1) * n / buckets)
            var peak: Float = 0
            var i = start
            while i < end && i < n {
                peak = max(peak, abs(samples[i]))
                i += 1
            }
            out[b] = clamp01(peak)
        }
        return out
    }
}
