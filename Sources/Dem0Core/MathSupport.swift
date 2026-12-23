import Foundation

@inlinable
public func clamp01(_ x: Float) -> Float {
    min(1, max(0, x))
}

@inlinable
public func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
    a + (b - a) * t
}

@inlinable
public func isFiniteBounded(_ x: Float, min lo: Float = 0, max hi: Float = 1) -> Bool {
    x.isFinite && x >= lo && x <= hi
}

public enum Dem0Format {
    public static func fixed(_ value: Float, digits: Int = 2) -> String {
        String(format: "%.\(digits)f", value)
    }

    public static func percent(_ value: Float) -> String {
        String(format: "%.0f%%", clamp01(value) * 100)
    }

    public static func timecode(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "00:00.00" }
        let total = Int(seconds)
        let m = total / 60
        let s = total % 60
        let cs = Int((seconds - Double(total)) * 100)
        return String(format: "%02d:%02d.%02d", m, s, cs)
    }
}
