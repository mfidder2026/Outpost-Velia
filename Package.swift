// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OutpostVelia",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .target(name: "GameCore", path: "Sources/GameCore"),
        // Models and music are made from scratch at launch; always optimise,
        // so `swift run` starts as quickly as the release app.
        .target(name: "Forge", path: "Sources/Forge", swiftSettings: [.unsafeFlags(["-O"])]),
        .executableTarget(
            name: "OutpostVelia",
            dependencies: ["GameCore", "Forge"],
            path: "Sources/OutpostVelia",
            swiftSettings: [.swiftLanguageMode(.v5), .unsafeFlags(["-O"])]
        ),
        .testTarget(
            name: "GameCoreTests",
            dependencies: ["GameCore"],
            path: "Tests/GameCoreTests"
        ),
    ]
)