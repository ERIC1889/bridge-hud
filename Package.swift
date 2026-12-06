// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "BridgeHUD",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "HUDCore"),
        .executableTarget(
            name: "BridgeHUD",
            dependencies: ["HUDCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "HookRelay",
            dependencies: ["HUDCore"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "HUDCoreTests", dependencies: ["HUDCore"]),
    ]
)
