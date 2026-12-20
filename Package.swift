// swift-tools-version:5.9
// DRAFT: written in advance, never compiled. The agent must build and fix it (Phase 1).
import PackageDescription

let package = Package(
    name: "skos",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "skos", targets: ["skos"]),
        .library(name: "SkosCore", targets: ["SkosCore"])
    ],
    targets: [
        .target(name: "SkosCore", path: "Sources/SkosCore"),
        .executableTarget(
            name: "skos",
            dependencies: ["SkosCore"],
            path: "Sources/skos"
        ),
        .testTarget(
            name: "SkosCoreTests",
            dependencies: ["SkosCore"],
            path: "Tests/SkosCoreTests"
        )
    ]
)
