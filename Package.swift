// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "dem0-scene-2030",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "dem0-scene-2030", targets: ["dem0-scene-2030"]),
        .library(name: "Dem0Core", targets: ["Dem0Core"])
    ],
    targets: [
        .target(
            name: "Dem0Core",
            path: "Sources/Dem0Core",
            swiftSettings: [
                .unsafeFlags(["-swift-version", "5"])
            ]
        ),
        .executableTarget(
            name: "dem0-scene-2030",
            dependencies: ["Dem0Core"],
            path: "Sources/dem0-scene-2030",
            swiftSettings: [
                .unsafeFlags(["-swift-version", "5"])
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("VideoToolbox"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("Accelerate")
            ]
        ),
        .testTarget(
            name: "Dem0CoreTests",
            dependencies: ["Dem0Core"],
            path: "Tests/Dem0CoreTests",
            swiftSettings: [
                .unsafeFlags(["-swift-version", "5"])
            ]
        ),
        .testTarget(
            name: "AppSmokeTests",
            dependencies: ["dem0-scene-2030"],
            path: "Tests/AppSmokeTests",
            swiftSettings: [
                .unsafeFlags(["-swift-version", "5"])
            ]
        )
    ]
)
