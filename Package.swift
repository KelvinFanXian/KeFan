// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "KeFan",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "KeFanCore"),
        .executableTarget(name: "KeFan", dependencies: ["KeFanCore"]),
        .executableTarget(name: "KeFanService", dependencies: ["KeFanCore"]),
        .testTarget(name: "KeFanTests", dependencies: ["KeFanCore", "KeFan"]),
    ]
)
