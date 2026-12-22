import Foundation

/// One measurement over time. NaN marks moments without a trustworthy value.
public struct Series: Sendable {
    public var times: [Double]
    public var values: [Double]
    public var maxGap = 2.0
    /// Angles that wrap at 360, so 359 to 1 passes through 0.
    public var wraps = false
    /// Holds each value until the next one, for things like gears.
    public var steps = false
    /// True when worked out by the app instead of recorded by the device.
    public var computed = false

    public init(_ times: [Double], _ values: [Double], maxGap: Double = 2, wraps: Bool = false, steps: Bool = false, computed: Bool = false) {
        self.times = times; self.values = values; self.maxGap = maxGap; self.wraps = wraps; self.steps = steps; self.computed = computed
        let n = times.count
        if n > 2 {      // loggers that save every few seconds are still continuous
            let typical = (times[n - 1] - times[0]) / Double(n - 1)
            self.maxGap = max(maxGap, min(typical * 3, 60))
        }
    }

    /// Index of the last sample at or before `t`, or -1.
    public func index(_ t: Double) -> Int {
        var lo = 0, hi = times.count
        while lo < hi { let m = (lo + hi) / 2; if times[m] <= t { lo = m + 1 } else { hi = m } }
        return lo - 1
    }

    public func value(at t: Double) -> Double? {
        guard !times.isEmpty else { return nil }
        let i = index(t), edge = max(0.25, maxGap / 4)
        if i < 0 { return times[0] - t <= edge && values[0].isFinite ? values[0] : nil }
        guard values[i].isFinite else { return nil }
        if i == times.count - 1 { return t - times[i] <= edge ? values[i] : nil }
        if times[i] == t { return values[i] }
        let span = times[i + 1] - times[i]
        if steps { return span <= max(maxGap, 30) ? values[i] : nil }
        guard values[i + 1].isFinite, span <= maxGap else { return nil }
        let f = (t - times[i]) / span
        if wraps { return wrap360(values[i] + angleDifference(values[i + 1], values[i]) * f) }
        return values[i] + (values[i + 1] - values[i]) * f
    }

    /// Mean of `each` samples either side of the moment.
    public func smoothed(at t: Double, each n: Int) -> Double? {
        guard n > 0, !steps, let v = value(at: t) else { return value(at: t) }
        let i = index(t), step = i >= 0 && i + 1 < times.count ? times[i + 1] - times[i] : 0
        guard step > 0 else { return v }
        // Sample around the moment itself so the result moves smoothly between frames.
        var sum = 0.0, count = 0.0
        for k in -n...n { if let x = value(at: t + Double(k) * step) { sum += wraps ? angleDifference(x, v) : x; count += 1 } }
        return wraps ? wrap360(v + sum / count) : sum / count
    }

    public func indices(_ r: ClosedRange<Double>) -> Range<Int> {
        let a = index(r.lowerBound.nextDown) + 1, b = index(r.upperBound) + 1
        return a..<max(a, b)
    }
    public func extent(_ r: ClosedRange<Double>? = nil) -> ClosedRange<Double>? {
        var lo = Double.infinity, hi = -Double.infinity
        for i in r.map(indices) ?? 0..<times.count where values[i].isFinite { lo = min(lo, values[i]); hi = max(hi, values[i]) }
        return lo <= hi ? lo...hi : nil
    }
    /// Time-weighted mean, so uneven sampling doesn't bias it.
    public func average(_ r: ClosedRange<Double>) -> Double? {
        var area = 0.0, span = 0.0, last: Int?
        for i in indices(r) where values[i].isFinite {
            if let l = last, times[i] - times[l] <= maxGap { let d = times[i] - times[l]; area += d * (values[i] + values[l]) / 2; span += d }
            last = i
        }
        return span > 0 ? area / span : last.map { values[$0] }
    }
    func map(_ f: (Double) -> Double) -> Series { var s = self; s.values = values.map(f); return s }
}

public func wrap360(_ a: Double) -> Double { let r = a.truncatingRemainder(dividingBy: 360); return r < 0 ? r + 360 : r }
/// Shortest turn from `b` to `a`, -180 to 180.
public func angleDifference(_ a: Double, _ b: Double) -> Double { let d = wrap360(a - b); return d > 180 ? d - 360 : d }

public struct Place: Codable, Hashable, Sendable {
    public var lat: Double, lon: Double
    public init(_ lat: Double, _ lon: Double) { self.lat = lat; self.lon = lon }
    public func distance(_ o: Place) -> Double {
        let r = Double.pi / 180, a = sin((o.lat - lat) * r / 2), b = sin((o.lon - lon) * r / 2)
        return 2 * 6_371_008.8 * asin(min(1, sqrt(a * a + cos(lat * r) * cos(o.lat * r) * b * b)))
    }
    public func bearing(to o: Place) -> Double {
        let r = Double.pi / 180, d = (o.lon - lon) * r
        return wrap360(atan2(sin(d) * cos(o.lat * r), cos(lat * r) * sin(o.lat * r) - sin(lat * r) * cos(o.lat * r) * cos(d)) / r)
    }
    /// Metres east and north of `o`. Accurate over the few kilometres of a lap.
    public func offset(from o: Place) -> (x: Double, y: Double) {
        let k = 6_371_008.8 * Double.pi / 180
        return (angleDifference(lon, o.lon) * k * cos(o.lat * .pi / 180), (lat - o.lat) * k)
    }
}

/// Rules for throwing away poor data.
public struct DataFilter: Codable, Hashable, Sendable {
    public var minimumSatellites = 0
    public var maximumDOP = 0.0              // 0 means no limit
    public var needs3DFix = false
    /// Ignores speeds above this, in m/s. 0 means no limit.
    public var maximumSpeed = 0.0
    /// Corrects sources that don't state their speed unit.
    public var speedScale = 1.0
    /// Which way the sensor's axes point. Each entry picks an axis (1 to 3), negative when reversed.
    public var axes = [1, 2, 3]
    public init() {}
}

/// Facts about the rider or place that no sensor knows.
public struct RiderSettings: Codable, Hashable, Sendable {
    public var age = 40, maxHeartRate = 0, restingHeartRate = 60      // 0: estimate from age
    public var thresholdPower = 250.0, bodyWeight = 75.0
    /// Direction the wind comes from, used when the data has none.
    public var windFrom: Double?, windSpeed: Double?
    /// Speed is measured towards this when there's no wind to sail against.
    public var target: Place?
    public init() {}
    public var topHeartRate: Double { maxHeartRate > 0 ? Double(maxHeartRate) : 208 - 0.7 * Double(age) }
}

/// Everything known about one data file, including values worked out from it. Times are the file's own.
public final class DataSet: @unchecked Sendable {
    public let recording: Recording
    public let filter: DataFilter
    public let rider: RiderSettings
    private var cache: [String: Series?] = [:]
    private let lock = NSRecursiveLock()

    public init(_ recording: Recording, filter: DataFilter = DataFilter(), rider: RiderSettings = RiderSettings()) {
        self.recording = recording; self.filter = filter; self.rider = rider
    }

    public func series(_ id: String) -> Series? {
        lock.withLock {
            if let hit = cache[id] { return hit }
            cache[id] = .some(nil)                      // stops loops between derived values
            var s = recorded(id)
            if s == nil { s = derived(id); s?.computed = true }
            if ["bearing", "heading", "cmg", "gimbal yaw", "wind direction"].contains(id) { s?.wraps = true }
            if ["gear", "front gear", "rear gear", "satellites", "gps fix"].contains(id) { s?.steps = true }
            cache[id] = .some(s); return s
        }
    }
    public func has(_ id: String) -> Bool { series(id)?.values.contains(where: \.isFinite) ?? false }

    /// Known measurements this data can show, then any extra streams.
    public lazy var available: [String] = lock.withLock {
        let known = Metric.all.map(\.id).filter(has)
        var extra: [String] = []
        for s in recording.streams { for c in s.channels where Metric.byID[c.name] == nil && !["lat", "lon", "gps fix", "gps dop"].contains(c.name) && !extra.contains(c.name) { extra.append(c.name) } }
        return known + extra
    }

    private func recorded(_ id: String) -> Series? {
        guard let s = recording.streams.first(where: { $0.channelIndex(id) != nil }), let c = s.channelIndex(id) else { return nil }
        let isGPS = s.id == "gps", keep = isGPS ? gpsQuality(s) : s.valid
        var v = (0..<s.count).map { keep[$0] ? s.rows[$0][c] : .nan }
        if id == "speed" || id == "speed 3d" {
            v = v.map { let x = $0 * filter.speedScale; return filter.maximumSpeed > 0 && x > filter.maximumSpeed ? .nan : x }
        }
        if ["accel x", "accel y", "accel z", "gyro x", "gyro y", "gyro z"].contains(id), s.channels.count == 3, filter.axes != [1, 2, 3], filter.axes.count == 3 {
            let a = filter.axes[c]
            if (1...3).contains(abs(a)) { v = (0..<s.count).map { s.valid[$0] ? s.rows[$0][abs(a) - 1] * (a < 0 ? -1 : 1) : .nan } }
        }
        guard v.contains(where: \.isFinite) else { return nil }
        return Series(s.times, v)
    }

    private func gpsQuality(_ g: TelemetryStream) -> [Bool] {
        func column(_ n: String) -> ((Int) -> Double?) {
            if let c = g.channelIndex(n) { return { g.rows[$0][c] } }
            guard let s = recording.stream(n) else { return { _ in nil } }
            let x = Series(s.times, s.rows.map { $0[0] }, steps: true)
            return { x.value(at: g.times[$0]) }
        }
        let dop = column("gps dop"), fix = column("gps fix"), sats = column("satellites")
        return (0..<g.count).map { i in
            g.valid[i] && (filter.maximumDOP <= 0 || (dop(i) ?? 0) <= filter.maximumDOP) && (!filter.needs3DFix || (fix(i) ?? 3) >= 3)
                && (filter.minimumSatellites <= 0 || (sats(i) ?? 99) >= Double(filter.minimumSatellites))
        }
    }

    // MARK: Position

    public struct Track: Sendable { public var times: [Double] = [], places: [Place] = [] }
    public lazy var track: Track = lock.withLock {
        guard let g = recording.stream("gps"), let a = g.channelIndex("lat"), let o = g.channelIndex("lon") else { return Track() }
        let ok = gpsQuality(g); var t = Track()
        for i in 0..<g.count where ok[i] && g.times[i] > (t.times.last ?? -.infinity) { t.times.append(g.times[i]); t.places.append(Place(g.rows[i][a], g.rows[i][o])) }
        return t
    }
    public func place(at t: Double) -> Place? {
        let k = track; guard let first = k.times.first, let last = k.times.last else { return nil }
        if t <= first { return first - t < 1 ? k.places[0] : nil }
        if t >= last { return t - last < 1 ? k.places.last : nil }
        let i = Series(k.times, []).index(t), f = (t - k.times[i]) / (k.times[i + 1] - k.times[i])
        guard k.times[i + 1] - k.times[i] <= max(10, 3 * (last - first) / Double(k.times.count)) else { return nil }
        let a = k.places[i], b = k.places[i + 1]
        return Place(a.lat + (b.lat - a.lat) * f, a.lon + angleDifference(b.lon, a.lon) * f)
    }

    // MARK: Worked-out values

    /// Change per second, measured across `width` seconds so noise doesn't swamp it.
    private func rate(_ s: Series?, over width: Double, wraps: Bool = false) -> Series? {
        guard let s, s.times.count > 2 else { return nil }
        let n = s.times.count; var a = 0, b = 0, out = [Double](repeating: .nan, count: n)
        for i in 0..<n where s.values[i].isFinite {
            while a < i, s.times[i] - s.times[a] > width / 2 { a += 1 }
            b = max(b, i); while b + 1 < n, s.times[b + 1] - s.times[i] <= width / 2 { b += 1 }
            var p = a, q = b
            if p == q { p = max(0, i - 1); q = min(n - 1, i + 1) }
            while p < i, !s.values[p].isFinite { p += 1 }
            while q > i, !s.values[q].isFinite { q -= 1 }
            let dt = s.times[q] - s.times[p]
            if dt > 0, dt <= max(width, s.maxGap * 2) { out[i] = (wraps ? angleDifference(s.values[q], s.values[p]) : s.values[q] - s.values[p]) / dt }
        }
        return Series(s.times, out)
    }
    /// Mean across a time window.
    private func smooth(_ s: Series, _ width: Double) -> Series {
        var r = s, a = 0, b = 0, sum = 0.0, count = 0.0
        for i in s.times.indices {
            while b < s.times.count, s.times[b] <= s.times[i] + width / 2 { if s.values[b].isFinite { sum += s.values[b]; count += 1 }; b += 1 }
            while s.times[a] < s.times[i] - width / 2 { if s.values[a].isFinite { sum -= s.values[a]; count -= 1 }; a += 1 }
            r.values[i] = s.values[i].isFinite && count > 0 ? sum / count : .nan
        }
        return r
    }
    private func combine(_ a: Series?, _ b: Series?, _ f: (Double, Double) -> Double) -> Series? {
        guard let a, let b else { return nil }
        var r = a; r.wraps = false
        for i in a.times.indices { r.values[i] = b.value(at: a.times[i]).map { f(a.values[i], $0) } ?? .nan }
        return r
    }

    private func derived(_ id: String) -> Series? {
        let g = 9.80665
        switch id {
        case "speed":
            guard track.times.count > 2 else { return nil }
            var total = 0.0, d = [0.0]
            for i in 1..<track.places.count { total += track.places[i].distance(track.places[i - 1]); d.append(total) }
            return rate(Series(track.times, d), over: 1.5)?.map { $0 * self.filter.speedScale }.limited(filter.maximumSpeed)
        case "speed 3d": return combine(series("speed"), series("vertical speed")) { hypot($0, $1) }
        case "alt": return recorded("baro alt")
        case "relative alt":
            guard let a = series("alt"), let z = a.values.first(where: \.isFinite) else { return nil }
            return a.map { $0 - z }
        case "distance":
            guard let s = series("speed") else { return nil }
            var total = 0.0, out = [Double](repeating: .nan, count: s.times.count), last: Int?
            for i in s.times.indices where s.values[i].isFinite {
                if let l = last {
                    let dt = s.times[i] - s.times[l]
                    if dt <= s.maxGap { total += dt * (s.values[i] + s.values[l]) / 2 }
                    else if let p = place(at: s.times[l]), let q = place(at: s.times[i]) { total += p.distance(q) }   // straight across a gap
                }
                out[i] = total; last = i
            }
            return Series(s.times, out)
        case "bearing":
            let k = track; guard k.times.count > 1 else { return nil }
            var out = [Double](repeating: .nan, count: k.times.count), a = 0, held = Double.nan
            for i in k.times.indices {
                var j = i     // look far enough apart that GPS noise doesn't decide the direction
                while j + 1 < k.times.count, k.places[i].distance(k.places[j]) < 2, k.times[j] - k.times[i] < 3 { j += 1 }
                a = i; while a > 0, k.places[i].distance(k.places[a]) < 2, k.times[i] - k.times[a] < 3 { a -= 1 }
                if k.places[a].distance(k.places[j]) >= 2 { held = k.places[a].bearing(to: k.places[j]) }
                out[i] = held
            }
            return Series(k.times, out)
        case "cmg":
            guard let home = track.places.first else { return nil }
            return Series(track.times, track.places.map { home.distance($0) < 3 ? .nan : home.bearing(to: $0) })
        case "distance home":
            guard let home = track.places.first else { return nil }
            return Series(track.times, track.places.map(home.distance))
        case "slope":
            guard let d = series("distance"), let raw = series("alt") else { return nil }
            let alt = smooth(raw, 3); var out = [Double](repeating: .nan, count: d.times.count), a = 0, b = 0, held = Double.nan
            for i in d.times.indices where d.values[i].isFinite {
                while a < i, !d.values[a].isFinite || d.values[i] - d.values[a] > 15 { a += 1 }
                b = max(b, i); while b + 1 < d.times.count, !d.values[b].isFinite || d.values[b] - d.values[i] < 15 { b += 1 }
                if d.values[a].isFinite, d.values[b].isFinite, d.values[b] - d.values[a] > 10, let p = alt.value(at: d.times[a]), let q = alt.value(at: d.times[b]) {
                    held = min(max((q - p) / (d.values[b] - d.values[a]) * 100, -100), 100)
                }
                out[i] = held
            }
            return Series(d.times, out)
        case "vertical speed": return rate(series("alt").map { smooth($0, 1) }, over: 2)
        case "elevation gain", "elevation loss":
            guard let a = series("alt") else { return nil }
            let up = id == "elevation gain"; var total = 0.0, mark: Double?, s = smooth(a, 3)
            for i in s.values.indices where s.values[i].isFinite {
                let v = s.values[i]
                if let m = mark { if abs(v - m) >= 2 { if (v > m) == up { total += abs(v - m) }; mark = v } } else { mark = v }   // ignore wobbles under 2 m
                s.values[i] = total
            }
            return s
        case "speed accel", "gps accel long": return rate(series("speed"), over: 1)
        case "turn rate": return rate(series("bearing"), over: 1.5, wraps: true)?.map { $0 * .pi / 180 }
        case "gps accel lat":
            return combine(series("turn rate"), series("speed")) { $1 < 1.5 ? 0 : min(max($0 * $1, -3 * g), 3 * g) }
        case "gps accel": return combine(series("gps accel long"), series("gps accel lat")) { hypot($0, $1) }
        case "gps lean": return series("gps accel lat")?.map { atan($0 / g) * 180 / .pi }
        case "pace": return series("speed")?.map { $0 < 0.3 ? .nan : 1 / $0 }
        case "accel total": return combine(combine(series("accel x"), series("accel y")) { hypot($0, $1) }, series("accel z")) { hypot($0, $1) }
        case "roll", "pitch":
            // Gravity shows tilt. In a fast corner it also includes cornering force, so this is an estimate.
            let axes = has("gravity x") ? ["gravity x", "gravity y", "gravity z"] : ["accel x", "accel y", "accel z"]
            let v = axes.map { series($0).map { smooth($0, has("gravity x") ? 0.1 : 1) } }
            guard let x = v[0], let y = v[1], let z = v[2], x.times.count == y.times.count, y.times.count == z.times.count else { return nil }
            var r = x
            for i in r.values.indices {
                r.values[i] = (id == "roll" ? atan2(x.values[i], z.values[i]) : atan2(y.values[i], hypot(x.values[i], z.values[i]))) * 180 / .pi
            }
            return r
        case "vmg":
            guard let s = series("speed"), let b = series("bearing") else { return nil }
            var r = s
            for i in s.times.indices {
                let t = s.times[i]
                let to = series("wind direction")?.value(at: t) ?? place(at: t).flatMap { p in rider.target.map(p.bearing(to:)) }
                r.values[i] = to.flatMap { w in b.value(at: t).map { s.values[i] * cos(($0 - w) * .pi / 180) } } ?? .nan
            }
            return r.values.contains(where: \.isFinite) ? r : nil
        case "wind direction": return rider.windFrom.map { Series([0, max(recording.duration, 1)], [$0, $0], maxGap: .infinity) }
        case "wind speed": return rider.windSpeed.map { Series([0, max(recording.duration, 1)], [$0, $0], maxGap: .infinity) }
        case "dive speed": return rate(series("depth"), over: 4)
        case "power to weight": return rider.bodyWeight > 0 ? series("power")?.map { $0 / self.rider.bodyWeight } : nil
        case "gear ratio": return combine(series("front gear"), series("rear gear")) { $1 > 0 ? $0 / $1 : .nan }
        case "power":       // electric boards and bikes often log volts and amps only
            return combine(recorded("battery volts"), recorded("current")) { $0 * $1 }
        default: return nil
        }
    }
}

private extension Series {
    func limited(_ top: Double) -> Series { top > 0 ? map { $0 > top ? .nan : $0 } : self }
}

/// How a data file lines up with the video: data time = (video time - offset) x rate.
public struct SyncLink: Codable, Hashable, Sendable {
    public var offset = 0.0
    public var rate = 1.0
    public init(offset: Double = 0, rate: Double = 1) { self.offset = offset; self.rate = rate }
    public func data(_ video: Double) -> Double { (video - offset) * rate }
    public func video(_ data: Double) -> Double { data / rate + offset }

    /// Lines up by clock time.
    public static func byClock(_ r: Recording, videoStart: Date) -> SyncLink? {
        r.startDate.map { SyncLink(offset: $0.timeIntervalSince(videoStart)) }
    }

    /// Slides one speed trace along another to find where they agree best.
    /// Returns nil when no position is clearly right.
    public static func bySpeed(_ data: DataSet, against camera: DataSet, cameraLink: SyncLink, duration: Double) -> (link: SyncLink, match: Double)? {
        guard let a = camera.series("speed"), let b = data.series("speed"), let first = b.times.first, let last = b.times.last else { return nil }
        let step = 0.1, n = Int(duration / step)
        guard n >= 100 else { return nil }
        let ref = (0..<n).map { a.value(at: cameraLink.data(Double($0) * step)) ?? .nan }
        let other = (0...Int((last - first) / step)).map { b.value(at: first + Double($0) * step) ?? .nan }
        func score(_ lag: Int, _ stride: Int) -> Double {     // correlation where both exist
            var c = 0.0, x = 0.0, y = 0.0, xx = 0.0, yy = 0.0, xy = 0.0
            for i in Swift.stride(from: 0, to: n, by: stride) {
                let j = i + lag; guard j >= 0, j < other.count, ref[i].isFinite, other[j].isFinite else { continue }
                c += 1; x += ref[i]; y += other[j]; xx += ref[i] * ref[i]; yy += other[j] * other[j]; xy += ref[i] * other[j]
            }
            guard c * Double(stride) * step >= max(10, duration * 0.4) else { return -1 }
            let vx = xx - x * x / c, vy = yy - y * y / c
            guard vx / c > 0.05, vy / c > 0.05 else { return -1 }
            return (xy - x * y / c) / sqrt(vx * vy)
        }
        let coarse = max(1, n / 3000) * 5
        let lags = Array(stride(from: -n + 100, through: other.count - 100, by: 5))
        guard !lags.isEmpty else { return nil }
        var scores = [Double](repeating: -1, count: lags.count)
        scores.withUnsafeMutableBufferPointer { p in
            nonisolated(unsafe) let out = p
            DispatchQueue.concurrentPerform(iterations: lags.count) { out[$0] = score(lags[$0], coarse) }
        }
        guard let best = scores.indices.max(by: { scores[$0] < scores[$1] }), scores[best] > 0.8 else { return nil }
        // A second, distant peak that is nearly as good means we can't be sure.
        let rival = scores.indices.filter { abs(lags[$0] - lags[best]) > 100 }.map { scores[$0] }.max() ?? -1
        guard scores[best] - rival > 0.02 else { return nil }
        let fine = (lags[best] - 6...lags[best] + 6).map { ($0, score($0, 1)) }.max { $0.1 < $1.1 }!
        let l = score(fine.0 - 1, 1), r = score(fine.0 + 1, 1), bend = l - 2 * fine.1 + r
        let shift = bend < 0 ? min(max(0.5 * (l - r) / bend, -0.5), 0.5) : 0
        return (SyncLink(offset: -((Double(fine.0) + shift) * step + first)), fine.1)
    }
}
