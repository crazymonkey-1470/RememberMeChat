// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RMCCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "RMCCore", targets: ["RMCCore"]),
    ],
    targets: [
        .target(
            name: "RMCCore",
            resources: [
                .copy("Resources/prompts"),
                .copy("Resources/data"),
                .copy("Resources/sample"),
            ]
        ),
        .testTarget(
            name: "RMCCoreTests",
            dependencies: ["RMCCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
