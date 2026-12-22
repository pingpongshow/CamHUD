import Foundation
import GaugeKit
import TelemetryKit

/// A ready-made layout. These are RideGauge's own designs.
public struct Preset: Identifiable, Sendable {
    public let name: String, symbol: String, about: String
    public let gauges: [Gauge]
    public let palette: Palette?
    public let units: UnitSystem?
    public let choice: [String: String]
    public var drawers: Drawers?
    public var id: String { name }

    init(_ name: String, _ symbol: String, _ about: String, _ palette: Palette? = nil, units: UnitSystem? = nil, choice: [String: String] = [:], drawers: Drawers? = nil, gauges: [Gauge]) {
        self.name = name; self.symbol = symbol; self.about = about; self.palette = palette; self.units = units; self.choice = choice; self.drawers = drawers; self.gauges = gauges
    }

    static func g(_ type: String, _ x: Double, _ y: Double, _ size: Double, _ style: GaugeStyle? = nil, _ change: (inout Gauge) -> Void = { _ in }) -> Gauge {
        guard let t = GaugeType.all.first(where: { $0.name == type }) else { fatalError("No gauge called \(type)") }
        var q = t.make(); q.x = x; q.y = y; q.size = size; if let style { q.style = style }; change(&q); return q
    }
    static func bottom(_ h: Double) -> Drawers { var d = Drawers(); d.bottom = h; d.soft = true; return d }

    public func apply(to p: inout Project) {
        p.gauges = gauges.map { var g = $0; g.id = UUID(); return g }
        if let palette { p.look.palette = palette }
        if let units { p.look.units = units }
        for (k, v) in choice { p.look.unitChoice[k] = v }
        p.drawers = drawers ?? Drawers()
    }
    /// The same layout without gauges the data can't fill.
    public static func trimmed(_ gauges: [Gauge], for e: GaugeEnvironment) -> [Gauge] { gauges.filter { Preset.hasData($0, e) } }

    /// Whether the loaded data can fill this gauge.
    public static func hasData(_ g: Gauge, _ e: GaugeEnvironment) -> Bool {
        func any(_ m: String...) -> Bool { m.contains { id in e.source(for: g, metric: id) != nil } }
        switch g.form {
        case .value: return any(g.metric)
        case .path, .map, .pathCompass, .lapTimer, .sectorTimes, .coordinates: return any("track")
        case .cornerSpeeds, .sprint, .dashboard: return any("speed")
        case .distanceTimer: return any("distance")
        case .attitude, .horizon, .orientation: return any("roll", "pitch")
        case .headingIndicator: return any("heading", "bearing")
        case .headingBearing: return any("heading") && any("bearing")
        case .turnCoordinator: return any("turn rate")
        case .vsi: return any("vertical speed")
        case .altimeter: return any("alt")
        case .airspeed: return any("ias", "tas", "speed")
        case .windCMG, .windCompass: return any("wind direction", "wind speed")
        case .thumbsticks: return any("stick throttle", "stick aileron")
        case .gForce: return any(g.metric.hasPrefix("accel") ? "accel x" : "gps accel")
        case .oil: return any("oil temperature", "oil pressure")
        case .coolant: return any("coolant temperature", "coolant pressure")
        case .gears: return any("front gear", "rear gear")
        case .heartZones: return any("heart rate")
        case .powerZones: return any("power")
        case .dynamicText: return e.sources.contains { !$0.data.recording.texts.isEmpty }
        case .clock, .timecode, .text, .image, .video: return true
        }
    }

    public static let all: [Preset] = [
        .init("Basic", "square.grid.2x2", "Speed, route, distance and altitude", gauges: [
            g("Speedometer", 0.09, 0.84, 0.26), g("GPS path", 0.91, 0.83, 0.24), g("Distance", 0.24, 0.93, 0.18), g("Altitude", 0.38, 0.93, 0.18)]),
        .init("Bottom row", "rectangle.bottomthird.inset.filled", "Everything in one line under the action", drawers: bottom(0.2), gauges: [
            g("Speedometer", 0.1, 0.915, 0.2, .mini), g("Distance", 0.26, 0.915, 0.2), g("Altitude", 0.42, 0.915, 0.2), g("Slope", 0.58, 0.915, 0.2, .mini), g("Heart rate", 0.74, 0.915, 0.2), g("GPS path", 0.92, 0.905, 0.15)]),
        .init("Cycling", "bicycle", "Speed, heart rate, power, cadence, climb", Palette(0xFFD23F, 0x4DA3FF), gauges: [
            g("Speedometer", 0.085, 0.84, 0.26, .ticksDial), g("Power", 0.22, 0.86, 0.2), g("Heart rate zones", 0.89, 0.06, 0.15), g("Cadence", 0.355, 0.94, 0.17), g("Slope", 0.36, 0.83, 0.13),
            g("Altitude vs distance", 0.85, 0.9, 0.17), g("Distance", 0.08, 0.055, 0.17), g("GPS path", 0.93, 0.68, 0.2), g("Gears (bike)", 0.49, 0.93, 0.15)]),
        .init("Moto circuit", "motorcycle.fill", "Lap times, lean angle and speed", Palette(0xFF4D3D, 0xFFD23F), gauges: [
            g("Speedometer", 0.5, 0.86, 0.26, .glowingDial), g("Lean angle (2 wheel)", 0.32, 0.88, 0.2), g("Acceleration (GPS)", 0.68, 0.87, 0.2), g("Lap timer", 0.09, 0.13, 0.17), g("GPS path", 0.92, 0.17, 0.25), g("Corner speeds", 0.92, 0.84, 0.17), g("Gear", 0.09, 0.88, 0.16)]),
        .init("Car circuit", "flag.checkered", "Lap times, G-force, dashboard and pedals", Palette(0xFF9F1C, 0x2EC4FF), gauges: [
            g("Dashboard", 0.5, 0.86, 0.22), g("Acceleration (GPS)", 0.1, 0.84, 0.24), g("Throttle", 0.2, 0.85, 0.16), g("Brake", 0.262, 0.85, 0.16), g("Lap timer", 0.09, 0.13, 0.17), g("Sector times", 0.09, 0.4, 0.15), g("GPS path", 0.91, 0.18, 0.26), g("Steering wheel", 0.9, 0.86, 0.2)]),
        .init("Moto road", "road.lanes", "Speed, lean, altitude and map", Palette(0x35D07F, 0x2EC4FF), gauges: [
            g("Speedometer", 0.09, 0.84, 0.26, .needleDial), g("Lean angle (2 wheel)", 0.24, 0.9, 0.17), g("Dynamic map", 0.9, 0.8, 0.32), g("Altitude", 0.38, 0.94, 0.17), g("Time and date", 0.92, 0.06, 0.17), g("Distance", 0.52, 0.94, 0.17)]),
        .init("Car road", "car.fill", "Speed, map, time and route facts", Palette(0x2EC4FF, 0xFF9F1C), gauges: [
            g("Speedometer", 0.09, 0.84, 0.27), g("Dynamic map", 0.9, 0.79, 0.34) { $0.options.square = true; $0.options.tilt = 45 }, g("Bearing", 0.215, 0.87, 0.18), g("Altitude", 0.34, 0.94, 0.17), g("Distance", 0.48, 0.94, 0.17), g("Time and date", 0.92, 0.06, 0.17)]),
        .init("Dashcam", "camera.fill", "Plain facts along the bottom", Palette(0xFFFFFF, 0x2EC4FF), drawers: { var d = Drawers(); d.bottom = 0.075; return d }(), gauges: [
            g("Time and date", 0.09, 0.963, 0.16) { $0.options.clockFormat = "yyyy-MM-dd HH:mm:ss"; $0.options.backdrop = false }, g("Speedometer", 0.33, 0.963, 0.13, .mini) { $0.options.backdrop = false; $0.options.icon.show = false },
            g("Coordinates", 0.57, 0.963, 0.13) { $0.options.backdrop = false }, g("Bearing", 0.76, 0.963, 0.13, .mini) { $0.options.backdrop = false }, g("Altitude", 0.91, 0.963, 0.13) { $0.options.backdrop = false }]),
        .init("Crash analysis", "exclamationmark.triangle.fill", "Forces, speed history and exact time", Palette(0xFF9F1C, 0x2EC4FF), gauges: [
            g("Speedometer", 0.12, 0.89, 0.16, .vsTime), g("Acceleration (GPS)", 0.92, 0.84, 0.26), g("Accelerometer total", 0.34, 0.89, 0.18), g("Longitudinal acceleration (GPS)", 0.57, 0.85, 0.16), g("Lateral acceleration (GPS)", 0.57, 0.945, 0.16), g("Brake light", 0.75, 0.93, 0.16),
            g("Timecode", 0.08, 0.05, 0.2), g("Coordinates", 0.92, 0.05, 0.16), g("GPS path", 0.92, 0.24, 0.24)]),
        .init("Aviation", "airplane", "The classic six instruments", Palette(0xFF9F1C, 0x2EC4FF), units: .nautical, gauges: [
            g("Airspeed indicator", 0.08, 0.63, 0.23), g("Attitude indicator", 0.22, 0.63, 0.23), g("Altimeter", 0.36, 0.63, 0.23), g("Turn coordinator", 0.08, 0.87, 0.23), g("Heading indicator", 0.22, 0.87, 0.23), g("Vertical speed indicator", 0.36, 0.87, 0.23), g("Dynamic map", 0.9, 0.81, 0.32) { $0.options.zoom = 6000 }]),
        .init("Glass cockpit", "rectangle.split.3x1", "Modern flight display: horizon between tapes", Palette(0xFFD23F, 0x2EC4FF), units: .nautical, gauges: [
            g("Airspeed indicator", 0.09, 0.76, 0.36) { $0.form = .value; $0.style = .tape; $0.name = "Airspeed" }, g("Attitude indicator", 0.272, 0.76, 0.36) { $0.options.square = true }, g("Altitude", 0.454, 0.76, 0.36, .tape),
            g("Vertical speed", 0.61, 0.92, 0.2, .mini), g("Heading indicator", 0.61, 0.72, 0.26), g("Dynamic map", 0.89, 0.8, 0.32) { $0.options.zoom = 6000 }]),
        .init("Plane head-up display", "viewfinder", "Tapes and horizon in green", Palette(0x5CFF8F, 0x5CFF8F, text: 0x5CFF8F, shade: RGBA(0, 0, 0, 0.12)), units: .nautical, gauges: [
            g("Airspeed indicator", 0.29, 0.5, 0.36) { $0.form = .value; $0.style = .tape; $0.name = "Airspeed" }, g("Altitude", 0.71, 0.5, 0.36, .tape), g("Heading", 0.5, 0.16, 0.26, .protractor), g("Head-up horizon", 0.5, 0.52, 0.46), g("Vertical speed", 0.86, 0.5, 0.18, .mini), g("Acceleration (GPS)", 0.155, 0.5, 0.18)]),
        .init("Drone", "paperplane.fill", "Height, distance home, gimbal and camera", Palette(0x2EC4FF, 0xFFD23F), gauges: [
            g("Height above start", 0.07, 0.94, 0.17), g("Speedometer", 0.2, 0.94, 0.17, .mini), g("Vertical speed", 0.35, 0.94, 0.15), g("Distance home", 0.5, 0.94, 0.17), g("Battery", 0.91, 0.05, 0.15), g("Dynamic map", 0.91, 0.82, 0.28), g("Gimbal pitch", 0.65, 0.93, 0.14), g("Thumbsticks", 0.09, 0.8, 0.15),
            g("ISO", 0.06, 0.05, 0.13), g("Shutter speed", 0.17, 0.05, 0.13), g("F-number", 0.28, 0.05, 0.13), g("White balance", 0.39, 0.05, 0.13)]),
        .init("Sailing", "sailboat.fill", "Wind, course, speed in knots", Palette(0x2EC4FF, 0xFFD23F), units: .nautical, gauges: [
            g("Wind and course", 0.1, 0.82, 0.3), g("Wind direction and speed", 0.27, 0.85, 0.22), g("Speedometer", 0.42, 0.93, 0.2, .mini), g("Velocity made good", 0.57, 0.93, 0.2), g("Heading", 0.5, 0.1, 0.24, .protractor), g("Lean angle", 0.72, 0.9, 0.17), g("GPS path", 0.91, 0.83, 0.27)]),
        .init("Skiing", "figure.skiing.downhill", "Speed, slope, drop and run profile", Palette(0x4DA3FF, 0xFFFFFF), gauges: [
            g("Speedometer", 0.09, 0.84, 0.26, .radialDial), g("Slope", 0.23, 0.9, 0.17), g("Altitude vs distance", 0.86, 0.9, 0.18), g("Elevation loss", 0.38, 0.94, 0.17), g("Distance", 0.52, 0.94, 0.17), g("Acceleration (GPS)", 0.93, 0.68, 0.18), g("Thermometer", 0.08, 0.055, 0.16)]),
        .init("Diving", "water.waves", "Depth, dive speed and temperature", Palette(0x2EC4FF, 0x7CF5E6), gauges: [
            g("Depth", 0.07, 0.68, 0.3), g("Depth", 0.8, 0.88, 0.2, .vsTime) { $0.options.icon.show = true }, g("Dive speed", 0.21, 0.94, 0.17), g("Thermometer", 0.36, 0.94, 0.17), g("Stopwatch", 0.08, 0.055, 0.18), g("Heart rate", 0.51, 0.94, 0.17)]),
        .init("Skydiving", "arrow.down.to.line", "Height, fall speed and heading", Palette(0xFF9F1C, 0x2EC4FF), choice: ["verticalSpeed": "km/h"], gauges: [
            g("Height above start", 0.07, 0.6, 0.32, .tape), g("Vertical speed", 0.21, 0.88, 0.24, .needleDial), g("Speedometer", 0.36, 0.88, 0.22), g("Bearing", 0.5, 0.89, 0.2), g("Acceleration (speed-based)", 0.88, 0.94, 0.16), g("Altitude", 0.86, 0.13, 0.18, .vsTime), g("Stopwatch", 0.08, 0.055, 0.18)]),
        .init("eFoil", "figure.surfing", "Speed, battery, power, tilt and temperatures", Palette(0x2EE6C5, 0x4DA3FF), gauges: [
            g("Speedometer", 0.09, 0.84, 0.27), g("Power", 0.23, 0.87, 0.2), g("Battery", 0.9, 0.05, 0.16), g("Lean angle", 0.37, 0.9, 0.16), g("Pitch angle", 0.49, 0.9, 0.16), g("Motor temperature", 0.07, 0.05, 0.14), g("Controller temperature", 0.185, 0.05, 0.14), g("Battery temperature", 0.3, 0.05, 0.14),
            g("GPS path", 0.91, 0.82, 0.27), g("Distance", 0.62, 0.94, 0.17), g("Speedometer", 0.9, 0.17, 0.1, .stats) { $0.name = "Speed summary"; $0.size = 0.14 }]),
        .init("Fitness", "figure.run", "Pace, heart rate zones, time and distance", Palette(0xFF5C8A, 0x4DA3FF), gauges: [
            g("Pace", 0.075, 0.94, 0.18), g("Heart rate zones", 0.25, 0.935, 0.17), g("Distance", 0.42, 0.94, 0.18), g("Stopwatch", 0.08, 0.055, 0.19), g("Elevation gain", 0.565, 0.94, 0.18), g("Cadence", 0.71, 0.94, 0.18), g("GPS path", 0.92, 0.85, 0.24)]),
        .init("Text only", "textformat", "Numbers without decoration", gauges: [
            g("Speedometer", 0.12, 0.9, 0.3, .mini) { plain(&$0) }, g("Distance", 0.32, 0.92, 0.2) { plain(&$0) }, g("Altitude", 0.48, 0.92, 0.2) { plain(&$0) }, g("Heart rate", 0.64, 0.92, 0.2) { plain(&$0) }, g("Time and date", 0.9, 0.93, 0.18) { plain(&$0) }]),
        .init("Digital", "digitalcrown.horizontal.press.fill", "Lit segments and glowing dials", Palette(0x34E7FF, 0xFF3DAE, text: 0xCFF8FF, shade: RGBA(hex: 0x03060A, 0.7)), gauges: [
            g("Speedometer", 0.125, 0.88, 0.23, .digital), g("Engine RPM", 0.32, 0.86, 0.24, .glowingDial), g("Altitude", 0.505, 0.9, 0.18, .digital), g("Heart rate", 0.69, 0.9, 0.18, .digital), g("GPS path", 0.91, 0.84, 0.25), g("Longitudinal acceleration (GPS)", 0.1, 0.06, 0.17)]),
        .init("Fullscreen map", "map.fill", "A map across the whole picture, for route videos", gauges: [
            g("Dynamic map", 0.5, 0.5, 1.8) { $0.options.square = true; $0.options.thickness = 0; $0.options.trackUp = false; $0.options.zoom = 1200; $0.options.markerSize = 0.25; $0.options.pathWidth = 0.3; $0.options.label.show = false }, g("Speedometer", 0.09, 0.84, 0.25), g("Distance", 0.24, 0.93, 0.18), g("Altitude", 0.38, 0.93, 0.18)]),
        .init("360 video", "pano.fill", "Gauges grouped for a screen inside 360 video", gauges: [
            g("Speedometer", 0.2, 0.55, 0.5), g("GPS path", 0.8, 0.55, 0.45), g("Altitude", 0.5, 0.45, 0.36), g("Distance", 0.5, 0.68, 0.36)]),
        .init("Sync assistant", "arrow.left.arrow.right", "Big graphs that make it easy to line data up", gauges: [
            g("Speedometer", 0.14, 0.86, 0.22, .scope) { $0.options.seconds = 10 }, g("Lateral acceleration (GPS)", 0.4, 0.86, 0.22, .scope) { $0.options.seconds = 10 }, g("Speedometer", 0.7, 0.83, 0.3), g("Bearing", 0.9, 0.83, 0.26), g("Timecode", 0.1, 0.06, 0.24), g("GPS path", 0.9, 0.2, 0.3)]),
    ]
    private static func plain(_ g: inout Gauge) { g.options.backdrop = false; g.options.icon.show = false }
}

/// Layouts the user saved, kept with the app's settings.
public enum SavedPatterns {
    public struct Pattern: Codable, Sendable { public var gauges: [Gauge], look: Look, drawers: Drawers }
    public static var folder: URL { FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("RideGauge/Patterns") }
    public static func names(_ folder: URL = folder) -> [String] { ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter { $0.pathExtension == "pattern" }.map { $0.deletingPathExtension().lastPathComponent }.sorted() }

    /// Keeps the design but not anything tied to one video: trims, times and data choices.
    public static func save(_ p: Project, name: String, _ folder: URL = folder) throws {
        let clean = name.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-").trimmingCharacters(in: .whitespaces)
        guard !clean.isEmpty, !clean.hasPrefix(".") else { throw TelemetryError.unsupported("Give the pattern a name.") }
        let g = p.gauges.map { var g = $0; g.source = nil; g.data = TrimRange(); g.visible = TrimRange(); return g }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(Pattern(gauges: g, look: p.look, drawers: p.drawers)).write(to: folder.appendingPathComponent(clean + ".pattern"), options: .atomic)
    }
    public static func load(_ name: String, _ folder: URL = folder) throws -> Pattern { try open(folder.appendingPathComponent(name + ".pattern")) }
    public static func open(_ u: URL) throws -> Pattern { try Lenient.decode(try Data(contentsOf: u), over: Pattern(gauges: [], look: Look(), drawers: Drawers()), elements: ["gauges": Lenient.template(Gauge())]) }
    public static func delete(_ name: String, _ folder: URL = folder) throws { try FileManager.default.removeItem(at: folder.appendingPathComponent(name + ".pattern")) }
    public static func apply(_ q: Pattern, to p: inout Project) { p.gauges = q.gauges.map { var g = $0; g.id = UUID(); return g }; p.look = q.look; p.drawers = q.drawers }
}
