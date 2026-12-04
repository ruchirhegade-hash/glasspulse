// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GlassPulse",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "GlassPulseCore",
            targets: ["GlassPulseCore"]
        ),
        .executable(
            name: "GlassPulse",
            targets: ["GlassPulse"]
        ),
    ],
    targets: [
        .target(
            name: "GlassPulseCore"
        ),
        .executableTarget(
            name: "GlassPulse",
            dependencies: ["GlassPulseCore"]
        ),
        .testTarget(
            name: "GlassPulseCoreTests",
            dependencies: ["GlassPulseCore"]
        ),
    ]
)
