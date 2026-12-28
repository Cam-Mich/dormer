// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Dormer",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "DormerCore"),
        .executableTarget(name: "Dormer", dependencies: ["DormerCore"]),
        .executableTarget(name: "dormer-cli", dependencies: ["DormerCore"]),
        .testTarget(name: "DormerCoreTests", dependencies: ["DormerCore"]),
    ],
    swiftLanguageModes: [.v5]
)
