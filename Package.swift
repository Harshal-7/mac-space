// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacSpace",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "MacSpace", targets: ["MacSpace"]),
        .library(name: "MacSpaceCore", targets: ["MacSpaceCore"]),
    ],
    targets: [
        .target(name: "MacSpaceCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(
            name: "MacSpace",
            dependencies: ["MacSpaceCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "MacSpaceTests",
            dependencies: ["MacSpace", "MacSpaceCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "MacSpaceCoreTests",
            dependencies: ["MacSpaceCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
