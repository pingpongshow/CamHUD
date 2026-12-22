// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CamHUD",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "TelemetryKit", targets: ["TelemetryKit"]),
        .library(name: "GaugeKit", targets: ["GaugeKit"]),
        .library(name: "RenderKit", targets: ["RenderKit"]),
        .executable(name: "camhud", targets: ["camhud"]),
        .executable(name: "CamHUDApp", targets: ["CamHUDApp"]),
    ],
    targets: [
        .target(name: "TelemetryKit"),
        .target(name: "GaugeKit", dependencies: ["TelemetryKit"]),
        .target(name: "RenderKit", dependencies: ["TelemetryKit", "GaugeKit"]),
        .target(name: "TelemetryFixtures"),
        .executableTarget(name: "camhud", dependencies: ["TelemetryKit", "GaugeKit", "RenderKit", "TelemetryFixtures"]),
        .executableTarget(name: "CamHUDApp", dependencies: ["TelemetryKit", "GaugeKit", "RenderKit"]),
        .testTarget(name: "CamHUDTests", dependencies: ["TelemetryKit", "GaugeKit", "RenderKit", "TelemetryFixtures", "CamHUDApp"]),
    ],
    swiftLanguageModes: [.v5]
)
