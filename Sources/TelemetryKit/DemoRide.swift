import Foundation

/// An invented ride with every kind of data, for trying gauges without footage.
public enum DemoRide {
    public static func recording(seconds: Double = 180) -> Recording {
        let hz = 10.0, n = Int(seconds * hz), k = 6_371_008.8 * Double.pi / 180, home = Place(46.2, 7.3)
        // A bendy closed circuit, ridden slower where it turns harder.
        func shape(_ u: Double) -> (Double, Double) { let r = 95 + 28 * sin(3 * u) + 14 * sin(2 * u + 1); return (r * cos(u) * 1.5, r * sin(u)) }
        var pts: [(Double, Double)] = [], speed: [Double] = [], v = 0.0, u = 0.0
        for i in 0...n {
            let p = shape(u), a = shape(u + 0.02), b = shape(u + 0.04), len = hypot(a.0 - p.0, a.1 - p.1) / 0.02
            let turn = abs(angleDifference(atan2(b.1 - a.1, b.0 - a.0) * 180 / .pi, atan2(a.1 - p.1, a.0 - p.0) * 180 / .pi)) / (len * 0.02)
            let goal = i < 30 ? 0 : min(24, 7.5 / max(turn, 0.12) * 0.9)
            v += min(max(goal - v, -0.65), 0.38); v = max(0, v)
            pts.append(p); speed.append(v); u += v / hz / len
        }
        var s: [String: TelemetryStream] = [:]
        func put(_ id: String, _ t: Double, _ x: Double) { s[id, default: TelemetryStream(id: id, name: Metric.named(id).title, channels: [Channel(id, "")])].append(time: t, row: [x]) }
        var g = TelemetryStream(id: "gps", name: "GPS", channels: ["lat", "lon", "alt", "speed", "gps fix", "gps dop"].map { Channel($0, "") }), dist = 0.0, heart = 92.0
        var text = TextStream(name: "note")
        for i in 0...n {
            let t = Double(i) / hz, v = speed[i], p = pts[i], accel = i > 0 ? (v - speed[i - 1]) * hz : 0; dist += v / hz
            g.append(time: t, row: [home.lat + p.1 / k, home.lon + p.0 / k / cos(home.lat * .pi / 180), 480 + 14 * sin(p.0 / 70), v, 3, 1.2])
            heart += (105 + v * 3.1 - heart) * 0.006
            let gear = v < 1 ? 0 : min(6, Int(v / 4) + 1), rpm = v < 1 ? 1100 : 2600 + (v / 4 - Double(gear - 1)) * 5200
            put("heart rate", t, heart); put("cadence", t, v < 1 ? 0 : 78 + 12 * sin(t / 5)); put("power", t, max(0, 140 + accel * 90 + 40 * sin(t / 7))); put("temperature", t, 21 + 2 * sin(t / 60))
            put("engine", t, rpm); put("gear", t, Double(gear)); put("throttle", t, min(100, max(0, accel * 24 + v * 1.6))); put("brake", t, min(100, max(0, -accel * 16))); put("brake pressure", t, max(0, -accel) * 6e5)
            put("front gear", t, v > 12 ? 50 : 34); put("rear gear", t, Double([28, 24, 21, 17, 15, 13, 11][gear])); put("oil temperature", t, 70 + 30 * (1 - exp(-t / 60))); put("oil pressure", t, 1.5e5 + rpm * 45)
            put("coolant temperature", t, 60 + 28 * (1 - exp(-t / 50))); put("coolant pressure", t, 1.1e5); put("fuel", t, 72 - t * 0.02); put("battery", t, 88 - t * 0.05); put("battery volts", t, 50.4 - t * 0.012 - max(0, accel) * 0.4); put("current", t, max(0, 14 + accel * 9))
            put("motor temperature", t, 45 + 12 * (1 - exp(-t / 80))); put("controller temperature", t, 38 + 9 * (1 - exp(-t / 70))); put("battery temperature", t, 27 + t * 0.01)
            put("pitch", t, 9 * sin(t / 6)); put("wind speed", t, 6 + 1.5 * sin(t / 11)); put("wind direction", t, 240 + 12 * sin(t / 17)); put("ias", t, v * 1.6 + 8); put("baro alt", t, 480 + 14 * sin(p.0 / 70))
            put("gimbal pitch", t, -25 + 20 * sin(t / 8)); put("gimbal yaw", t, wrap360(t * 6)); put("depth", t, 9 + 7 * sin(t / 25)); put("slip", t, 0.3 * sin(t / 3))
            for (i, id) in ["stick throttle", "stick rudder", "stick elevator", "stick aileron"].enumerated() { put(id, t, 0.8 * sin(t / (2.3 + Double(i)))) }
            put("iso", t, sin(t / 20) > 0 ? 100 : 200); put("shutter", t, 1 / (240 + 200 * sin(t / 15))); put("white balance", t, 5400); put("f-number", t, 2.8); put("focal length", t, 24)
        }
        for (i, w) in ["Warming up", "Flat out", "Watch the hairpin", "Final lap"].enumerated() { text.times.append(seconds * Double(i) / 4); text.values.append(w) }
        var r = Recording(device: "Demo ride", duration: seconds, streams: [g] + s.keys.sorted().map { s[$0]! }, startDate: Date(timeIntervalSince1970: 1_780_000_000)); r.texts = [text]
        // Lean, heading and motion follow from the route.
        let d = DataSet(r)
        for (id, from, scale) in [("roll", "gps lean", 1.0), ("heading", "bearing", 1), ("steering", "gps lean", 2.4), ("accel x", "gps accel lat", 1), ("accel y", "gps accel long", 1), ("gyro z", "turn rate", 1)] {
            guard let x = d.series(from) else { continue }
            var q = TelemetryStream(id: id, name: Metric.named(id).title, channels: [Channel(id, "")])
            for i in x.times.indices where x.values[i].isFinite { q.append(time: x.times[i], row: [x.values[i] * scale]) }
            r.streams.append(q)
        }
        for (id, base) in [("accel z", 9.81), ("gyro x", 0.0), ("gyro y", 0)] {
            var q = TelemetryStream(id: id, name: Metric.named(id).title, channels: [Channel(id, "")])
            for i in 0...n { let t = Double(i) / hz; q.append(time: t, row: [base + sin(t * 4) * (base > 0 ? 1.4 : 0.9)]) }
            r.streams.append(q)
        }
        return r
    }
}
