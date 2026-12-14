// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tokometer",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Tokometer"),
        .testTarget(name: "TokometerTests", dependencies: ["Tokometer"]),
    ]
)
