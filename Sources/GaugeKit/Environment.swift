import CoreGraphics
import Foundation
import TelemetryKit

/// Square of the world in web-map coordinates, 0 to 1 from the top left.
public struct WorldRect: Hashable, Sendable {
    public var x, y, w, h: Double
    public init(_ x: Double, _ y: Double, _ w: Double, _ h: Double) { self.x = x; self.y = y; self.w = w; self.h = h }
    public func intersects(_ o: WorldRect) -> Bool { x < o.x + o.w && o.x < x + w && y < o.y + o.h && o.y < y + h }
}
public func worldPoint(_ p: Place) -> CGPoint {
    let s = sin(min(max(p.lat, -85), 85) * .pi / 180)
    return CGPoint(x: p.lon / 360 + 0.5, y: 0.5 - log((1 + s) / (1 - s)) / (4 * .pi))
}
public func worldPerMetre(at lat: Double) -> Double { 1 / (40_075_016.686 * cos(lat * .pi / 180)) }

/// Supplies map pictures already loaded for an area. Missing areas are simply left empty.
public protocol MapSource: AnyObject, Sendable {
    func pictures(_ area: WorldRect, style: MapStyle, pixelsAcross: Double) -> [(CGImage, WorldRect)]
    func credit(_ style: MapStyle) -> String
}
/// Supplies pictures and video frames used inside gauges.
public protocol MediaSource: AnyObject, Sendable {
    func picture(_ path: String) -> CGImage?
    func frame(_ path: String, at time: Double) -> CGImage?
}

public struct DataSource: Sendable {
    public let id: UUID, name: String, data: DataSet, link: SyncLink
    public init(id: UUID, name: String, data: DataSet, link: SyncLink) { self.id = id; self.name = name; self.data = data; self.link = link }
}

/// Everything a gauge needs to draw itself at any moment. Never changes once made.
public final class GaugeEnvironment: @unchecked Sendable {
    public let sources: [DataSource]
    public let look: Look, rider: RiderSettings, laps: LapSettings
    public let range: ClosedRange<Double>     // exported part, in video time
    public let fps: Double
    public let zone: TimeZone
    public let videoDate: Date?
    public let map: MapSource?, media: MediaSource?
    private var memory: [AnyHashable: Any] = [:]
    private let lock = NSRecursiveLock()

    public init(sources: [DataSource], look: Look = Look(), rider: RiderSettings = RiderSettings(), laps: LapSettings = LapSettings(), range: ClosedRange<Double>, fps: Double = 30,
                zone: TimeZone = .current, videoDate: Date? = nil, map: MapSource? = nil, media: MediaSource? = nil) {
        self.sources = sources; self.look = look; self.rider = rider; self.laps = laps; self.range = range; self.fps = fps; self.zone = zone; self.videoDate = videoDate; self.map = map; self.media = media
    }

    /// Works something out once and keeps it.
    func once<T>(_ key: AnyHashable, _ make: () -> T) -> T {
        lock.withLock {
            if let kept = memory[key], let v = kept as? T { return v }
            let v = make(); if memory.count > 600 { memory.removeAll() }
            memory[key] = v; return v
        }
    }

    public func source(for g: Gauge, metric: String? = nil) -> DataSource? {
        if let s = g.source { return sources.first { $0.id == s } }
        let m = metric ?? g.metric
        switch m {
        case "": return sources.first
        case "track": return sources.first { $0.data.track.times.count > 1 }
        default: return sources.first { $0.data.has(m) }
        }
    }
    /// Data time range a gauge covers.
    func window(_ g: Gauge, _ s: DataSource) -> ClosedRange<Double> {
        if g.allData { return -Double.greatestFiniteMagnitude...Double.greatestFiniteMagnitude }
        let a = s.link.data(g.data.start ?? range.lowerBound), b = s.link.data(g.data.end ?? range.upperBound)
        return min(a, b)...max(a, b)
    }
    func lapData(_ g: Gauge, _ s: DataSource) -> Laps {
        let w = g.allData ? 0...max(s.data.recording.duration, 1) : window(g, s)
        return once(["laps", s.id, w] as [AnyHashable]) { Laps(s.data, laps, within: w) }
    }
}

/// A measurement at one moment, ready to show.
struct Reading {
    var metric: Metric, unit: DisplayUnit
    var value: Double?                          // display units
    var low = 0.0, high = 1.0
    var decimals = 0
    var data: DataSource?, series: Series?, window: ClosedRange<Double> = 0...1, time = 0.0, offset = 0.0

    func fraction(_ v: Double?) -> Double { guard let v, high > low else { return 0 }; return min(max((v - low) / (high - low), 0), 1) }
    var f: Double { fraction(value) }
    func show(_ stored: Double) -> Double { unit.from(stored - offset, metric.quantity) }

    func text(_ v: Double?, _ d: Int? = nil) -> String {
        guard let v, v.isFinite else { return "--" }
        switch metric.quantity {
        case .shutter: return v > 0 && v < 0.4 ? "1/\(Int((1 / v).rounded()))" : String(format: "%.1f", v)
        case .pace: return v > 3600 ? "--" : String(format: "%d:%02d", Int(v.rounded()) / 60, Int(v.rounded()) % 60)
        default:
            let s = String(format: "%.\(d ?? decimals)f", v)
            return s.hasPrefix("-") && !s.contains(where: { "123456789".contains($0) }) ? String(s.dropFirst()) : s
        }
    }
    var number: String { text(value) }
    var unitText: String { ["", "°"].contains(unit.symbol) ? unit.symbol : unit.symbol.replacingOccurrences(of: "rpm x1000", with: "x1000 rpm") }
}

extension GaugeEnvironment {
    func reading(_ id: String, _ g: Gauge, at t: Double) -> Reading {
        let m = Metric.named(id), u = look.unit(m.quantity, id == g.metric ? g.options.unit : ""), o = g.options, own = id == g.metric
        var r = Reading(metric: m, unit: u)
        r.decimals = own ? (o.decimals ?? m.decimals) : m.decimals
        if o.decimals == nil || !own {      // big units need more places
            if ["mi", "km", "NM"].contains(u.symbol) { r.decimals = 2 }
            if ["ft", "m", "yd"].contains(u.symbol) && m.quantity == .distance || ["ft/min", "hPa", "kPa"].contains(u.symbol) { r.decimals = 0 }
        }
        guard let s = source(for: g, metric: id), let x = s.data.series(id) else { r.low = 0; r.high = 100; return r }
        let w = window(g, s); r.data = s; r.series = x; r.window = w; r.time = s.link.data(t)
        let extent = once(["extent", s.id, id, w] as [AnyHashable]) { x.extent(w) ?? x.extent() }
        if m.cumulative { r.offset = once(["start", s.id, id, w] as [AnyHashable]) { x.values[x.indices(w)].first(where: \.isFinite) ?? 0 } }
        else if own, o.relative, let e = extent { r.offset = e.lowerBound }
        if g.allData || t >= (g.data.start ?? -.infinity) && t <= (g.data.end ?? .infinity) {
            r.value = x.smoothed(at: r.time, each: own ? o.smoothing : 0).map(r.show)
        } else if m.cumulative { r.value = x.value(at: min(max(r.time, w.lowerBound), w.upperBound)).map(r.show) }

        var lo = 0.0, hi = 100.0
        if let fixed = m.range { lo = u.from(fixed.lowerBound, m.quantity); hi = u.from(fixed.upperBound, m.quantity) }
        else if let e = extent {
            let a = r.show(e.lowerBound), b = r.show(e.upperBound)
            lo = min(a, b); hi = max(a, b)
            if m.quantity == .pace { lo = max(0, lo * 0.9); hi = min(hi, lo * 3 + 60) }
            else {
                let step = Ticks.step(hi - min(lo, m.quantity == .altitude ? lo : 0), 5)
                if lo >= 0, lo < hi * 0.5 || m.quantity == .speed || m.cumulative { lo = 0 } else { lo = floor(lo / step) * step }
                hi = max(ceil(hi * 1.02 / step) * step, lo + step)
                if m.quantity == .speed { hi = Self.niceMaximum(r.show(e.upperBound)) }
                if lo < 0, hi > 0, m.quantity != .temperature, m.quantity != .altitude { hi = max(hi, -lo); lo = -hi }     // keep zero centred
            }
        }
        r.low = own ? o.minimum ?? lo : lo; r.high = own ? o.maximum ?? hi : hi
        if r.high <= r.low { r.high = r.low + 1 }
        return r
    }

    /// A round full-scale value a little above the highest reading.
    static func niceMaximum(_ peak: Double) -> Double {
        let target = max(peak * 1.1, 5), p = pow(10, floor(log10(target)))
        return [1, 1.2, 1.5, 2, 3, 4, 5, 6, 8, 10].map { $0 * p }.first { $0 >= target } ?? 10 * p
    }

    /// Values for a graph: at most `n` points, keeping peaks.
    func graph(_ r: Reading, points n: Int = 360) -> [(t: Double, v: Double?)] {
        guard let s = r.series, let d = r.data else { return [] }
        let key: [AnyHashable] = ["graph", d.id, r.metric.id, r.window, r.unit, r.offset, n]
        return once(key) { () -> [(t: Double, v: Double?)] in
            let i = s.indices(r.window); guard !i.isEmpty else { return [] }
            let step = max(1, i.count / n * 2)
            var out: [(t: Double, v: Double?)] = []
            for a in stride(from: i.lowerBound, to: i.upperBound, by: step) {
                let part = a..<min(a + step, i.upperBound), good = part.filter { s.values[$0].isFinite }
                guard let lo = good.min(by: { s.values[$0] < s.values[$1] }), let hi = good.max(by: { s.values[$0] < s.values[$1] }) else { out.append((s.times[a], nil)); continue }
                for k in Set([lo, hi]).sorted() { out.append((s.times[k], r.show(s.values[k]))) }
            }
            return out
        }
    }
}

enum Ticks {
    static func step(_ span: Double, _ parts: Int) -> Double {
        guard span > 0, span.isFinite else { return 1 }
        let raw = span / Double(max(parts, 1)), p = pow(10, floor(log10(raw)))
        return [1, 2, 2.5, 5, 10].map { $0 * p }.min { abs($0 - raw) < abs($1 - raw) }!
    }
    /// Labelled positions between two ends.
    static func major(_ lo: Double, _ hi: Double, _ o: TickOptions, _ parts: Int, degrees: Bool = false) -> [Double] {
        if o.count > 0 { return (0...o.count).map { lo + (hi - lo) * Double($0) / Double(o.count) } }
        var s = step(hi - lo, parts)
        if degrees { s = [5, 10, 15, 30, 45, 90].min { abs($0 - (hi - lo) / Double(parts)) < abs($1 - (hi - lo) / Double(parts)) }! }
        let a = Int((lo / s - 1e-6).rounded(.up)), b = Int((hi / s + 1e-6).rounded(.down))
        return a <= b && b - a < 200 ? (a...b).map { Double($0) * s } : [lo, hi]
    }
    static func text(_ v: Double) -> String { abs(v) < 1e-9 ? "0" : abs(v) >= 10_000 ? String(format: "%gk", v / 1000) : String(format: abs(v) < 100 ? "%.3g" : "%.4g", v) }
}
