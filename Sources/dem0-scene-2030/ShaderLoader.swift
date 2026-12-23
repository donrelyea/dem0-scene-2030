import Foundation
import Metal

enum ShaderLoader {
    static func makeLibrary(device: MTLDevice) throws -> MTLLibrary {
        if let url = metallibURL(), let lib = try? device.makeLibrary(URL: url) {
            return lib
        }
        let source = try concatenatedSource()
        return try device.makeLibrary(source: source, options: nil)
    }

    static func metallibURL() -> URL? {
        let candidates: [URL] = [
            Bundle.main.url(forResource: "default", withExtension: "metallib"),
            Bundle.main.resourceURL?.appendingPathComponent("default.metallib"),
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/default.metallib"),
            executableDirectory()?.appendingPathComponent("default.metallib")
        ].compactMap { $0 }
        return candidates.first { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func shaderDirectory() -> URL? {
        let fm = FileManager.default
        let candidates: [URL] = [
            Bundle.main.resourceURL?.appendingPathComponent("Shaders"),
            Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Shaders"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Shaders"),
            executableDirectory()?.appendingPathComponent("Shaders"),
            executableDirectory()?.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Shaders")
        ].compactMap { $0 }
        return candidates.first { fm.fileExists(atPath: $0.appendingPathComponent("Common.metal").path) }
    }

    static func concatenatedSource() throws -> String {
        guard let dir = shaderDirectory() else {
            throw NSError(domain: "dem0", code: 1, userInfo: [NSLocalizedDescriptionKey: "Metal shaders not found"])
        }
        let names = ["Common.metal", "Scenes.metal", "PostProcess.metal"]
        var parts: [String] = []
        for name in names {
            var text = try String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8)
            text = text.replacingOccurrences(of: "#include \"Common.metal\"", with: "")
            text = text.replacingOccurrences(of: "#pragma once", with: "")
            parts.append(text)
        }
        return parts.joined(separator: "\n")
    }

    private static func executableDirectory() -> URL? {
        Bundle.main.executableURL?.deletingLastPathComponent()
    }
}
