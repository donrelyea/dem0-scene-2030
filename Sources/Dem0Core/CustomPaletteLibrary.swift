import Foundation

public struct SavedPalette: Equatable, Codable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var palette: CosinePalette

    public init(id: String = UUID().uuidString, name: String, palette: CosinePalette) {
        self.id = id
        self.name = name
        self.palette = palette
    }
}

public enum CustomPaletteLibrary {
    public static func encode(_ palettes: [SavedPalette]) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(palettes)
    }

    public static func decode(from data: Data) throws -> [SavedPalette] {
        try JSONDecoder().decode([SavedPalette].self, from: data)
    }

    public static func randomized() -> CosinePalette {
        func rnd(_ lo: Float, _ hi: Float) -> Float {
            Float.random(in: lo...hi)
        }
        return CosinePalette(
            a: RGB(rnd(0.25, 0.65), rnd(0.25, 0.65), rnd(0.25, 0.65)),
            b: RGB(rnd(0.25, 0.55), rnd(0.25, 0.55), rnd(0.25, 0.55)),
            c: RGB(rnd(0.4, 1.4), rnd(0.4, 1.4), rnd(0.4, 1.4)),
            d: RGB(rnd(0, 1), rnd(0, 1), rnd(0, 1)),
            cycleSpeed: rnd(0.04, 0.28),
            phaseOffset: rnd(0, 1),
            gradientFrequency: rnd(0.6, 1.8),
            saturation: rnd(0.85, 1.35),
            contrast: rnd(0.9, 1.25),
            gamma: rnd(0.85, 1.2),
            audioColorShift: rnd(0.15, 0.7)
        )
    }
}
