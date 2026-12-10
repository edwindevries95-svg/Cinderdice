// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "CinderCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "CinderCore", targets: ["CinderCore"]),
        .library(name: "CinderExpansion", targets: ["CinderExpansion"]),
        .library(name: "CinderSession", targets: ["CinderSession"]),
        .executable(name: "cinder-tool", targets: ["CinderTool"]),
    ],
    targets: [
        // Rules, content, RNG and persistence. Foundation only; never imports CinderExpansion (TECH §2).
        .target(
            name: "CinderCore",
            resources: [.copy("Content/Packs"), .copy("Content/Balance")]
        ),
        // EXPANSION and lab modules; hook into CinderCore through extension points (TECH §3.2).
        .target(name: "CinderExpansion", dependencies: ["CinderCore"]),
        .executableTarget(name: "CinderTool", dependencies: ["CinderCore", "CinderExpansion"]),
        // The app's session logic (P2, F5-107): GameSession, EventPlayer and the app texts. Foundation and Observation
        // only, no SwiftUI, so it is tested on Linux and macOS. No gameplay rules: those stay in CinderCore.
        .target(name: "CinderSession", dependencies: ["CinderCore"], resources: [.copy("Resources/loc")]),
        .testTarget(
            name: "CinderCoreTests",
            dependencies: ["CinderCore"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(name: "CinderExpansionTests", dependencies: ["CinderExpansion", "CinderCore"]),
        .testTarget(name: "CinderSessionTests", dependencies: ["CinderSession", "CinderCore"]),
    ]
)
