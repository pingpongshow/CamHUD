// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RideGauge",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TelemetryKit", targets: ["TelemetryKit"]),
        .library(name: "GaugeKit", targets: ["GaugeKit"]),
        .library(name: "RenderKit", targets: ["RenderKit"]),
        .executable(name: "ridegauge", targets: ["ridegauge"]),
    ],
    targets: [
        .target(name: "TelemetryKit"),
        .target(name: "GaugeKit", dependencies: ["TelemetryKit"]),
        .target(name: "RenderKit", dependencies: ["TelemetryKit", "GaugeKit"]),
        .target(name: "TelemetryFixtures"),
        .executableTarget(name: "ridegauge", dependencies: ["TelemetryKit", "GaugeKit", "RenderKit", "TelemetryFixtures"]),
        .testTarget(name: "RideGaugeTests", dependencies: ["TelemetryKit", "GaugeKit", "RenderKit", "TelemetryFixtures"]),
    ],
    swiftLanguageModes: [.v5]
)
