// swift-tools-version: 6.4
import PackageDescription

let v5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "PeepShow",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "PeepShow", targets: ["PeepShow"]),
        .executable(name: "peepshow-dump", targets: ["peepshow-dump"]),
    ],
    targets: [
        .target(name: "PeepShowCore", swiftSettings: v5),
        .target(name: "PeepShowSystem", dependencies: ["PeepShowCore"], swiftSettings: v5),
        .executableTarget(name: "PeepShow", dependencies: ["PeepShowSystem"], swiftSettings: v5),
        .executableTarget(name: "peepshow-dump", dependencies: ["PeepShowSystem"], swiftSettings: v5),
        .testTarget(name: "PeepShowCoreTests", dependencies: ["PeepShowCore"], swiftSettings: v5),
    ]
)
