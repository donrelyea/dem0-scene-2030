import Foundation

/// In-place radix-2 Cooley-Tukey FFT. Size must be a power of two.
public enum FFT {
    public static func hannWindow(size: Int) -> [Float] {
        precondition(size > 1)
        var window = [Float](repeating: 0, count: size)
        let denom = Float(size - 1)
        for i in 0..<size {
            window[i] = 0.5 * (1 - cos(2 * Float.pi * Float(i) / denom))
        }
        return window
    }

    public static func magnitudeSpectrum(realInput: [Float]) -> [Float] {
        let n = realInput.count
        precondition(n > 0 && (n & (n - 1)) == 0, "FFT size must be a power of two")
        var real = realInput
        var imag = [Float](repeating: 0, count: n)
        transform(real: &real, imag: &imag)
        let half = n / 2
        var mag = [Float](repeating: 0, count: half)
        let scale = 2 / Float(n)
        for i in 0..<half {
            mag[i] = hypot(real[i], imag[i]) * scale
        }
        return mag
    }

    public static func transform(real: inout [Float], imag: inout [Float]) {
        let n = real.count
        precondition(n == imag.count && n > 0 && (n & (n - 1)) == 0)

        var j = 0
        for i in 1..<n {
            var bit = n >> 1
            while j & bit != 0 {
                j ^= bit
                bit >>= 1
            }
            j ^= bit
            if i < j {
                real.swapAt(i, j)
                imag.swapAt(i, j)
            }
        }

        var len = 2
        while len <= n {
            let half = len / 2
            let angle = -2 * Float.pi / Float(len)
            let wLenR = cos(angle)
            let wLenI = sin(angle)
            var i = 0
            while i < n {
                var wR: Float = 1
                var wI: Float = 0
                for k in 0..<half {
                    let even = i + k
                    let odd = even + half
                    let tR = wR * real[odd] - wI * imag[odd]
                    let tI = wR * imag[odd] + wI * real[odd]
                    real[odd] = real[even] - tR
                    imag[odd] = imag[even] - tI
                    real[even] += tR
                    imag[even] += tI
                    let nextWR = wR * wLenR - wI * wLenI
                    wI = wR * wLenI + wI * wLenR
                    wR = nextWR
                }
                i += len
            }
            len <<= 1
        }
    }
}
