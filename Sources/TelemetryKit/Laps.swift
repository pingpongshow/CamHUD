import Foundation

/// A line on the ground, crossed to finish a lap or sector.
public struct GateLine: Codable, Hashable, Sendable {
    public var a: Place, b: Place
    public init(_ a: Place, _ b: Place) { self.a = a; self.b = b }
    /// A line across the direction of travel.
    public init?(across data: DataSet, at t: Double, width: Double = 30) {
        guard let p = data.place(at: t), let h = data.series("bearing")?.value(at: t) else { return nil }
        func out(_ side: Double) -> Place {
            let r = (h + side) * .pi / 180, k = 6_371_008.8 * Double.pi / 180
            return Place(p.lat + cos(r) * width / 2 / k, p.lon + sin(r) * width / 2 / k / cos(p.lat * .pi / 180))
        }
        self.init(out(-90), out(90))
    }

    /// Exact moments the track crosses this line, all in the direction of the first crossing.
    public func crossings(_ k: DataSet.Track, minimumGap: Double) -> [Double] {
        guard k.times.count > 1 else { return [] }
        let e = b.offset(from: a), pts = k.places.map { $0.offset(from: a) }
        var out: [Double] = [], way = 0.0
        for i in 1..<pts.count where k.times[i] - k.times[i - 1] < 5 {
            let p = pts[i - 1], d = (x: pts[i].x - p.x, y: pts[i].y - p.y), den = d.x * e.y - d.y * e.x
            guard den != 0 else { continue }
            let s = (e.y * -p.x + e.x * p.y) / den, u = (d.y * -p.x + d.x * p.y) / den
            guard s > 0, s <= 1, u >= 0, u <= 1, way == 0 || (den > 0) == (way > 0) else { continue }
            let t = k.times[i - 1] + s * (k.times[i] - k.times[i - 1])
            if let l = out.last, t - l < minimumGap { continue }
            way = den; out.append(t)
        }
        return out
    }
}

public struct LapSettings: Codable, Hashable, Sendable {
    /// Nil finds the line automatically where the route first repeats.
    public var finish: GateLine?
    public var sectors: [GateLine] = []
    public var minimumLap = 10.0
    public init() {}
}

public struct Laps: Sendable {
    public struct Lap: Sendable { public let start, end: Double; public let sectors: [Double]; public var time: Double { end - start } }
    public let line: GateLine?
    public let crossings: [Double]
    public let laps: [Lap]
    let sectorTimes: [[Double]]

    public init(_ data: DataSet, _ s: LapSettings, within range: ClosedRange<Double>) {
        line = s.finish ?? Self.findLine(data, within: range, minimum: s.minimumLap)
        crossings = (line?.crossings(data.track, minimumGap: s.minimumLap) ?? []).filter(range.contains)
        let gates = s.sectors.map { $0.crossings(data.track, minimumGap: s.minimumLap) }
        sectorTimes = gates
        laps = zip(crossings, crossings.dropFirst()).map { a, b in
            Lap(start: a, end: b, sectors: gates.compactMap { $0.first { $0 > a && $0 < b } }.sorted().map { $0 - a })
        }
    }

    public struct Moment: Sendable {
        public var number = 0                    // 0 before the first crossing
        public var current: Double?              // time into this lap
        public var last: Double?, best: Double?, previous: [Double] = []
        /// Last lap against the best before it. Negative is faster.
        public var difference: Double?
        public var sectors: [Double] = []        // finished sectors in this lap
        public var bestSectors: [Double] = []
    }
    public func at(_ t: Double) -> Moment {
        var m = Moment()
        let n = crossings.filter { $0 <= t }.count
        guard n > 0 else { return m }
        m.number = n; m.current = t - crossings[n - 1]
        let done = laps.prefix(n - 1)
        m.previous = done.map(\.time); m.last = done.last?.time; m.best = m.previous.min()
        if done.count > 1 { m.difference = done.last!.time - m.previous.dropLast().min()! }
        m.sectors = sectorTimes.compactMap { $0.first { $0 > crossings[n - 1] && $0 <= t } }.sorted().map { $0 - crossings[n - 1] }
        let full = done.filter { $0.sectors.count == sectorTimes.count }
        m.bestSectors = sectorTimes.indices.compactMap { i in full.map { $0.sectors[i] - (i > 0 ? $0.sectors[i - 1] : 0) }.min() }
        return m
    }

    /// The line that produces the most complete laps.
    static func findLine(_ d: DataSet, within r: ClosedRange<Double>, minimum: Double) -> GateLine? {
        let k = d.track, idx = k.times.indices.filter { r.contains(k.times[$0]) }
        guard idx.count > 20 else { return nil }
        var best: (count: Int, spread: Double, line: GateLine)?
        for n in stride(from: 0, to: idx.count, by: max(1, idx.count / 60)) {
            guard (d.series("speed")?.value(at: k.times[idx[n]]) ?? 0) > 2, let g = GateLine(across: d, at: k.times[idx[n]]) else { continue }
            let c = g.crossings(k, minimumGap: minimum).filter(r.contains)
            guard c.count > 1 else { continue }
            let t = zip(c.dropFirst(), c).map { $0 - $1 }, spread = (t.max()! - t.min()!) / t.max()!
            if best == nil || c.count > best!.count || (c.count == best!.count && spread < best!.spread - 0.01) { best = (c.count, spread, g) }
        }
        return best?.line
    }
}

extension DataSet {
    /// Slowest points of each corner.
    public func corners(within r: ClosedRange<Double>, drop: Double = 0.12) -> [(time: Double, speed: Double)] {
        guard let s = series("speed") else { return [] }
        var out: [(time: Double, speed: Double)] = [], high = -Double.infinity, low = Double.infinity, at = 0.0
        for i in s.indices(r) where s.values[i].isFinite {
            let v = s.values[i]
            if v < low { low = v; at = s.times[i] }
            if low < high * (1 - drop), high > 3, v > low * (1 + drop) + 0.3 { out.append((at, low)); high = v; low = v; at = s.times[i] }
            else if v > high { high = v; low = v; at = s.times[i] }
        }
        return out
    }

    /// Runs from a standstill up to `speed`. End is nil while a run is still going or was abandoned.
    public func sprints(to speed: Double, from start: Double = 0) -> [(start: Double, end: Double?)] {
        guard let s = series("speed") else { return [] }
        let floor = max(start, 0.6); var out: [(start: Double, end: Double?)] = [], leave: Double?
        for i in s.times.indices.dropFirst() where s.values[i].isFinite && s.values[i - 1].isFinite {
            let a = s.values[i - 1], b = s.values[i]
            func cross(_ x: Double) -> Double { s.times[i - 1] + (x - a) / (b - a) * (s.times[i] - s.times[i - 1]) }
            if a <= floor, b > floor {
                leave = cross(floor)
                if start == 0, b - a > 0.1 { leave = max(cross(floor) - floor / ((b - a) / (s.times[i] - s.times[i - 1])), s.times[max(0, i - 20)]) }
                if let l = out.last, l.end == nil { out.removeLast() }
                out.append((leave!, nil))
            }
            if a < speed, b >= speed, leave != nil { out[out.count - 1].end = cross(speed); leave = nil }
        }
        return out
    }

    /// Time taken to cover `metres` from each standing start.
    public func distanceRuns(_ metres: Double) -> [(start: Double, end: Double?)] {
        guard let d = series("distance"), let s = series("speed") else { return [] }
        var starts: [Double] = []
        for i in s.times.indices.dropFirst() where s.values[i - 1] <= 0.6 && s.values[i] > 0.6 { starts.append(s.times[i - 1]) }
        if starts.isEmpty, let f = s.times.first { starts = [f] }
        return starts.map { a in
            guard let z = d.value(at: a) else { return (a, nil) }
            guard let i = d.values.firstIndex(where: { $0 >= z + metres }), i > 0 else { return (a, nil) }
            let f = (z + metres - d.values[i - 1]) / max(d.values[i] - d.values[i - 1], 1e-9)
            return (a, d.times[i - 1] + f * (d.times[i] - d.times[i - 1]))
        }
    }
}

public enum GPXExport {
    public static func text(_ d: DataSet, name: String, within r: ClosedRange<Double>? = nil) -> String {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;") }
        let start = d.recording.startDate ?? Date(timeIntervalSince1970: 0)
        var s = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<gpx version=\"1.1\" creator=\"RideGauge\" xmlns=\"http://www.topografix.com/GPX/1/1\" xmlns:gpxtpx=\"http://www.garmin.com/xmlschemas/TrackPointExtension/v1\">\n<trk><name>\(esc(name))</name><trkseg>\n"
        let alt = d.series("alt"), extras = [("atemp", d.series("temperature")), ("hr", d.series("heart rate")), ("cad", d.series("cadence"))]
        for (t, p) in zip(d.track.times, d.track.places) where r?.contains(t) ?? true {
            s += "<trkpt lat=\"\(String(format: "%.7f", p.lat))\" lon=\"\(String(format: "%.7f", p.lon))\">"
            if let a = alt?.value(at: t) { s += "<ele>\(String(format: "%.2f", a))</ele>" }
            s += "<time>\(start.addingTimeInterval(t).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))</time>"
            let e = extras.compactMap { k, v in v?.value(at: t).map { "<gpxtpx:\(k)>\(Int($0.rounded()))</gpxtpx:\(k)>" } }.joined()
            if !e.isEmpty { s += "<extensions><gpxtpx:TrackPointExtension>\(e)</gpxtpx:TrackPointExtension></extensions>" }
            s += "</trkpt>\n"
        }
        return s + "</trkseg></trk></gpx>\n"
    }
}
