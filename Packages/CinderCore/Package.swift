// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "CinderCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "CinderCore", targets: ["CinderCore"]),
        .library(name: "CinderExpansion", targets: ["CinderExpansion"]),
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
        .testTarget(
            name: "CinderCoreTests",
            dependencies: ["CinderCore"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(name: "CinderExpansionTests", dependencies: ["CinderExpansion", "CinderCore"]),
    ]
)
