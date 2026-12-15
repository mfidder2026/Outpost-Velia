// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OutpostVelia",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .executableTarget(
            name: "OutpostVelia",
            path: "Sources/OutpostVelia"
        )
    ]
)