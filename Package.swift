// swift-tools-version: 6.0
import PackageDescription

let settings: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "GoodScroll",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "GoodScrollCore", swiftSettings: settings),
        .executableTarget(name: "GoodScroll", dependencies: ["GoodScrollCore"], swiftSettings: settings),
        .testTarget(name: "GoodScrollCoreTests", dependencies: ["GoodScrollCore"], swiftSettings: settings),
    ]
)
