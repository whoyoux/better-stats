// swift-tools-version:6.3
import PackageDescription

let package = Package(
    name: "BetterStats",
    platforms: [.macOS(.v15)],
    targets: [
        // Samplers and logic. No UI frameworks here.
        .target(name: "BetterStatsCore"),
        .executableTarget(
            name: "BetterStats",
            dependencies: ["BetterStatsCore"],
            // The app target is UI code, so it lives on the main actor unless it opts out.
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "BetterStatsCoreTests", dependencies: ["BetterStatsCore"]),
    ]
)
