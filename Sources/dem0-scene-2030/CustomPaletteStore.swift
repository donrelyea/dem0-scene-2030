import Foundation
import Dem0Core

enum CustomPaletteStore {
    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("dem0-scene-2030", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("palettes.json")
    }

    static func load() -> [SavedPalette] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        return (try? CustomPaletteLibrary.decode(from: data)) ?? []
    }

    static func save(_ palettes: [SavedPalette]) throws {
        try CustomPaletteLibrary.encode(palettes).write(to: fileURL, options: .atomic)
    }
}
