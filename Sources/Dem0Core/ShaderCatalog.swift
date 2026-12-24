import Foundation

public enum ShaderCatalog {
    public static let requiredFunctions = [
        "fullscreenVertex",
        "sceneFragment",
        "feedbackFragment",
        "postFragment"
    ]

    public static let shaderFileNames = [
        "Common.metal",
        "Scenes.metal",
        "PostProcess.metal"
    ]

    public static func validateSyntax(sources: [String: String]) -> [String] {
        var issues: [String] = []
        let combined = shaderFileNames.compactMap { sources[$0] }.joined(separator: "\n")
        if combined.isEmpty {
            issues.append("No shader source loaded")
            return issues
        }
        for name in shaderFileNames {
            guard let src = sources[name], !src.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                issues.append("Missing shader file \(name)")
                continue
            }
            if src.contains("\u{FFFD}") {
                issues.append("\(name) contains replacement characters")
            }
        }
        for fn in requiredFunctions {
            if !combined.contains(fn) {
                issues.append("Missing shader entry point \(fn)")
            }
        }
        if let common = sources["Common.metal"] {
            if !common.contains("#pragma once") {
                issues.append("Common.metal is missing #pragma once")
            }
            if common.contains("static inline") == false {
                issues.append("Common.metal helpers must use static inline internal linkage")
            }
        }
        let opens = combined.filter { $0 == "{" }.count
        let closes = combined.filter { $0 == "}" }.count
        if opens != closes {
            issues.append("Unbalanced braces in shader sources (\(opens) vs \(closes))")
        }
        return issues
    }

    public static func loadSources(from directory: URL) throws -> [String: String] {
        var result: [String: String] = [:]
        for name in shaderFileNames {
            let url = directory.appendingPathComponent(name)
            result[name] = try String(contentsOf: url, encoding: .utf8)
        }
        return result
    }
}
