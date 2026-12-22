import CoreGraphics
import Foundation
import TelemetryKit

public struct RGBA: Hashable, Codable, Sendable {
    public var r, g, b, a: Double
    public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
    public init(hex: UInt32, _ a: Double = 1) { self.init(Double(hex >> 16 & 255) / 255, Double(hex >> 8 & 255) / 255, Double(hex & 255) / 255, a) }
    public var cg: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
    public func opacity(_ k: Double) -> RGBA { RGBA(r, g, b, a * k) }
    public func mix(_ o: RGBA, _ f: Double) -> RGBA { let k = min(max(f, 0), 1); return RGBA(r + (o.r - r) * k, g + (o.g - g) * k, b + (o.b - b) * k, a + (o.a - a) * k) }
    public static let white = RGBA(1, 1, 1), black = RGBA(0, 0, 0)
}

public struct Palette: Hashable, Codable, Sendable {
    public var main = RGBA(hex: 0xFF9F1C), path = RGBA(hex: 0x2EC4FF), text = RGBA.white
    public var up = RGBA(hex: 0xFF4D3D), down = RGBA(hex: 0x35D07F), shade = RGBA(hex: 0x0A0F17, 0.5)
    public init() {}
    public init(_ main: UInt32, _ path: UInt32, _ up: UInt32 = 0xFF4D3D, _ down: UInt32 = 0x35D07F, text: UInt32 = 0xFFFFFF, shade: RGBA = RGBA(hex: 0x0A0F17, 0.5)) {
        self.main = RGBA(hex: main); self.path = RGBA(hex: path); self.up = RGBA(hex: up); self.down = RGBA(hex: down); self.text = RGBA(hex: text); self.shade = shade
    }
}

public enum GaugeStyle: String, Codable, CaseIterable, Sendable {
    case mini, vsTime, scope, circular, completion, gradient, positiveNegative, valueInRange, compass, protractor, tilt, digital, onOff, tape
    case ticksDial, glowingDial, needleDial, arcDial, radialDial, stats, design, image, vsDistance, color
    public var title: String {
        switch self {
        case .mini: "Mini"; case .vsTime: "Vs time"; case .scope: "Scope"; case .circular: "Circular"; case .completion: "Completion"; case .gradient: "Gradient"
        case .positiveNegative: "Positive and negative"; case .valueInRange: "Value in range"; case .compass: "Compass"; case .protractor: "Protractor"; case .tilt: "Tilt"
        case .digital: "Digital"; case .onOff: "On or off"; case .tape: "Tape"; case .ticksDial: "Ticks dial"; case .glowingDial: "Glowing dial"; case .needleDial: "Needle dial"
        case .arcDial: "Arc dial"; case .radialDial: "Radial dial"; case .stats: "Stats"; case .design: "Design"; case .image: "Image"; case .vsDistance: "Vs distance"; case .color: "Colour"
        }
    }
}

/// What a gauge draws. `value` shows one measurement in any style; the rest have their own layout.
public enum GaugeForm: String, Codable, CaseIterable, Sendable {
    case value, path, map, pathCompass, lapTimer, sectorTimes, cornerSpeeds, clock, coordinates, dashboard, attitude, horizon, headingIndicator, turnCoordinator, vsi, altimeter, airspeed
    case windCMG, windCompass, headingBearing, thumbsticks, gForce, orientation, oil, coolant, gears, heartZones, powerZones, sprint, distanceTimer, text, dynamicText, image, video, timecode
}

public struct Part: Hashable, Codable, Sendable {
    public var show = true, size = 1.0, x = 0.0, y = 0.0
    public init(show: Bool = true, size: Double = 1) { self.show = show; self.size = size }
}
public struct TickOptions: Hashable, Codable, Sendable {
    public var show = true, numbers = true, fill = true
    public var length = 1.0, thickness = 1.0
    /// Number of labelled steps. 0 picks a round interval.
    public var count = 0
    public init() {}
}
public enum MapStyle: String, Codable, CaseIterable, Sendable { case none, standard, satellite, hybrid, custom }
public enum ImageMotion: String, Codable, CaseIterable, Sendable { case rotate, scale, progress, move, fade, none }
public enum ClockMode: String, Codable, CaseIterable, Sendable { case dateAndTime, time, date, stopwatch, countdown }
public enum ClockSource: String, Codable, CaseIterable, Sendable { case data, videoFile, custom }

public struct GaugeOptions: Hashable, Codable, Sendable {
    // Text and icons
    public var title = Part(show: false), text = Part(), label = Part(), icon = Part(), ticks = TickOptions()
    public var decimals: Int?
    public var labelText = ""              // replaces the unit
    public var symbol = ""                 // replaces the icon
    // Body
    public var thickness = 1.0
    public var backdrop = true, roundCaps = true, needle = true, horizontal = true
    /// Colour runs from the low colour to the high colour with the value.
    public var adaptive = false
    /// Values at or above this use the high colour, in display units.
    public var warnAbove: Double?
    // Values
    public var minimum: Double?, maximum: Double?
    public var unit = ""                   // empty follows the project
    public var smoothing = 0               // samples averaged on each side
    public var relative = false            // measure from the lowest value
    public var reversed = false
    public var threshold: Double?          // for On or off
    public var onText = "", offText = ""
    // Graphs
    public var seconds = 6.0
    // Path and map
    public var pathWidth = 1.0, markerSize = 1.0
    public var colorBy = ""                // measurement that colours the path
    public var mapStyle = MapStyle.none, mapOpacity = 1.0, margin = 0.08
    public var square = false              // square instead of round
    public var trackUp = true, zoom = 400.0, tilt = 0.0, showAll = true
    public var turn = 0.0                  // turns the contents, not the frame
    // Specials
    public var clock = ClockMode.dateAndTime, clockSource = ClockSource.data, clockFormat = ""
    public var customDate = Date(timeIntervalSince1970: 1_780_000_000)
    public var target = 100.0              // sprint speed in display units, or distance in metres
    public var content = ""                // static text, dynamic text column, or image or video path
    public var alignment = 1               // 0 left, 1 centre, 2 right
    public var motion = ImageMotion.rotate
    public var motionFrom = 0.0, motionTo = 180.0
    public var mediaOffset = 0.0, aspect = 1.0
    public var rows = 5
    public init() {}
}

public struct ColorOverrides: Hashable, Codable, Sendable {
    public var main: RGBA?, path: RGBA?, text: RGBA?, up: RGBA?, down: RGBA?, shade: RGBA?
    public init() {}
}

/// Part of the clip a gauge uses or appears in. Nil ends follow the project.
public struct TrimRange: Hashable, Codable, Sendable { public var start: Double?, end: Double?; public init(start: Double? = nil, end: Double? = nil) { self.start = start; self.end = end } }

public struct Gauge: Hashable, Codable, Sendable, Identifiable {
    public var id = UUID()
    public var name = "Speedometer"
    public var form = GaugeForm.value
    public var style = GaugeStyle.arcDial
    public var metric = "speed"
    public var source: UUID?               // nil picks the first source with this data
    /// Centre as a fraction of the picture, from the top left.
    public var x = 0.5, y = 0.5
    /// Height of a 100-unit design as a fraction of picture height.
    public var size = 0.24
    public var rotation = 0.0, opacity = 1.0
    public var hidden = false, locked = false
    public var colors = ColorOverrides()
    public var options = GaugeOptions()
    /// Data used for paths, graphs, totals and maximums.
    public var data = TrimRange()
    /// Use everything in the file, even outside the exported part.
    public var allData = false
    public var visible = TrimRange()
    public var fade = 0.0
    public init() {}
}

/// An entry in the Add Gauge menu.
public struct GaugeType: Identifiable, Sendable {
    public let name: String, group: String, symbol: String
    public let make: @Sendable () -> Gauge
    public var id: String { name }

    init(_ name: String, _ group: String, _ symbol: String, _ form: GaugeForm = .value, _ metric: String = "speed", _ style: GaugeStyle = .arcDial, _ change: @escaping @Sendable (inout Gauge) -> Void = { _ in }) {
        self.name = name; self.group = group; self.symbol = symbol
        make = { var g = Gauge(); g.name = name; g.form = form; g.metric = metric; g.style = style; change(&g); return g }
    }
    private static func v(_ name: String, _ group: String, _ metric: String, _ style: GaugeStyle, _ change: @escaping @Sendable (inout Gauge) -> Void = { _ in }) -> GaugeType {
        .init(name, group, Metric.named(metric).symbol, .value, metric, style, change)
    }

    public static let all: [GaugeType] = [
        v("Speedometer", "Movement", "speed", .arcDial),
        v("Speedometer (3D)", "Movement", "speed 3d", .arcDial),
        v("Distance", "Movement", "distance", .mini),
        v("Pace", "Movement", "pace", .mini),
        v("Altitude", "Movement", "alt", .mini),
        v("Height above start", "Movement", "relative alt", .mini),
        v("Altitude vs distance", "Movement", "alt", .vsDistance),
        v("Slope", "Movement", "slope", .tilt),
        v("Elevation gain", "Movement", "elevation gain", .mini),
        v("Elevation loss", "Movement", "elevation loss", .mini),
        v("Vertical speed", "Movement", "vertical speed", .positiveNegative),
        .init("Acceleration (GPS)", "Movement", "g.circle", .gForce, "gps accel"),
        v("Longitudinal acceleration (GPS)", "Movement", "gps accel long", .positiveNegative),
        v("Lateral acceleration (GPS)", "Movement", "gps accel lat", .positiveNegative),
        v("Acceleration (speed-based)", "Movement", "speed accel", .positiveNegative),
        .init("Accelerometer", "Movement", "move.3d", .gForce, "accel x"),
        v("Accelerometer total", "Movement", "accel total", .scope),
        v("Accelerometer X", "Movement", "accel x", .scope), v("Accelerometer Y", "Movement", "accel y", .scope), v("Accelerometer Z", "Movement", "accel z", .scope),
        v("Gyroscope X", "Movement", "gyro x", .scope), v("Gyroscope Y", "Movement", "gyro y", .scope), v("Gyroscope Z", "Movement", "gyro z", .scope),
        v("Lean angle", "Movement", "roll", .tilt), v("Lean angle (2 wheel)", "Movement", "gps lean", .tilt), v("Pitch angle", "Movement", "pitch", .tilt),
        .init("Orientation", "Movement", "cube", .orientation),
        v("Distance home", "Movement", "distance home", .mini),

        .init("GPS path", "Maps and direction", "point.bottomleft.forward.to.point.topright.scurvepath", .path),
        .init("Dynamic map", "Maps and direction", "map.fill", .map) { $0.options.mapStyle = .standard; $0.size = 0.32 },
        .init("GPS path and compass", "Maps and direction", "safari", .pathCompass),
        v("Bearing", "Maps and direction", "bearing", .compass), v("Heading", "Maps and direction", "heading", .compass),
        .init("Heading and bearing", "Maps and direction", "location.north.circle", .headingBearing),
        v("Course made good", "Maps and direction", "cmg", .compass), v("Velocity made good", "Maps and direction", "vmg", .mini),
        .init("Coordinates", "Maps and direction", "mappin.and.ellipse", .coordinates) { $0.options.symbol = "mappin.and.ellipse" },

        .init("Time and date", "Time and laps", "clock.fill", .clock),
        .init("Stopwatch", "Time and laps", "stopwatch.fill", .clock) { $0.options.clock = .stopwatch },
        .init("Lap timer", "Time and laps", "flag.checkered", .lapTimer),
        .init("Sector times", "Time and laps", "flag.2.crossed.fill", .sectorTimes),
        .init("Corner speeds", "Time and laps", "arrow.triangle.turn.up.right.diamond.fill", .cornerSpeeds),
        .init("Zero to speed", "Time and laps", "gauge.with.dots.needle.100percent", .sprint),
        .init("Distance timer", "Time and laps", "ruler.fill", .distanceTimer) { $0.options.target = 402.336 },
        .init("Timecode", "Time and laps", "timer", .timecode),

        v("Heart rate", "Body", "heart rate", .mini), .init("Heart rate zones", "Body", "heart.text.square.fill", .heartZones, "heart rate"),
        v("Cadence", "Body", "cadence", .mini), v("Power", "Body", "power", .arcDial), .init("Power zones", "Body", "bolt.square.fill", .powerZones, "power"),
        v("Power to body weight", "Body", "power to weight", .mini), v("Thermometer", "Body", "temperature", .mini),

        .init("Dashboard", "Vehicle", "car.fill", .dashboard), v("Engine RPM", "Vehicle", "engine", .needleDial), v("Gear", "Vehicle", "gear", .color),
        .init("Gears (bike)", "Vehicle", "gearshape.2.fill", .gears), v("Throttle", "Vehicle", "throttle", .completion) { $0.options.horizontal = false },
        v("Brake", "Vehicle", "brake", .completion) { $0.options.horizontal = false; $0.colors.main = RGBA(hex: 0xFF4D3D) }, v("Brake pressure", "Vehicle", "brake pressure", .completion) { $0.options.horizontal = false },
        v("Brake light", "Vehicle", "brake", .onOff) { $0.options.onText = "BRAKE"; $0.options.threshold = 1; $0.colors.main = RGBA(hex: 0xFF4D3D) },
        v("Steering wheel", "Vehicle", "steering", .image) { $0.options.motionFrom = -180; $0.options.motionTo = 180 },
        .init("Oil temperature and pressure", "Vehicle", "oilcan.fill", .oil), .init("Coolant temperature and pressure", "Vehicle", "thermometer.and.liquid.waves", .coolant),
        v("Fuel level", "Vehicle", "fuel", .gradient) { $0.colors.up = Palette().down; $0.colors.down = Palette().up }, v("Battery", "Vehicle", "battery", .completion), v("Battery volts", "Vehicle", "battery volts", .mini), v("Current", "Vehicle", "current", .mini),
        v("Motor temperature", "Vehicle", "motor temperature", .mini), v("Controller temperature", "Vehicle", "controller temperature", .mini), v("Battery temperature", "Vehicle", "battery temperature", .mini),

        .init("Airspeed indicator", "Aircraft and drone", "airplane", .airspeed, "ias"), .init("Altimeter", "Aircraft and drone", "barometer", .altimeter, "alt"),
        .init("Attitude indicator", "Aircraft and drone", "airplane.circle", .attitude), .init("Head-up horizon", "Aircraft and drone", "viewfinder", .horizon), .init("Heading indicator", "Aircraft and drone", "safari.fill", .headingIndicator),
        .init("Turn coordinator", "Aircraft and drone", "arrow.turn.up.right", .turnCoordinator), .init("Vertical speed indicator", "Aircraft and drone", "arrow.up.arrow.down.circle", .vsi, "vertical speed"),
        v("Gimbal pitch", "Aircraft and drone", "gimbal pitch", .tilt), v("Gimbal heading", "Aircraft and drone", "gimbal yaw", .compass),
        .init("Thumbsticks", "Aircraft and drone", "gamecontroller.fill", .thumbsticks),

        v("Depth", "Water and wind", "depth", .tape), v("Dive speed", "Water and wind", "dive speed", .mini), v("Wind speed", "Water and wind", "wind speed", .mini),
        .init("Wind direction and speed", "Water and wind", "wind", .windCompass), .init("Wind and course", "Water and wind", "sailboat.fill", .windCMG),

        v("ISO", "Camera", "iso", .mini), v("Shutter speed", "Camera", "shutter", .mini), v("White balance", "Camera", "white balance", .mini), v("F-number", "Camera", "f-number", .mini), v("Focal length", "Camera", "focal length", .mini),

        .init("Title", "Text and pictures", "textformat", .text) { $0.options.content = "Title" },
        .init("Dynamic text", "Text and pictures", "text.bubble.fill", .dynamicText),
        .init("Watermark", "Text and pictures", "signature", .text) { $0.options.content = "Your name"; $0.opacity = 0.5; $0.size = 0.1; $0.x = 0.9; $0.y = 0.95 },
        .init("Picture", "Text and pictures", "photo.fill", .image), .init("Video in picture", "Text and pictures", "pip.fill", .video) { $0.size = 0.3; $0.options.aspect = 16 / 9 },
        v("Rotating picture", "Text and pictures", "speed", .image), v("Scaling picture", "Text and pictures", "speed", .image) { $0.options.motion = .scale; $0.options.motionFrom = 0.3; $0.options.motionTo = 1 },
        v("Progress picture", "Text and pictures", "distance", .image) { $0.options.motion = .progress }, v("Compass picture", "Text and pictures", "bearing", .image) { $0.options.motionTo = 360 },
        v("Slope picture", "Text and pictures", "slope", .image) { $0.options.motionFrom = 20; $0.options.motionTo = -20; $0.options.minimum = -36.4; $0.options.maximum = 36.4 },
        v("Lean angle picture", "Text and pictures", "gps lean", .image) { $0.options.motionFrom = -60; $0.options.motionTo = 60 },
        v("G-force picture", "Text and pictures", "gps accel lat", .image) { $0.options.motion = .move },
        v("Custom data", "Custom", "", .mini),
    ]
    public static let groups: [String] = all.reduce(into: []) { if !$0.contains($1.group) { $0.append($1.group) } }
}

/// Settings shared by every gauge in a project.
public struct Look: Hashable, Codable, Sendable {
    public var palette = Palette()
    public var font = ""                   // empty uses the system font
    public var shadow = 0.5, textBorder = 0.0
    public var units = UnitSystem.metric
    /// Units chosen for particular quantities, by quantity name.
    public var unitChoice: [String: String] = [:]
    public init() {}
    public func unit(_ q: Quantity, _ choice: String) -> DisplayUnit {
        q.units.first { $0.symbol == choice } ?? unitChoice[q.rawValue].flatMap { s in q.units.first { $0.symbol == s } } ?? units.unit(for: q)
    }
}

/// Reads saved settings from older or newer versions: anything missing keeps its default.
public enum Lenient {
    public static func decode<T: Codable>(_ d: Data, over base: T, elements: [String: Any] = [:]) throws -> T {
        let saved = try JSONSerialization.jsonObject(with: d)
        let start = try JSONSerialization.jsonObject(with: JSONEncoder().encode(base))
        return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: merge(start, saved, elements)))
    }
    public static func template<T: Encodable>(_ v: T) -> Any { (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(v))) ?? [:] }
    private static func merge(_ a: Any, _ b: Any, _ elements: [String: Any], _ key: String = "") -> Any {
        if let a = a as? [String: Any], let b = b as? [String: Any] { return a.merging(b) { merge($0, $1, elements) }.reduce(into: [String: Any]()) { out, p in out[p.key] = (b[p.key] as? [Any]) != nil ? merge(p.value, b[p.key]!, elements, p.key) : p.value } }
        if let list = b as? [Any], let t = elements[key] { return list.map { merge(t, $0, elements) } }
        return b
    }
}
