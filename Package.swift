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
        .executableTarget(
            name: "OutpostVelia",
            dependencies: ["GameCore"],
            path: "Sources/OutpostVelia",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "GameCoreTests",
            dependencies: ["GameCore"],
            path: "Tests/GameCoreTests"
        ),
    ]
)