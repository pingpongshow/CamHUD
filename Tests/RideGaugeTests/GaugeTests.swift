import AppKit
import XCTest
@testable import GaugeKit
@testable import TelemetryKit

final class GaugeTests: XCTestCase {
    static let ride = DataSet(DemoRide.recording(), rider: { var r = RiderSettings(); r.target = Place(46.25, 7.3); return r }())
    static func environment(_ t: ClosedRange<Double> = 0...180) -> GaugeEnvironment {
        var l = LapSettings(); l.sectors = [40.0, 55].compactMap { GateLine(across: ride, at: $0) }
        return GaugeEnvironment(sources: [DataSource(id: UUID(), name: "Demo", data: ride, link: SyncLink())], laps: l, range: t, media: TestMedia())
    }
    final class TestMedia: MediaSource, @unchecked Sendable {
        let art: CGImage = { let c = CGContext(data: nil, width: 160, height: 90, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setFillColor(CGColor(red: 0.2, green: 0.6, blue: 0.4, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: 160, height: 90)); c.setFillColor(.white); c.fill(CGRect(x: 10, y: 60, width: 30, height: 20)); return c.makeImage()! }()
        func picture(_ p: String) -> CGImage? { p.isEmpty ? nil : art }
        func frame(_ p: String, at t: Double) -> CGImage? { art }
    }
    func pixels(_ i: CGImage) -> [UInt8] { GaugeRenderer.bytes(i) }
    func ink(_ i: CGImage) -> Double { let p = pixels(i); return Double(stride(from: 3, to: p.count, by: 4).reduce(0) { $0 + (p[$1] > 40 ? 1 : 0) }) / Double(i.width * i.height) }

    static var everything: [Gauge] {
        GaugeType.all.map { t in var g = t.make(); if g.metric == "" { g.metric = "battery" }; if g.form == .image { g.options.content = "x" }; return g }
            + GaugeStyle.allCases.map { s in var g = Gauge(); g.name = "Style: " + s.title; g.style = s; if s == .tilt || s == .positiveNegative { g.metric = "gps lean" }; if s == .compass || s == .protractor { g.metric = "bearing" }; return g }
            + ["completion", "gradient"].map { s in var g = Gauge(); g.name = s + " vertical"; g.style = GaugeStyle(rawValue: s)!; g.options.horizontal = false; return g }
    }

    /// No text may touch other text or leave its gauge: every gauge and style, all units, several moments.
    func testTextNeverCollides() {
        let base = Self.environment(), canvas = CGSize(width: 1000, height: 1000); var bad: [String: String] = [:], looked = 0
        func apart(_ a: [CGPoint], _ b: [CGPoint]) -> Double {      // gap along the best separating direction; below zero they overlap
            var best = -Double.infinity
            for q in [a, b] { for i in 0..<4 { let d = CGPoint(x: q[(i + 1) % 4].x - q[i].x, y: q[(i + 1) % 4].y - q[i].y), l = max(hypot(d.x, d.y), 1e-9); let u = a.map { ($0.x * d.y - $0.y * d.x) / l }, v = b.map { ($0.x * d.y - $0.y * d.x) / l }; best = max(best, u.min()! - v.max()!, v.min()! - u.max()!) } }
            return best
        }
        var list = GaugeType.all.map { ($0.name, $0.make()) }
        for s in GaugeStyle.allCases { for m in ["speed", "alt", "engine", "power", "gps lean", "vertical speed", "bearing", "battery", "pace", "hr", "gps accel lat", "brake pressure", "slope", "temp"] { var g = Gauge(); g.style = s; g.metric = m; list.append(("\(s.title) of \(m)", g)) } }
        defer { Pen.seen = nil }
        for units in UnitSystem.allCases { var look = base.look; look.units = units; look.unitChoice = [:]
            let e = GaugeEnvironment(sources: base.sources, look: look, laps: base.laps, range: 0...180, media: TestMedia())
            for (name, var g) in list { g.x = 0.5; g.y = 0.5; g.size = 0.9
                for t in [3.0, 41, 60, 97, 133, 171] {
                    let c = GaugeRenderer.canvas(8, 8)!; c.translateBy(x: 0, y: 1000); c.scaleBy(x: 1, y: -1); Pen.seen = []; GaugeRenderer.draw(g, e, at: t, in: c, canvas: canvas)
                    let f = GaugeRenderer.frame(g, e, at: t, canvas: canvas), k = 9.0, all = Pen.seen!.filter { $0.alpha > 0.1 }; looked += all.count
                    let slides = g.form == .value && g.style == .tape
                    for (i, a) in all.enumerated() {
                        for q in a.corners where !f.insetBy(dx: -0.3 * k, dy: -0.3 * k).contains(CGPoint(x: q.x, y: 1000 - q.y)) { bad["\(name): \(a.text) leaves the gauge", default: ""] = "\(units) at \(t)" }
                        if hypot(a.corners[3].x - a.corners[0].x, a.corners[3].y - a.corners[0].y) < 2.2 * k { bad["\(name): \(a.text) is too small"] = "\(units) at \(t)" }
                        for b in all.dropFirst(i + 1) where !slides && apart(a.corners, b.corners) < 0.2 * k { bad["\(name): \(a.text) touches \(b.text)"] = "\(units) at \(t)" }
                    }
                } } }
        XCTAssertGreaterThan(looked, 10_000)
        XCTAssertTrue(bad.isEmpty, "\(bad.count) problems:\n" + bad.map { "\($0.key) (\($0.value))" }.sorted().prefix(400).joined(separator: "\n"))
    }

    /// The project's units apply everywhere, one kind of measurement can differ, and a gauge's own unit wins.
    func testUnits() {
        let base = Self.environment()
        func shown(_ metric: String, _ units: UnitSystem, _ choice: [String: String] = [:], own: String = "") -> (Double, String) {
            var look = base.look; look.units = units; look.unitChoice = choice; var g = Gauge(); g.metric = metric; g.options.unit = own; g.options.decimals = 3
            let r = GaugeEnvironment(sources: base.sources, look: look, laps: base.laps, range: 0...180).reading(metric, g, at: 60); return (Double(r.number.replacingOccurrences(of: ",", with: "")) ?? .nan, r.unit.symbol)
        }
        let kmh = shown("speed", .metric), mph = shown("speed", .imperial), kn = shown("speed", .nautical), si = shown("speed", .metric, ["speed": "m/s"]), own = shown("speed", .imperial, ["speed": "kn"], own: "m/s")
        XCTAssertEqual([kmh.1, mph.1, kn.1, si.1, own.1], ["km/h", "mph", "kn", "m/s", "m/s"])
        XCTAssertEqual(mph.0, kmh.0 / 1.609344, accuracy: 0.01); XCTAssertEqual(kn.0, kmh.0 / 1.852, accuracy: 0.01); XCTAssertEqual(si.0, kmh.0 / 3.6, accuracy: 0.01); XCTAssertEqual(own.0, si.0, accuracy: 0.001)
        let m = shown("alt", .metric), ft = shown("alt", .imperial); XCTAssertEqual(ft.1, "ft"); XCTAssertEqual(ft.0, m.0 / 0.3048, accuracy: 0.01)
    }

    func testEveryGaugeAndStyleDrawsAndMoves() throws {
        let e = Self.environment(), size = CGSize(width: 1920, height: 1080)
        let still: Set<String> = ["Watermark", "Title", "Picture", "Video in picture", "White balance", "F-number", "Focal length", "Coolant pressure", "Distance timer", "Thermometer", "Battery temperature", "Dive speed"]
        for g in Self.everything {
            let a = try XCTUnwrap(GaugeRenderer.image(g, e, at: 60, canvas: size), g.name), b = try XCTUnwrap(GaugeRenderer.image(g, e, at: 97.4, canvas: size))
            XCTAssertGreaterThan(ink(a.image), 0.02, "\(g.name) is nearly empty")
            if !still.contains(g.name) { XCTAssertNotEqual(pixels(a.image), pixels(b.image), "\(g.name) doesn't change") }
        }
    }

    /// Any style must accept any measurement, missing data, and odd limits without failing.
    func testEveryStyleWithEveryMeasurement() {
        let e = Self.environment(), empty = GaugeEnvironment(sources: [], range: 0...10), size = CGSize(width: 480, height: 270)
        for s in GaugeStyle.allCases { for m in Metric.all.map(\.id) + ["nothing"] { var g = Gauge(); g.style = s; g.metric = m
            XCTAssertNotNil(GaugeRenderer.image(g, e, at: 33.3, canvas: size), "\(s) \(m)"); XCTAssertNotNil(GaugeRenderer.image(g, empty, at: 3, canvas: size)) }
            for (lo, hi) in [(5.0, 5.0), (10, -10), (-1e9, 1e9), (0, 1e-9)] { var g = Gauge(); g.style = s; g.options.minimum = lo; g.options.maximum = hi; XCTAssertNotNil(GaugeRenderer.image(g, e, at: 60, canvas: size)) } }
        for f in GaugeForm.allCases { var g = Gauge(); g.form = f; XCTAssertNotNil(GaugeRenderer.image(g, empty, at: 3, canvas: size), "\(f)") }
    }

    /// Changing an option must change the picture.
    func testOptionsTakeEffect() throws {
        let e = Self.environment(), size = CGSize(width: 960, height: 540)
        func differs(_ name: String, _ base: Gauge, _ change: (inout Gauge) -> Void) throws {
            var b = base; change(&b)
            let x = try XCTUnwrap(GaugeRenderer.image(base, e, at: 60, canvas: size)), y = try XCTUnwrap(GaugeRenderer.image(b, e, at: 60, canvas: size))
            XCTAssertGreaterThan(OptionProbe.difference(pixels(x.image), pixels(y.image)).count, 3, name)
        }
        let arc = Gauge(); var mini = Gauge(); mini.style = .mini; var path = Gauge(); path.form = .path; var bar = Gauge(); bar.style = .completion; var alt = Gauge(); alt.metric = "alt"; alt.style = .mini; var pic = Gauge(); pic.style = .image; pic.options.content = "x"
        let checks: [(String, Gauge, (inout Gauge) -> Void)] = [
            ("title", arc, { $0.options.title.show = true }), ("text size", arc, { $0.options.text.size = 1.4 }), ("text x", arc, { $0.options.text.x = 5 }), ("text off", arc, { $0.options.text.show = false }), ("decimals", arc, { $0.options.decimals = 2 }),
            ("label", arc, { $0.options.labelText = "hi" }), ("label off", mini, { $0.options.label.show = false }), ("icon off", mini, { $0.options.icon.show = false }), ("symbol", mini, { $0.options.symbol = "star.fill" }), ("icon size", mini, { $0.options.icon.size = 0.5 }),
            ("ticks off", arc, { $0.options.ticks.show = false }), ("tick length", arc, { $0.options.ticks.length = 2 }), ("tick thickness", arc, { $0.options.ticks.thickness = 2 }), ("tick numbers", arc, { $0.options.ticks.numbers = false }), ("tick count", arc, { $0.options.ticks.count = 3 }), ("tick fill", arc, { $0.options.ticks.fill = false }),
            ("thickness", arc, { $0.options.thickness = 2 }), ("backdrop", arc, { $0.options.backdrop = false }), ("caps", arc, { $0.options.roundCaps = false }), ("adaptive", arc, { $0.options.adaptive = true }), ("warn", arc, { $0.options.warnAbove = 1 }), ("minimum", arc, { $0.options.minimum = -50 }), ("maximum", arc, { $0.options.maximum = 400 }),
            ("unit", arc, { $0.options.unit = "mph" }), ("smoothing", arc, { $0.options.smoothing = 30; $0.options.decimals = 2 }), ("relative", alt, { $0.options.relative = true }), ("horizontal", bar, { $0.options.horizontal = false }), ("needle", { var g = Gauge(); g.style = .circular; return g }(), { $0.options.needle = false }),
            ("main colour", arc, { $0.colors.main = RGBA(0, 1, 0) }), ("text colour", arc, { $0.colors.text = RGBA(0, 1, 0) }), ("path colour", path, { $0.colors.path = RGBA(1, 0, 1) }), ("shade colour", arc, { $0.colors.shade = RGBA(1, 0, 1) }), ("rotation", arc, { $0.rotation = 30 }), ("opacity", arc, { $0.opacity = 0.5 }),
            ("path width", path, { $0.options.pathWidth = 2 }), ("marker", path, { $0.options.markerSize = 2 }), ("colour by", path, { $0.options.colorBy = "speed" }), ("turn", path, { $0.options.turn = 45 }), ("margin", path, { $0.options.margin = 0.3 }), ("only ridden", path, { $0.options.showAll = false }), ("data start", path, { $0.data.start = 40 }),
            ("motion", pic, { $0.options.motion = .fade }), ("motion range", pic, { $0.options.motionTo = 300 }),
        ]
        for (n, g, f) in checks { try differs(n, g, f) }
        for (k, v) in [("fade", 0.5)] { var g = arc; g.visible = TrimRange(start: 58, end: 90); g.fade = 4; XCTAssertEqual(GaugeRenderer.opacity(g, e, at: 60), v, accuracy: 1e-9, k); XCTAssertEqual(GaugeRenderer.opacity(g, e, at: 50), 0) }
    }

    func testReadingsMatchTheData() throws {
        let e = Self.environment(20...100); var g = Gauge()
        XCTAssertEqual(e.reading("speed", g, at: 60).value!, Self.ride.series("speed")!.value(at: 60)! * 3.6, accuracy: 1e-9)
        g.metric = "distance"; XCTAssertEqual(e.reading("distance", g, at: 20).value!, 0, accuracy: 0.01)                 // counts from the start of the part being exported
        let d = Self.ride.series("distance")!; XCTAssertEqual(e.reading("distance", g, at: 80).value!, (d.value(at: 80)! - d.value(at: 20)!) / 1000, accuracy: 0.001)
        g.options.unit = "mi"; XCTAssertEqual(e.reading("distance", g, at: 80).value!, (d.value(at: 80)! - d.value(at: 20)!) / 1609.344, accuracy: 0.001)
        g.metric = "slope"; g.options.unit = "°"; XCTAssertEqual(e.reading("slope", g, at: 60).value!, atan(Self.ride.series("slope")!.value(at: 60)! / 100) * 180 / .pi, accuracy: 1e-9)
        XCTAssertEqual(e.reading("shutter", g, at: 60).number.prefix(2), "1/")
        XCTAssertEqual(GaugeEnvironment.niceMaximum(72), 80); XCTAssertEqual(GaugeEnvironment.niceMaximum(0), 5)
    }

    func testSavedGaugesFromOtherVersionsStillOpen() throws {
        var g = Gauge(); g.options.decimals = 2; g.colors.main = RGBA(1, 0, 0)
        XCTAssertEqual(try JSONDecoder().decode(Gauge.self, from: JSONEncoder().encode(g)), g)
        let old = try Lenient.decode(Data(#"{"metric":"alt","options":{"thickness":2},"future":1}"#.utf8), over: Gauge())
        XCTAssertEqual(old.metric, "alt"); XCTAssertEqual(old.options.thickness, 2); XCTAssertEqual(old.options.text.size, 1)
    }

    func testDrawingSpeed() {
        let e = Self.environment(); var list = ["Speedometer", "GPS path", "Lap timer", "Heart rate", "Altitude vs distance", "Compass picture", "Dashboard", "Acceleration (GPS)"].map { n in GaugeType.all.first { $0.name == n }!.make() }
        for i in list.indices { list[i].id = UUID() }
        let start = Date(); for i in 0..<60 { DispatchQueue.concurrentPerform(iterations: list.count) { _ = GaugeRenderer.image(list[$0], e, at: 30 + Double(i) / 30, canvas: CGSize(width: 3840, height: 2160)) } }
        print("8 gauges at 4K: \(Int(60 / Date().timeIntervalSince(start))) frames per second (debug build)")
    }

    /// Pictures of everything, for checking by eye. Set RIDEGAUGE_SHEET to a folder to save them.
    func testContactSheet() throws {
        guard let folder = ProcessInfo.processInfo.environment["RIDEGAUGE_SHEET"] else { return }
        let e = Self.environment(), all = Self.everything, per = 30
        for page in 0...(all.count - 1) / per {
            let W = 1500, H = 1250, c = GaugeRenderer.canvas(W, H)!
            c.setFillColor(CGColor(srgbRed: 0.36, green: 0.45, blue: 0.5, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: W, height: H)); c.translateBy(x: 0, y: CGFloat(H)); c.scaleBy(x: 1, y: -1)
            for (i, g) in all.dropFirst(page * per).prefix(per).enumerated() {
                var g = g; let d = GaugeRenderer.design(g, e, 60), k = min(220 / d.width, 190 / d.height); g.size = k * 100 / Double(H)
                g.x = (Double(i % 6) + 0.5) / 6; g.y = (Double(i / 6) + 0.46) / 5; g.opacity = 1; GaugeRenderer.draw(g, e, at: 60, in: c, canvas: CGSize(width: W, height: H))
                Pen(c).text(g.name, g.x * Double(W), (Double(i / 6) + 0.95) / 5 * Double(H), 12, .white)
            }
            try NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: folder).appendingPathComponent("sheet\(page).png"))
        }
    }
}
