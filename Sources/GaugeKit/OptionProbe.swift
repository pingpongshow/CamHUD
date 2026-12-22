import CoreGraphics
import Foundation
import TelemetryKit

/// Every setting a gauge can have.
public enum GaugeOption: String, CaseIterable, Sendable {
    case title, text, textPlace, decimals, unit, label, labelText, icon, symbol
    case ticks, tickNumbers, tickFill, tickLength, tickThickness, tickCount
    case thickness, backdrop, roundCaps, needle, horizontal, adaptive, warnAbove
    case minimum, maximum, smoothing, relative, reversed, threshold, onText, offText, seconds
    case pathWidth, markerSize, colorBy, mapStyle, mapOpacity, margin, square, trackUp, zoom, tilt, showAll, turn
    case clock, clockSource, clockFormat, target, content, alignment, motion, motionFrom, motionTo, mediaOffset, aspect, rows
    case mainColor, pathColor, textColor, upColor, downColor, shadeColor
    case dataRange

    public var title_: String { rawValue.reduce(into: "") { $0 += $1.isUppercase ? " " + $1.lowercased() : String($1) } }

    /// Different values to try. An option matters when any of them changes the picture.
    var trials: [@Sendable (inout Gauge) -> Void] {
        let c = RGBA(0.2, 0.9, 0.4)
        switch self {
        case .title: return [{ $0.options.title.show.toggle() }]
        case .text: return [{ $0.options.text.show.toggle() }, { $0.options.text.size *= 1.5 }]
        case .textPlace: return [{ $0.options.text.x += 9 }, { $0.options.text.y += 9 }]
        case .decimals: return [{ $0.options.decimals = 3 }, { $0.options.decimals = 0 }]
        case .unit: return [{ g in g.options.unit = Metric.named(g.metric).quantity.units.dropFirst().first?.symbol ?? "" }, { $0.options.unit = "mph" }, { $0.options.unit = "ft" }]
        case .label: return [{ $0.options.label.show.toggle() }, { $0.options.label.size *= 1.5 }]
        case .labelText: return [{ $0.options.labelText = "Wx" }]
        case .icon: return [{ $0.options.icon.show.toggle() }, { $0.options.icon.size *= 1.4 }]
        case .symbol: return [{ $0.options.symbol = "star.fill" }]
        case .ticks: return [{ $0.options.ticks.show.toggle() }]
        case .tickNumbers: return [{ $0.options.ticks.numbers.toggle() }]
        case .tickFill: return [{ $0.options.ticks.fill.toggle() }]
        case .tickLength: return [{ $0.options.ticks.length = 2 }]
        case .tickThickness: return [{ $0.options.ticks.thickness = 2.5 }]
        case .tickCount: return [{ $0.options.ticks.count = 3 }, { $0.options.ticks.count = 8 }]
        case .thickness: return [{ $0.options.thickness = 1.8 }]
        case .backdrop: return [{ $0.options.backdrop.toggle() }]
        case .roundCaps: return [{ $0.options.roundCaps.toggle() }]
        case .needle: return [{ $0.options.needle.toggle() }]
        case .horizontal: return [{ $0.options.horizontal.toggle() }]
        case .adaptive: return [{ $0.options.adaptive.toggle() }]
        case .warnAbove: return [{ $0.options.warnAbove = -1e6 }]
        case .minimum: return [{ $0.options.minimum = -500 }, { $0.options.minimum = 1 }]
        case .maximum: return [{ $0.options.maximum = 5000 }]
        case .smoothing: return [{ $0.options.smoothing = 60; $0.options.decimals = 3 }]
        case .relative: return [{ $0.options.relative.toggle() }]
        case .reversed: return [{ $0.options.reversed.toggle() }]
        case .threshold: return [{ $0.options.threshold = 1e6 }, { $0.options.threshold = -1e6 }]
        case .onText: return [{ $0.options.onText = "Wx"; $0.options.threshold = -1e6 }]
        case .offText: return [{ $0.options.offText = "Wx"; $0.options.threshold = 1e6 }]
        case .seconds: return [{ $0.options.seconds = 20 }]
        case .pathWidth: return [{ $0.options.pathWidth = 2 }]
        case .markerSize: return [{ $0.options.markerSize = 2 }]
        case .colorBy: return [{ $0.options.colorBy = "speed" }]
        case .mapStyle: return [{ $0.options.mapStyle = $0.options.mapStyle == .satellite ? .none : .satellite }]
        case .mapOpacity: return [{ $0.options.mapOpacity = 0.4 }]
        case .margin: return [{ $0.options.margin = 0.3 }]
        case .square: return [{ $0.options.square.toggle() }]
        case .trackUp: return [{ $0.options.trackUp.toggle() }]
        case .zoom: return [{ $0.options.zoom = 1500 }]
        case .tilt: return [{ $0.options.tilt = 45 }]
        case .showAll: return [{ $0.options.showAll.toggle() }]
        case .turn: return [{ $0.options.turn = 40 }]
        case .clock: return [{ $0.options.clock = .stopwatch }, { $0.options.clock = .time }]
        case .clockSource: return [{ $0.options.clockSource = .custom; $0.options.clock = .time }]
        case .clockFormat: return [{ $0.options.clockFormat = "yyyy"; $0.options.clock = .time }]
        case .target: return [{ $0.options.target = 30 }]
        case .content: return [{ $0.options.content = "Wx" }]
        case .alignment: return [{ $0.options.alignment = 0 }, { $0.options.alignment = 2 }]
        case .motion: return [{ $0.options.motion = .scale; $0.options.motionFrom = 0; $0.options.motionTo = 1 }]
        case .motionFrom: return [{ $0.options.motionFrom -= 70 }]
        case .motionTo: return [{ $0.options.motionTo += 70 }]
        case .mediaOffset: return [{ $0.options.mediaOffset += 20 }]
        case .aspect: return [{ $0.options.aspect *= 1.5 }]
        case .rows: return [{ $0.options.rows = 2 }]
        case .mainColor: return [{ $0.colors.main = c }]
        case .pathColor: return [{ $0.colors.path = c }]
        case .textColor: return [{ $0.colors.text = c }]
        case .upColor: return [{ $0.colors.up = c }, { $0.colors.up = c; $0.options.warnAbove = -1e6 }]
        case .downColor: return [{ $0.colors.down = c }]
        case .shadeColor: return [{ $0.colors.shade = c }]
        case .dataRange: return [{ $0.data.start = 50 }, { $0.data.end = 70 }]
        }
    }
}

/// Finds which settings affect a gauge by drawing it on a sample ride and looking for a difference.
public enum OptionProbe {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [String: Set<GaugeOption>] = [:]

    private final class Sample: MapSource, MediaSource, @unchecked Sendable {
        private let art: [CGImage] = [CGColor(srgbRed: 0.8, green: 0.3, blue: 0.2, alpha: 1), CGColor(srgbRed: 0.2, green: 0.5, blue: 0.8, alpha: 1)].map { k in
            let c = CGContext(data: nil, width: 32, height: 24, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFillColor(k); c.fill(CGRect(x: 0, y: 0, width: 32, height: 24)); c.setFillColor(.white); c.fill(CGRect(x: 2, y: 13, width: 9, height: 9)); return c.makeImage()!
        }
        func pictures(_ area: WorldRect, style: MapStyle, pixelsAcross: Double) -> [(CGImage, WorldRect)] { style == .none ? [] : [(art[style == .satellite ? 1 : 0], area)] }
        func credit(_ s: MapStyle) -> String { s == .none ? "" : "Map" }
        func picture(_ p: String) -> CGImage? { p.isEmpty ? nil : art[p == "Wx" ? 1 : 0] }
        func frame(_ p: String, at t: Double) -> CGImage? { p.isEmpty ? nil : art[(p == "Wx") != (Int(t / 20) % 2 == 0) ? 1 : 0] }
    }
    /// A sample ride containing every measurement.
    public static let sample: GaugeEnvironment = {
        let d = DataSet(DemoRide.recording()), s = Sample(); var l = LapSettings(); l.sectors = [40.0, 55].compactMap { GateLine(across: d, at: $0) }
        return GaugeEnvironment(sources: [DataSource(id: UUID(), name: "Sample", data: d, link: SyncLink())], laps: l, range: 0...180, map: s, media: s)
    }()

    /// The largest difference between two pictures, and how many pixels differ clearly.
    static func difference(_ a: CGImage?, _ b: CGImage?) -> (worst: Int, count: Int) {
        guard let a, let b else { return a == nil && b == nil ? (0, 0) : (255, .max) }
        guard a.width == b.width, a.height == b.height else { return (255, .max) }
        return difference(GaugeRenderer.bytes(a), GaugeRenderer.bytes(b))
    }
    static func difference(_ a: [UInt8], _ b: [UInt8]) -> (worst: Int, count: Int) {
        guard a.count == b.count else { return (255, .max) }
        if a == b { return (0, 0) }
        var worst = 0, count = 0
        a.withUnsafeBufferPointer { p in b.withUnsafeBufferPointer { q in
            for i in stride(from: 0, to: p.count, by: 4) { var d = 0; for k in i..<i + 4 { d = max(d, abs(Int(p[k]) - Int(q[k]))) }; if d > worst { worst = d }; if d > 20 { count += 1 } } } }
        return (worst, count)
    }
    public static func options(for g: Gauge) -> Set<GaugeOption> {
        let key = "\(g.form)|\(g.style)|\(g.metric)|\(g.options.motion)|\(g.options.mapStyle == .none)|\(g.options.horizontal)|\(g.options.clock)|\(g.options.trackUp)"
        if let k = lock.withLock({ known[key] }) { return k }
        var base = Gauge(); base.form = g.form; base.style = g.style; base.metric = g.metric.isEmpty ? "speed" : g.metric; base.size = 0.8
        base.options.motion = g.options.motion; base.options.mapStyle = g.options.mapStyle; base.options.horizontal = g.options.horizontal; base.options.clock = g.options.clock; base.options.trackUp = g.options.trackUp
        if base.form == .image || base.form == .video || base.form == .text { base.options.content = "a\nbcd" }
        if base.metric == "speed" || base.metric == "alt" { base.options.minimum = nil }
        let size = CGSize(width: 400, height: 250), times = [60.3, 97.4]
        func look(_ g: Gauge) -> [[UInt8]] { times.map { t in GaugeRenderer.image(g, sample, at: t, canvas: size).map { GaugeRenderer.bytes($0.image) } ?? [] } }
        let plain = look(base), all = GaugeOption.allCases; var hit = [Bool](repeating: false, count: all.count)
        hit.withUnsafeMutableBufferPointer { b in nonisolated(unsafe) let out = b
            DispatchQueue.concurrentPerform(iterations: all.count) { i in out[i] = all[i].trials.contains { f in var q = base; f(&q); return zip(look(q), plain).contains { difference($0, $1).count > 3 } } } }
        var found = Set(zip(all, hit).filter(\.1).map(\.0))
        if base.style == .image && base.form == .value { found.insert(.content) }
        lock.withLock { known[key] = found }; return found
    }
}
