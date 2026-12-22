import Foundation

public enum Quantity: String, Codable, Sendable, CaseIterable {
    case none, speed, distance, altitude, acceleration, angle, slope, angularRate, temperature, pressure, power, percent
    case voltage, current, heartRate, perMinute, rpm, pace, verticalSpeed, time, powerRatio, kelvin, shutter, fNumber, focal

    /// Display units. The first is the default. `scale` and `shift` convert from the stored SI value.
    public var units: [DisplayUnit] {
        func u(_ s: String, _ k: Double, _ shift: Double = 0) -> DisplayUnit { DisplayUnit(symbol: s, scale: k, shift: shift) }
        switch self {
        case .speed: return [u("km/h", 3.6), u("mph", 2.2369362921), u("kn", 1.9438444924), u("m/s", 1), u("ft/s", 3.280839895)]
        case .distance: return [u("km", 0.001), u("mi", 1 / 1609.344), u("NM", 1 / 1852), u("m", 1), u("ft", 3.280839895), u("yd", 1.0936132983)]
        case .altitude: return [u("m", 1), u("ft", 3.280839895)]
        case .acceleration: return [u("g", 1 / 9.80665), u("m/s²", 1), u("ft/s²", 3.280839895)]
        case .angle: return [u("°", 1), u("rad", .pi / 180)]
        case .slope: return [u("%", 1), u("°", 1)]          // converted specially
        case .angularRate: return [u("°/s", 180 / .pi), u("rad/s", 1), u("rpm", 60 / (2 * .pi))]
        case .temperature: return [u("°C", 1), u("°F", 1.8, 32), u("K", 1, 273.15)]
        case .pressure: return [u("bar", 1e-5), u("psi", 1.450377377e-4), u("kPa", 1e-3), u("hPa", 1e-2), u("inHg", 2.95299831e-4)]
        case .power: return [u("W", 1), u("kW", 0.001), u("hp", 1 / 745.69987)]
        case .percent: return [u("%", 1)]
        case .voltage: return [u("V", 1)]
        case .current: return [u("A", 1)]
        case .heartRate: return [u("bpm", 1)]
        case .perMinute, .rpm: return [u("rpm", 1), u("rpm x1000", 0.001)]
        case .pace: return [u("min/km", 1000), u("min/mi", 1609.344), u("min/500m", 500)]
        case .verticalSpeed: return [u("m/s", 1), u("ft/min", 196.8503937), u("m/min", 60), u("km/h", 3.6)]
        case .time: return [u("s", 1), u("min", 1 / 60)]
        case .powerRatio: return [u("W/kg", 1)]
        case .kelvin: return [u("K", 1)]
        case .shutter: return [u("s", 1)]
        case .focal: return [u("mm", 1)]
        case .none, .fNumber: return [u("", 1)]
        }
    }
}

public struct DisplayUnit: Equatable, Hashable, Codable, Sendable {
    public let symbol: String, scale: Double, shift: Double
    public func from(_ v: Double, _ q: Quantity) -> Double {
        if q == .slope, symbol == "°" { return atan(v / 100) * 180 / .pi }
        return v * scale + shift
    }
}

public enum UnitSystem: String, Codable, CaseIterable, Sendable {
    case metric, imperial, nautical
    public func unit(for q: Quantity) -> DisplayUnit {
        let want: [Quantity: String]
        switch self {
        case .metric: want = [:]
        case .imperial: want = [.speed: "mph", .distance: "mi", .altitude: "ft", .temperature: "°F", .pressure: "psi", .pace: "min/mi", .verticalSpeed: "ft/min"]
        case .nautical: want = [.speed: "kn", .distance: "NM", .altitude: "ft", .verticalSpeed: "ft/min"]
        }
        return q.units.first { $0.symbol == want[q] } ?? q.units[0]
    }
}

/// A named measurement the app understands. Anything else in a file is still available as an extra stream.
public struct Metric: Sendable, Identifiable {
    public let id: String           // also the channel name used by readers
    public let title: String
    public let quantity: Quantity
    public let symbol: String       // SF Symbol
    public let decimals: Int
    /// Fixed scale in stored units, when one makes more sense than fitting the data.
    public let range: ClosedRange<Double>?
    /// Grows through the clip, so gauges count from the start of the video.
    public let cumulative: Bool

    init(_ id: String, _ title: String, _ q: Quantity, _ symbol: String, _ decimals: Int = 0, _ range: ClosedRange<Double>? = nil, cumulative: Bool = false) {
        self.id = id; self.title = title; quantity = q; self.symbol = symbol; self.decimals = decimals; self.range = range; self.cumulative = cumulative
    }

    public static let all: [Metric] = [
        .init("speed", "Speed", .speed, "speedometer"),
        .init("speed 3d", "Speed (3D)", .speed, "speedometer"),
        .init("alt", "Altitude", .altitude, "mountain.2.fill"),
        .init("relative alt", "Height above start", .altitude, "arrow.up.to.line", 1),
        .init("distance", "Distance", .distance, "point.topleft.down.to.point.bottomright.curvepath.fill", 2, cumulative: true),
        .init("heart rate", "Heart rate", .heartRate, "heart.fill", 0, 40...200),
        .init("slope", "Slope", .slope, "angle", 1, -20...20),
        .init("cadence", "Cadence", .perMinute, "arrow.triangle.2.circlepath", 0, 0...130),
        .init("pace", "Pace", .pace, "figure.run"),
        .init("power", "Power", .power, "bolt.fill"),
        .init("vertical speed", "Vertical speed", .verticalSpeed, "arrow.up.arrow.down", 1),
        .init("temperature", "Temperature", .temperature, "thermometer.medium"),
        .init("elevation gain", "Elevation gain", .altitude, "arrow.up.right", 0, cumulative: true),
        .init("elevation loss", "Elevation loss", .altitude, "arrow.down.right", 0, cumulative: true),
        .init("bearing", "Bearing", .angle, "location.north.fill", 0, 0...360),
        .init("cmg", "Course made good", .angle, "location.north.line.fill", 0, 0...360),
        .init("heading", "Heading", .angle, "safari.fill", 0, 0...360),
        .init("pitch", "Pitch angle", .angle, "arrow.up.and.down", 0, -40...40),
        .init("roll", "Lean angle", .angle, "gyroscope", 0, -60...60),
        .init("accel x", "Accelerometer X", .acceleration, "move.3d", 2, -19.6133...19.6133),
        .init("accel y", "Accelerometer Y", .acceleration, "move.3d", 2, -19.6133...19.6133),
        .init("accel z", "Accelerometer Z", .acceleration, "move.3d", 2, -19.6133...19.6133),
        .init("accel total", "Total acceleration", .acceleration, "move.3d", 2, 0...39.2266),
        .init("gyro x", "Rotation X", .angularRate, "rotate.3d", 0, -5.235987756...5.235987756),
        .init("gyro y", "Rotation Y", .angularRate, "rotate.3d", 0, -5.235987756...5.235987756),
        .init("gyro z", "Rotation Z", .angularRate, "rotate.3d", 0, -5.235987756...5.235987756),
        .init("gps accel long", "Longitudinal acceleration (GPS)", .acceleration, "arrow.up.and.down.circle", 2, -9.80665...9.80665),
        .init("gps accel lat", "Lateral acceleration (GPS)", .acceleration, "arrow.left.and.right.circle", 2, -9.80665...9.80665),
        .init("gps accel", "Acceleration (GPS)", .acceleration, "g.circle", 2, 0...14.709975),
        .init("speed accel", "Acceleration (speed-based)", .acceleration, "forward.fill", 2, -9.80665...9.80665),
        .init("gps lean", "Lean angle (2 wheel)", .angle, "motorcycle.fill", 0, -60...60),
        .init("turn rate", "Turn rate", .angularRate, "arrow.turn.up.right", 1, -0.105...0.105),
        .init("slip", "Slip or skid", .acceleration, "arrow.left.and.right", 2, -4...4),
        .init("distance home", "Distance home", .distance, "house.fill", 2),
        .init("battery", "Battery", .percent, "battery.75percent", 0, 0...100),
        .init("battery volts", "Battery volts", .voltage, "minus.plus.batteryblock.fill", 1),
        .init("current", "Current", .current, "bolt.horizontal.fill", 1),
        .init("gear", "Gear", .none, "gearshape.fill", 0, 0...6),
        .init("front gear", "Front gear", .none, "gearshape.2.fill"),
        .init("rear gear", "Rear gear", .none, "gearshape.2.fill"),
        .init("engine", "Engine RPM", .rpm, "engine.combustion.fill", 0),
        .init("throttle", "Throttle", .percent, "pedal.accelerator.fill", 0, 0...100),
        .init("brake", "Brake", .percent, "pedal.brake.fill", 0, 0...100),
        .init("brake pressure", "Brake pressure", .pressure, "pedal.brake.fill", 1),
        .init("steering", "Steering wheel", .angle, "steeringwheel", 0, -180...180),
        .init("ias", "Airspeed", .speed, "airplane"),
        .init("tas", "True airspeed", .speed, "airplane"),
        .init("baro alt", "Altimeter", .altitude, "barometer"),
        .init("wind speed", "Wind speed", .speed, "wind", 1),
        .init("wind direction", "Wind direction", .angle, "wind", 0, 0...360),
        .init("vmg", "Velocity made good", .speed, "sailboat.fill", 1),
        .init("gimbal pitch", "Gimbal pitch", .angle, "camera.metering.center.weighted", 0, -90...30),
        .init("gimbal yaw", "Gimbal heading", .angle, "video.fill", 0, 0...360),
        .init("gimbal roll", "Gimbal roll", .angle, "camera.rotate", 0, -45...45),
        .init("stick throttle", "Stick throttle", .none, "gamecontroller.fill", 0, -1...1),
        .init("stick rudder", "Stick rudder", .none, "gamecontroller.fill", 0, -1...1),
        .init("stick elevator", "Stick elevator", .none, "gamecontroller.fill", 0, -1...1),
        .init("stick aileron", "Stick aileron", .none, "gamecontroller.fill", 0, -1...1),
        .init("oil temperature", "Oil temperature", .temperature, "oilcan.fill"),
        .init("oil pressure", "Oil pressure", .pressure, "oilcan.fill", 1),
        .init("coolant temperature", "Coolant temperature", .temperature, "thermometer.and.liquid.waves"),
        .init("coolant pressure", "Coolant pressure", .pressure, "thermometer.and.liquid.waves", 1),
        .init("fuel", "Fuel level", .percent, "fuelpump.fill", 0, 0...100),
        .init("depth", "Depth", .altitude, "water.waves.and.arrow.down", 1),
        .init("dive speed", "Dive speed", .verticalSpeed, "figure.open.water.swim", 1),
        .init("power to weight", "Power to body weight", .powerRatio, "figure.strengthtraining.traditional", 1),
        .init("iso", "ISO", .none, "camera.aperture"),
        .init("shutter", "Shutter speed", .shutter, "camera.shutter.button.fill"),
        .init("white balance", "White balance", .kelvin, "sun.max.fill"),
        .init("f-number", "F-number", .fNumber, "camera.aperture", 1),
        .init("focal length", "Focal length", .focal, "camera.filters"),
        .init("motor temperature", "Motor temperature", .temperature, "fanblades.fill"),
        .init("controller temperature", "Controller temperature", .temperature, "cpu.fill"),
        .init("battery temperature", "Battery temperature", .temperature, "battery.100percent.bolt"),
        .init("satellites", "Satellites", .none, "antenna.radiowaves.left.and.right"),
    ]
    public static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Metric for any stream name. Unknown names become plain numbers.
    public static func named(_ id: String) -> Metric { byID[id] ?? Metric(id, id.prefix(1).uppercased() + id.dropFirst(), .none, "number", 1) }
}
