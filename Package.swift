// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ProgressivePixelReveal",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(
            name: "ProgressivePixelReveal",
            targets: ["ProgressivePixelReveal"]
        ),
        .executable(
            name: "ProgressivePixelRevealMacDemo",
            targets: ["ProgressivePixelRevealMacDemo"]
        ),
    ],
    targets: [
        .target(
            name: "ProgressivePixelReveal",
            resources: [
                .process("Shaders"),
            ]
        ),
        .executableTarget(
            name: "ProgressivePixelRevealMacDemo",
            dependencies: ["ProgressivePixelReveal"],
            path: "Sources/ProgressivePixelRevealDemo",
            resources: [
                .process("Resources"),
            ]
        ),
        .testTarget(
            name: "ProgressivePixelRevealTests",
            dependencies: ["ProgressivePixelReveal"]
        ),
    ]
)
