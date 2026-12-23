import XCTest
@testable import Dem0Core

final class ShaderValidationTests: XCTestCase {
    func testShaderSourcesContainRequiredEntryPoints() throws {
        let dir = shaderDirectory()
        let sources = try ShaderCatalog.loadSources(from: dir)
        let issues = ShaderCatalog.validateSyntax(sources: sources)
        XCTAssertTrue(issues.isEmpty, issues.joined(separator: "; "))
    }

    func testMetalCompilerAcceptsShadersWhenPresent() throws {
        #if os(macOS)
        let xcrun = "/usr/bin/xcrun"
        guard FileManager.default.isExecutableFile(atPath: xcrun) else {
            throw XCTSkip("xcrun not available")
        }
        let dir = shaderDirectory()
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("dem0-metal-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        var airFiles: [String] = []
        for name in ShaderCatalog.shaderFileNames {
            let src = dir.appendingPathComponent(name)
            let air = tmp.appendingPathComponent(name.replacingOccurrences(of: ".metal", with: ".air"))
            let status = run(xcrun, ["-sdk", "macosx", "metal", "-I", dir.path, "-c", src.path, "-o", air.path])
            XCTAssertEqual(status, 0, "Metal compiler failed for \(name)")
            airFiles.append(air.path)
        }
        let lib = tmp.appendingPathComponent("default.metallib")
        let link = run(xcrun, ["-sdk", "macosx", "metallib"] + airFiles + ["-o", lib.path])
        XCTAssertEqual(link, 0, "metallib link failed")
        XCTAssertTrue(FileManager.default.fileExists(atPath: lib.path))
        #else
        throw XCTSkip("Metal compiler is only available on macOS")
        #endif
    }

    private func shaderDirectory() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Shaders")
    }

    private func run(_ launchPath: String, _ arguments: [String]) -> Int32 {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments
        let err = Pipe()
        process.standardError = err
        process.standardOutput = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                let data = err.fileHandleForReading.readDataToEndOfFile()
                if let text = String(data: data, encoding: .utf8) {
                    XCTFail(text)
                }
            }
            return process.terminationStatus
        } catch {
            XCTFail("Failed to launch \(launchPath): \(error)")
            return 1
        }
    }
}
