import Foundation
import Dem0Core

enum PresetStore {
    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("dem0-scene-2030/Presets", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func save(_ preset: VisualizerPreset) throws -> URL {
        let safe = preset.name.replacingOccurrences(of: "/", with: "-")
        let url = directory.appendingPathComponent("\(safe).json")
        try preset.jsonData().write(to: url, options: .atomic)
        return url
    }

    static func load(url: URL) throws -> VisualizerPreset {
        let data = try Data(contentsOf: url)
        return try VisualizerPreset.decode(from: data)
    }

    static func list() -> [URL] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []
        return urls.filter { $0.pathExtension.lowercased() == "json" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
