import CoreGraphics
import CoreImage
import Foundation
import TelemetryKit

private let perspective = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])

/// Gauges with their own layout.
extension Artist {
    // MARK: Paths and maps

    private struct Route { var pts: [CGPoint], times: [Double], tones: [Double]?, center: Place }
    /// The track in map coordinates, thinned to what can be seen.
    private func route() -> (DataSource, Route)? {
        guard let s = e.source(for: g, metric: "track") else { return nil }
        let w = e.window(g, s), r: Route? = e.once(["route", s.id, w, o.colorBy] as [AnyHashable]) { () -> Route? in
            let k = s.data.track, i = Series(k.times, []).indices(w)
            guard i.count > 1 else { return nil }
            let step = max(1, i.count / 2500), pick = Array(stride(from: i.lowerBound, to: i.upperBound, by: step)) + [i.upperBound - 1]
            let times = pick.map { k.times[$0] }
            var tones: [Double]?
            if !o.colorBy.isEmpty, let c = s.data.series(o.colorBy), let x = c.extent(w), x.upperBound > x.lowerBound { tones = times.map { c.value(at: $0).map { ($0 - x.lowerBound) / (x.upperBound - x.lowerBound) } ?? 0 } }
            return Route(pts: pick.map { worldPoint(k.places[$0]) }, times: times, tones: tones, center: k.places[i.lowerBound])
        }
        return r.map { (s, $0) }
    }
    private func heat(_ f: Double) -> RGBA { down.mix(RGBA(hex: 0xFFD23F), f * 2).mix(up, f * 2 - 1) }

    private func strokeRoute(_ r: Route, _ m: (CGPoint) -> CGPoint, width k: Double, _ c: RGBA, upTo: Double? = nil) {
        var pts = r.pts.map(m)
        if let u = upTo { pts = Array(pts.prefix(Series(r.times, []).index(u) + 1)) }
        if let tones = r.tones { for i in stride(from: 1, to: pts.count, by: 1) { p.line(pts[i - 1], pts[i], k, heat(tones[i]), round: true) } } else { p.poly(pts, k, c) }
    }
    private func marker(_ q: CGPoint, heading: Double?, _ k: Double) {
        p.circle(q.x, q.y, 4.2 * k, .white); p.circle(q.x, q.y, 3 * k, main)
        _ = heading
    }
    private func outline(_ b: CGRect) -> CGPath { o.square ? CGPath(roundedRect: b, cornerWidth: 7, cornerHeight: 7, transform: nil) : CGPath(ellipseIn: b, transform: nil) }

    func gpsPath(_ b: CGRect) {
        guard let (s, r) = route() else { placeholder("location.slash"); return }
        let xs = r.pts.map(\.x), ys = r.pts.map(\.y), cx = (xs.min()! + xs.max()!) / 2, cy = (ys.min()! + ys.max()!) / 2, a = o.turn * .pi / 180
        func spin(_ q: CGPoint) -> CGPoint { let x = q.x - cx, y = q.y - cy; return CGPoint(x: x * cos(a) - y * sin(a), y: x * sin(a) + y * cos(a)) }
        // Fit after turning. Round frames need the farthest corner to stay inside.
        let t = r.pts.map(spin), hasMap = o.mapStyle != .none, room = min(b.width, b.height) / 2 * (1 - 2 * min(max(o.margin, 0), 0.45)), x0 = (t.map(\.x).min()! + t.map(\.x).max()!) / 2, y0 = (t.map(\.y).min()! + t.map(\.y).max()!) / 2
        let reach = o.square || !hasMap ? t.map { max(abs($0.x - x0), abs($0.y - y0)) }.max()! : t.map { hypot($0.x - x0, $0.y - y0) }.max()!
        let k = room / max(reach, worldPerMetre(at: r.center.lat) * 10)
        func place(_ q: CGPoint) -> CGPoint { let v = spin(q); return CGPoint(x: b.midX + (v.x - x0) * k, y: b.midY + (v.y - y0) * k) }
        if hasMap {
            p.saved {
                p.c.addPath(outline(b)); p.c.clip(); p.c.setFillColor(shade.cg); p.c.fill(b)
                let half = Double(b.width) / k * 0.75, mx = cx + x0 * cos(a) + y0 * sin(a), my = cy - x0 * sin(a) + y0 * cos(a)
                p.c.translateBy(x: b.midX, y: b.midY); p.c.rotate(by: a); p.c.scaleBy(x: k, y: k); p.c.translateBy(x: -mx, y: -my)
                map(WorldRect(mx - half, my - half, half * 2, half * 2), across: Double(b.width) * 1.5 * pixels)
            }
            credit(b)
            p.c.setStrokeColor(text.opacity(0.7).cg); p.c.setLineWidth(1.4 * o.thickness); p.c.addPath(outline(b.insetBy(dx: 0.7, dy: 0.7))); p.c.strokePath()
        } else if o.backdrop, g.colors.shade != nil { p.c.setFillColor(shade.cg); p.c.addPath(outline(b)); p.c.fillPath() }
        let now = s.link.data(self.t), wide = 2.6 * o.pathWidth
        if o.showAll { strokeRoute(r, place, width: wide, r.tones == nil && !hasMap ? path.opacity(0.95) : path) }
        if o.ticks.fill || !o.showAll { strokeRoute(r, place, width: wide * (o.showAll ? 1.05 : 1), o.showAll ? main : path, upTo: now) }
        if let here = s.data.place(at: now) { marker(place(worldPoint(here)), heading: nil, o.markerSize) }
        if o.label.show, let f = r.pts.first { let q = place(f); p.ring(q.x, q.y, 2.2, 1.2, .white) }
    }

    private func map(_ area: WorldRect, across: Double) {
        guard let m = e.map else { return }
        p.c.setAlpha(o.mapOpacity)
        for (i, q) in m.pictures(area, style: o.mapStyle, pixelsAcross: across) { p.image(i, CGRect(x: q.x, y: q.y, width: q.w, height: q.h).insetBy(dx: -q.w * 0.0008, dy: -q.h * 0.0008), o.mapOpacity) }
        p.c.setAlpha(1)
    }
    private func credit(_ b: CGRect) {
        guard let s = e.map?.credit(o.mapStyle), !s.isEmpty else { return }
        let z = 4.2, y = o.square ? b.maxY - 5 : b.maxY - 10, k = min(p.width(s, z), b.width * 0.62)
        p.box(CGRect(x: b.midX - k / 2 - 2, y: y - 3.2, width: k + 4, height: 6.4), 2, RGBA(0, 0, 0, 0.45)); p.text(s, b.midX, y, z, RGBA(1, 1, 1, 0.9), fit: k)
    }

    func dynamicMap() {
        let b = CGRect(x: 0, y: 0, width: w, height: h)
        guard let (s, r) = route() else { placeholder("location.slash"); return }
        let now = s.link.data(t), here = s.data.place(at: now) ?? s.data.place(at: min(max(now, r.times[0]), r.times.last!)) ?? r.center
        let c = worldPoint(here), k = Double(b.width) / (max(o.zoom, 20) * worldPerMetre(at: here.lat)), turn = (o.trackUp ? -(s.data.series("bearing")?.smoothed(at: now, each: 4) ?? 0) : 0) + o.turn, a = turn * .pi / 180, tilt = min(max(o.tilt, 0), 60)
        let reach = tilt > 0 ? 1.9 : 0.75, half = Double(b.width) / k * reach
        func scene(_ p2: Artist, _ cx: Double, _ cy: Double) {
            p2.p.saved { p2.p.c.translateBy(x: cx, y: cy); p2.p.c.rotate(by: a); p2.p.c.scaleBy(x: k, y: k); p2.p.c.translateBy(x: -c.x, y: -c.y); p2.map(WorldRect(c.x - half, c.y - half, 2 * half, 2 * half), across: Double(b.width) * 2 * reach * pixels) }
            func place(_ q: CGPoint) -> CGPoint { let x = (q.x - c.x) * k, y = (q.y - c.y) * k; return CGPoint(x: cx + x * cos(a) - y * sin(a), y: cy + x * sin(a) + y * cos(a)) }
            if o.showAll { p2.strokeRoute(r, place, width: 3.2 * o.pathWidth, path) } else { p2.strokeRoute(r, place, width: 3.2 * o.pathWidth, path, upTo: now) }
        }
        p.saved {
            p.c.addPath(outline(b)); p.c.clip(); p.c.setFillColor(shade.opacity(1.4).cg); p.c.fill(b)
            if tilt == 0 { scene(self, b.midX, b.midY) }
            else {      // draw flat and larger, then lean it back
                let side = Double(b.width) * 2 * reach, px = min(Int(side * pixels), 4096), z = Double(px) / side
                if px > 8, let f = GaugeRenderer.canvas(px, px) {
                    f.translateBy(x: 0, y: Double(px)); f.scaleBy(x: z, y: -z)
                    let q = Artist(g, e, t, Pen(f, font: p.font), CGSize(width: w, height: h), pixels: pixels); scene(q, side / 2, side / 2)
                    // Real perspective: a camera above and behind the rider.
                    let th = tilt * .pi / 180, D = Double(b.width) * 1.6
                    func project(_ x: Double, _ y: Double) -> CGPoint { let d = D - y * sin(th), m = D / max(d, D * 0.15); return CGPoint(x: b.midX + x * m, y: b.midY + Double(b.height) * 0.15 + y * cos(th) * m) }
                    let H = side / 2, corners = [project(-H, -H), project(H, -H), project(H, H * 0.55), project(-H, H * 0.55)]
                    let xs = corners.map(\.x), ys = corners.map(\.y), fr = CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
                    if let flat = f.makeImage(), let cut = flat.cropping(to: CGRect(x: 0, y: 0, width: px, height: Int(Double(px) * 0.775))), let fl = CIFilter(name: "CIPerspectiveTransform") {
                        fl.setValue(CIImage(cgImage: cut, options: [.colorSpace: NSNull()]), forKey: kCIInputImageKey)
                        for (n, v) in zip(["inputTopLeft", "inputTopRight", "inputBottomRight", "inputBottomLeft"], corners) { fl.setValue(CIVector(x: (v.x - fr.minX) * pixels, y: (fr.maxY - v.y) * pixels), forKey: n) }
                        let seen = b.intersection(fr), crop = CGRect(x: (seen.minX - fr.minX) * pixels, y: (fr.maxY - seen.maxY) * pixels, width: seen.width * pixels, height: seen.height * pixels)
                        if let out = fl.outputImage, let i = perspective.createCGImage(out, from: crop, format: .BGRA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) { p.image(i, seen) }
                    }
                }
            }
        }
        let my = tilt == 0 ? b.midY : b.midY + b.height * 0.15, facing = (s.data.series("bearing")?.value(at: now) ?? 0) + turn
        p.turned(facing, b.midX, my) { let z = o.markerSize; p.shape([(b.midX, my - 7 * z), (b.midX - 5.2 * z, my + 5.5 * z), (b.midX, my + 2.8 * z), (b.midX + 5.2 * z, my + 5.5 * z)], .white); p.shape([(b.midX, my - 5 * z), (b.midX - 3.6 * z, my + 3.9 * z), (b.midX, my + 1.9 * z), (b.midX + 3.6 * z, my + 3.9 * z)], main) }
        credit(b)
        p.c.setStrokeColor(text.opacity(0.75).cg); p.c.setLineWidth(1.6 * o.thickness); p.c.addPath(outline(b.insetBy(dx: 0.8, dy: 0.8))); p.c.strokePath()
        if o.label.show, o.trackUp || o.turn != 0 { let R = o.square ? 40.0 : 42, q = Pen.at(turn, R, 50, 50); p.circle(q.x, q.y, 5, RGBA(0, 0, 0, 0.6)); p.text("N", q.x, q.y, 6.5, up, weight: 0.5) }
    }

    func pathCompass() {
        p.circle(50, 50, 48, shade)
        let b = e.reading("bearing", g, at: t).value
        for d in stride(from: 0, to: 360, by: 15) { p.line(Pen.at(Double(d), 47, 50, 50), Pen.at(Double(d), d % 45 == 0 ? 42 : 44.5, 50, 50), 1, text.opacity(0.6)) }
        for (i, s) in ["N", "E", "S", "W"].enumerated() { let q = Pen.at(Double(i) * 90, 37, 50, 50); p.text(s, q.x, q.y, 8, i == 0 ? up : text, weight: 0.4) }
        if let b { p.shape([Pen.at(b, 48, 50, 50), Pen.at(b - 6, 41, 50, 50), Pen.at(b + 6, 41, 50, 50)], main) }
        gpsPath(CGRect(x: 24, y: 24, width: 52, height: 52))
    }

    func directions() {
        let c = 50.0; p.circle(c, c, 48, shade); p.ring(c, c, 46, 1.2, text.opacity(0.5))
        let ids = g.form == .headingBearing ? ["heading", "bearing"] : g.form == .windCMG ? ["wind direction", "cmg", "bearing"] : ["wind direction"], names = ["heading": "HDG", "bearing": "BRG", "wind direction": "WIND", "cmg": "CMG"]
        for d in stride(from: 0, to: 360, by: 10) { let k = d % 30 == 0; p.line(Pen.at(Double(d), 45, c, c), Pen.at(Double(d), k ? 40 : 42.5, c, c), k ? 1.2 : 0.7, text.opacity(k ? 0.9 : 0.5)) }
        for (i, s) in ["N", "E", "S", "W"].enumerated() { let q = Pen.at(Double(i) * 90, 34, c, c); p.text(s, q.x, q.y, 8, i == 0 ? up : text.opacity(0.9), weight: 0.4) }
        let tones = [main, path, down]
        for (i, id) in ids.enumerated() { guard let v = e.reading(id, g, at: t).value else { continue }
            if id == "wind direction" { p.shape([Pen.at(v, 26, c, c), Pen.at(v - 7, 44, c, c), Pen.at(v, 40, c, c), Pen.at(v + 7, 44, c, c)], tones[i]) }    // points the way the wind blows
            else { let half = i == ids.count - 1 ? 3.6 : 7.5; p.shape([Pen.at(v, 46, c, c), Pen.at(v - half, 35, c, c), Pen.at(v, 37.5, c, c), Pen.at(v + half, 35, c, c)], tones[i]) } }     // the last is narrower, so both show when they agree
        if g.form == .windCompass { let s = e.reading("wind speed", g, at: t); p.circle(c, c, 21, RGBA(hex: 0x0A0F17, 0.8)); number(s.text(s.value, o.decimals ?? 1), c, 48, 15, nil, fit: 32); label(s.unitText, c, 60, 7) }
        else { for (i, id) in ids.enumerated() { let y = 50 + (Double(i) - Double(ids.count - 1) / 2) * 11, s = e.reading(id, g, at: t); p.box(CGRect(x: 26, y: y - 5, width: 48, height: 10), 3, RGBA(hex: 0x0A0F17, 0.9)); p.text(names[id] ?? "", 28.5, y, 6, tones[i], .left, weight: 0.4); p.text(s.value == nil ? "--" : "\(Int(s.value!.rounded()) % 360)°", 72, y, 7.8 * o.text.size, text, .right, weight: 0.4) } }
    }

    // MARK: Time

    static func clockText(_ t: Double, _ places: Int = 2) -> String {
        let k = pow(10, Double(places)), v = Int((abs(t) * k).rounded(.down)), whole = v / Int(k), f = v % Int(k)
        let s = whole >= 3600 ? String(format: "%d:%02d:%02d", whole / 3600, whole / 60 % 60, whole % 60) : String(format: "%d:%02d", whole / 60, whole % 60)
        return (t < 0 ? "-" : "") + s + (places > 0 ? "." + String(format: "%0\(places)d", f) : "")
    }

    func lapTimer() {
        panel()
        guard let s = e.source(for: g, metric: "track") else { p.text("No GPS", w / 2, h / 2, 12, faint); return }
        let m = e.lapData(g, s).at(s.link.data(t))
        p.text(m.number == 0 ? "OUT LAP" : "LAP \(m.number)", 9, 11, 9.5, main, .left, weight: 0.4)
        if let d = m.difference { p.text(String(format: "%+.2f", d), w - 9, 11, 9.5, d < 0 ? down : up, .right, weight: 0.4) }
        number(m.current.map { Self.clockText($0) } ?? "--", w / 2, 31, 25, nil, fit: w - 16)
        p.text("Best", 9, 53, 8, faint, .left); p.text(m.best.map { Self.clockText($0) } ?? "--", 31, 53, 9.5, down, .left, weight: 0.4)
        p.text(m.last.map { Self.clockText($0) } ?? "--", w - 9, 53, 9.5, text, .right, weight: 0.4); p.text("Last", w - 52, 53, 8, faint, .right)
        for (i, x) in m.previous.enumerated().suffix(max(0, o.rows)).reversed().enumerated() { let y = 69 + Double(i) * 13; p.text("Lap \(x.offset + 1)", 9, y, 8.5, faint, .left); p.text(Self.clockText(x.element), w - 9, y, 9.5, x.element == m.best ? down : text, .right) }
    }

    func sectors() {
        panel()
        guard let s = e.source(for: g, metric: "track") else { p.text("No GPS", w / 2, h / 2, 12, faint); return }
        let m = e.lapData(g, s).at(s.link.data(t)), n = max(e.laps.sectors.count, 1)
        p.text(m.number == 0 ? "SECTORS" : "LAP \(m.number)", 9, 11, 9.5, main, .left, weight: 0.4); p.text(m.current.map { Self.clockText($0, 1) } ?? "--", w - 9, 11, 11, text, .right, weight: 0.4)
        if e.laps.sectors.isEmpty { p.text("Add sector lines in Laps", w / 2, h / 2 + 6, 9, faint, fit: w - 16); return }
        let row = min(20, 78 / Double(n))
        for i in 0..<min(n, 8) { let y = 30 + Double(i) * row, now = i < m.sectors.count ? m.sectors[i] - (i > 0 ? m.sectors[i - 1] : 0) : nil, best = i < m.bestSectors.count ? m.bestSectors[i] : nil
            p.text("S\(i + 1)", 9, y, row * 0.5, faint, .left); p.text(now.map { Self.clockText($0) } ?? "--", 78, y, row * 0.6, text, .right, weight: 0.4)
            if let now, let best { let d = now - best; p.text(String(format: "%+.2f", d), w - 9, y, row * 0.55, d <= 0 ? down : up, .right, weight: 0.4) } }
    }

    func corners() {
        panel()
        guard let s = e.source(for: g, metric: "speed") else { p.text("No speed", w / 2, h / 2, 12, faint); return }
        let win = e.window(g, s), all = e.once(["corners", s.id, win] as [AnyHashable]) { s.data.corners(within: win) }, u = e.look.unit(.speed, o.unit), now = s.link.data(t), done = all.enumerated().filter { $0.element.time <= now }
        p.text("CORNERS", 9, 11, 9, main, .left, weight: 0.4); p.text(u.symbol, w - 9, 11, 8, faint, .right)
        for (i, x) in done.suffix(max(1, o.rows)).reversed().enumerated() { let y = 28 + Double(i) * 14; p.text("T\(x.offset + 1)", 9, y, 9, faint, .left); p.text(String(format: "%.\(o.decimals ?? 0)f", u.from(x.element.speed, .speed)), w - 9, y, 11.5, i == 0 ? text : text.opacity(0.7), .right, weight: 0.4)
            if now - x.element.time < 1.5 { p.circle(w / 2, y, 2.5, main) } }
    }

    func run() {
        panel()
        let speed = g.form == .sprint, id = speed ? "speed" : "distance"
        guard let s = e.source(for: g, metric: id) else { p.text("No data", w / 2, h / 2, 12, faint); return }
        let u = e.look.unit(.speed, o.unit), goal = speed ? o.target / u.scale : o.target
        let all = e.once(["runs", s.id, id, goal] as [AnyHashable]) { speed ? s.data.sprints(to: goal) : s.data.distanceRuns(goal) }, now = s.link.data(t)
        let x = all.last { $0.start <= now }, done = x?.end.map { $0 <= now } ?? false
        label(speed ? "0 to \(Ticks.text(o.target)) \(u.symbol)" : abs(o.target - 402.336) < 0.01 ? "1/4 mile" : "\(Ticks.text(o.target)) m", w / 2, 11, 9.5, fit: w - 12)
        // A run that never finishes stops counting so it can't mislead.
        let v = x.flatMap { q -> Double? in done ? q.end! - q.start : q.end == nil ? nil : now - q.start }
        number(v.map { String(format: "%.\(o.decimals ?? 2)f s", $0) } ?? "--", w / 2, 33, 22, done ? down : text, fit: w - 14)
        if done, let a = x?.end, !speed, let z = s.data.series("speed")?.value(at: a) { p.text("at \(String(format: "%.0f", u.from(z, .speed))) \(u.symbol)", w / 2, 52, 9, faint) }
        else { let cur = e.reading("speed", g, at: t); p.text(cur.value.map { "\(Int($0.rounded())) \(cur.unitText)" } ?? "", w / 2, 52, 9, faint) }
    }

    func clock() {
        if o.backdrop { panel(7) }
        let align: Pen.Align = [.left, .center, .right][min(max(o.alignment, 0), 2)], x = [8, w / 2, w - 8][min(max(o.alignment, 0), 2)]
        if o.clock == .stopwatch || o.clock == .countdown {
            let a = g.data.start ?? e.range.lowerBound, b = g.data.end ?? e.range.upperBound, now = min(max(t, a), b)
            number(Self.clockText(o.clock == .stopwatch ? now - a : b - now, o.decimals ?? 1), x, h / 2, 20, nil, align, fit: w - 12); return
        }
        var d: Date?
        switch o.clockSource {
        case .custom: d = o.customDate.addingTimeInterval(t - e.range.lowerBound)
        case .videoFile: d = e.videoDate?.addingTimeInterval(t)
        case .data: if let s = e.sources.first(where: { (g.source == nil || g.source == $0.id) && $0.data.recording.startDate != nil }) { d = s.data.recording.startDate!.addingTimeInterval(s.link.data(t)) } else { d = e.videoDate?.addingTimeInterval(t) }
        }
        guard let d else { number("No clock", x, h / 2, 14, faint, align); return }
        func f(_ s: String) -> String { let q: DateFormatter = e.once("format" + s) { let q = DateFormatter(); q.timeZone = e.zone; q.dateFormat = s; return q }; return q.string(from: d) }
        if !o.clockFormat.isEmpty { number(f(o.clockFormat), x, h / 2, 17, nil, align, fit: w - 12) }
        else if o.clock == .dateAndTime { number(f("HH:mm:ss"), x, 17, 22, nil, align, fit: w - 12); label(f("d MMM yyyy"), x, 37, 11, align, fit: w - 12) }
        else { number(f(o.clock == .time ? "HH:mm:ss" : "d MMM yyyy"), x, h / 2, 19, nil, align, fit: w - 12) }
    }

    func timecode() {
        panel(4)
        let n = Int((t * e.fps).rounded()), k = max(Int(e.fps.rounded()), 1)
        // Drop-frame numbering keeps 29.97 and 59.94 in step with the real clock.
        let drop = abs(e.fps - Double(k)) > 0.001 && k % 30 == 0; var m = n
        if drop { let d = k / 15, ten = Int((e.fps * 600).rounded()), min1 = k * 60 - d; let a = n / ten, b = n % ten; m += d * 9 * a + (b > d ? d * ((b - d) / min1) : 0) }
        number(String(format: "%02d:%02d:%02d\(drop ? ";" : ":")%02d", m / k / 3600, m / k / 60 % 60, m / k % 60, m % k), w / 2, h / 2, 15, nil, fit: w - 8)
    }

    func coordinates() {
        if o.backdrop { panel(8) }
        let q = e.source(for: g, metric: "track").flatMap { $0.data.place(at: $0.link.data(t)) }, n = o.decimals ?? 5
        icon(16, h / 2, 17)
        let x = o.icon.show ? 30.0 : 8
        for (i, v) in [q.map { (abs($0.lat), $0.lat < 0 ? "S" : "N") }, q.map { (abs($0.lon), $0.lon < 0 ? "W" : "E") }].enumerated() {
            number(v.map { String(format: "%.\(n)f° %@", $0.0, $0.1) } ?? "--", x, i == 0 ? 14.5 : 30.5, 13, nil, .left, fit: w - x - 6) }
    }

    // MARK: Vehicle and body

    func dashboard() {
        panel(14)
        let v = e.reading("speed", g, at: t), q = e.reading("engine", g, at: t), z = e.reading("gear", g, at: t), n = 24
        let top = q.data == nil ? 8000 : q.high, f = q.data == nil ? 0 : min(max((q.value ?? 0) / top, 0), 1), red = o.warnAbove.map { $0 / top } ?? 0.85
        for i in 0..<n { let k = (Double(i) + 0.5) / Double(n), a = -49 + 98 * k, c = k > red ? up : k > red - 0.18 ? RGBA(hex: 0xFFD23F) : main; p.arc(w / 2, 104, 88, from: a - 1.6, to: a + 1.6, width: 9 * o.thickness, k <= f ? c : text.opacity(0.18)) }
        number(v.number, w / 2, 62, 36, nil, fit: 84); label(v.unitText, w / 2, 86, 9)
        p.text(z.data == nil ? "-" : z.value.map { Int($0) == 0 ? "N" : "\(Int($0))" } ?? "-", 23, 88, 26, main, weight: 0.5); p.text("GEAR", 23, 107, 6.5, faint)
        p.text(q.value.map { "\(Int(($0 / 10).rounded()) * 10)" } ?? "--", w - 25, 90, 14, f > red ? up : text, weight: 0.4, fit: 38); p.text("RPM", w - 25, 107, 6.5, faint)
        for (i, id) in ["throttle", "brake"].enumerated() { let x = e.reading(id, g, at: t); guard x.data != nil else { continue }; let b = CGRect(x: w / 2 - 25, y: 98 + Double(i) * 8, width: 50, height: 4.5); p.box(b, 2, track); p.box(CGRect(x: b.minX, y: b.minY, width: b.width * x.f, height: b.height), 2, i == 0 ? down : up) }
    }

    func pair(_ a: String, _ b: String, _ name: String) {
        let c = 50.0; p.circle(c, c, 48, shade)
        for (i, id) in [a, b].enumerated() {
            var x = e.reading(id, g, at: t); if x.data == nil { x.value = nil }
            let left = i == 0, from = left ? -160.0 : 160, to = left ? -20.0 : 20, k = x.unit
            p.arc(c, c, 41, from: from, to: to, width: 7 * o.thickness, track, round: true)
            if x.value != nil, x.f > 0.005 { p.arc(c, c, 41, from: from, to: from + (to - from) * x.f, width: 7 * o.thickness, left ? up.mix(main, 0.5) : path, round: true) }
            let y = left ? 40.0 : 64; p.text(x.number, c, y, 16 * o.text.size, text, weight: 0.4, fit: 44); p.text(k.symbol, c, y + 10.5, 6.5, left ? up.mix(main, 0.5) : path)
        }
        label(name, c, 22, 7.5, fit: 40)
    }

    func gears() {
        panel()
        let a = e.reading("front gear", g, at: t), b = e.reading("rear gear", g, at: t)
        for (i, x) in [a, b].enumerated() { let cx = 26 + Double(i) * 40, R = i == 0 ? 19.0 : 13, turn = (e.reading("distance", g, at: t).value ?? 0) * 900
            p.turned(turn.truncatingRemainder(dividingBy: 360), cx, 29) { p.ring(cx, 29, R, 2.4, i == 0 ? main : path); for k in 0..<16 { p.line(Pen.at(Double(k) * 22.5, R, cx, 29), Pen.at(Double(k) * 22.5, R + 3, cx, 29), 2.2, i == 0 ? main : path) } }
            p.text(x.value.map { "\(Int($0))" } ?? "--", cx, 29, 11, text, weight: 0.4); p.text(i == 0 ? "Front" : "Rear", cx, 57, 7, faint) }
        let q = a.value.flatMap { f in b.value.flatMap { $0 > 0 ? f / $0 : nil } }
        number(q.map { String(format: "%.\(o.decimals ?? 2)f", $0) } ?? "--", w - 23, 28, 14, nil, fit: 38); label("Ratio", w - 23, 57, 7)
    }

    func zones() {
        panel()
        let heart = g.form == .heartZones, v = r.value, names = heart ? ["Easy", "Fat burn", "Aerobic", "Threshold", "Maximum"] : ["Recovery", "Endurance", "Tempo", "Threshold", "VO2 max", "Anaerobic", "Sprint"]
        // Heart zones use the reserve between resting and maximum. Power zones are shares of threshold power.
        let rest = Double(e.rider.restingHeartRate), top = e.rider.topHeartRate, edges = heart ? [0.5, 0.6, 0.7, 0.8, 0.9, 1].map { rest + (top - rest) * $0 } : [0, 0.55, 0.75, 0.9, 1.05, 1.2, 1.5, 2].map { $0 * e.rider.thresholdPower }
        let tones = [0x8FA3B8, 0x4DA3FF, 0x35D07F, 0xFFD23F, 0xFF9F1C, 0xFF4D3D, 0xC04DFF].map { RGBA(hex: UInt32($0)) }, use = heart ? [tones[0], tones[1], tones[2], tones[4], tones[5]] : tones, n = edges.count - 1
        let z = v.flatMap { x in x < edges[0] ? nil : edges.dropFirst().firstIndex { x < $0 }.map { $0 - 1 } ?? n - 1 }, wide = (w - 20) / Double(n)
        for i in 0..<n { p.box(CGRect(x: 10 + Double(i) * wide + 0.7, y: 35, width: wide - 1.4, height: 9 * o.thickness), 2, use[i].opacity(z == i ? 1 : 0.3)); if o.ticks.show { p.text("\(Int(edges[i].rounded()))", 10 + Double(i) * wide, 53.5, 6.5, faint, i == 0 ? .left : .center) } }
        icon(18, 18, 15, z.map { use[$0] } ?? faint)
        if o.text.show { p.pair(r.number, r.unitText, 31, 17, 20 * o.text.size, text, .left, fit: 70) }
        label(z.map { "Z\($0 + 1) \(names[$0])" } ?? (v == nil ? "" : "Below zone 1"), w - 10, 17, 11, .right, fit: 80, z.map { use[$0] } ?? faint)
        if let v { let f: Double = z.map { (Double($0) + min((v - edges[$0]) / (edges[$0 + 1] - edges[$0]), 1)) / Double(n) } ?? 0, x = min(max(10 + (w - 20) * f, 13.5), w - 13.5); p.shape([(x, 35), (x - 3.5, 29.5), (x + 3.5, 29.5)], text) }
    }

    func gForce() {
        let c = 50.0, accel = g.metric.hasPrefix("accel"), a = e.reading(accel ? "accel x" : "gps accel lat", g, at: t), b = e.reading(accel ? "accel y" : "gps accel long", g, at: t), top = o.maximum ?? (a.unit.symbol == "g" ? 1.5 : 15)
        p.circle(c, c, 48, shade); let R = 42.0
        for i in 1...3 { let k = R * Double(i) / 3; p.ring(c, c, k, i == 3 ? 1.3 * o.thickness : 0.7, text.opacity(i == 3 ? 0.8 : 0.35)); if o.ticks.numbers { p.text(Ticks.text((top * Double(i) / 3 * 100).rounded() / 100), c + 1.5, c - k + 4, 5, faint, .left) } }
        p.line(c - R, c, c + R, c, 0.6, text.opacity(0.35)); p.line(c, c - R, c, c + R, 0.6, text.opacity(0.35))
        func at(_ x: Double, _ y: Double) -> CGPoint { let l = hypot(x, y) / top, k = l > 1 ? 1 / l : 1; return CGPoint(x: c + x / top * R * k, y: c - y / top * R * k) }
        if let s = a.series, let q = b.series {     // the last second as a fading tail
            for i in 0..<20 { let u = a.time - Double(i) * 0.05; if let x = s.value(at: u), let y = q.value(at: u) { let z = at(a.show(x), b.show(y)); p.circle(z.x, z.y, 2, path.opacity(0.4 * (1 - Double(i) / 20))) } } }
        if let x = a.value, let y = b.value { let z = at(x, y); p.circle(z.x, z.y, 4.6 * o.markerSize, .white); p.circle(z.x, z.y, 3.4 * o.markerSize, tone(hypot(x, y)))
            if o.text.show { p.box(CGRect(x: c - 17, y: 80, width: 34, height: 13), 4, RGBA(hex: 0x0A0F17, 0.75)); number(String(format: "%.\(o.decimals ?? 2)f %@", hypot(x, y), a.unit.symbol), c, 86.5, 8.5, nil, fit: 30) } }
        else { number("--", c, 86.5, 9) }
    }

    func orientation() {
        p.circle(50, 50, 48, shade)
        let pi = Double.pi / 180, a = (e.reading("roll", g, at: t).value ?? 0) * pi, b = (e.reading("pitch", g, at: t).value ?? 0) * pi, c = ((e.reading("heading", g, at: t).value ?? 0) + o.turn + 30) * pi
        func q(_ v: (Double, Double, Double)) -> (Double, Double, Double) {
            var (x, y, z) = v; (x, z) = (x * cos(a) + z * sin(a), -x * sin(a) + z * cos(a)); (y, z) = (y * cos(b) - z * sin(b), y * sin(b) + z * cos(b)); (x, y) = (x * cos(c) + y * sin(c), -x * sin(c) + y * cos(c))
            let k = 0.42; return (x, y * cos(k) - z * sin(k) * -1, z * cos(k) - y * sin(k))       // seen slightly from above
        }
        let X = 22.0, Y = 13.0, Z = 15.0, v = [(-X, -Y, -Z), (X, -Y, -Z), (X, Y, -Z), (-X, Y, -Z), (-X, -Y, Z), (X, -Y, Z), (X, Y, Z), (-X, Y, Z)].map(q)
        let faces: [([Int], RGBA)] = [([0, 1, 5, 4], main.mix(.black, 0.35)), ([2, 3, 7, 6], main), ([1, 2, 6, 5], main.mix(.black, 0.2)), ([3, 0, 4, 7], main.mix(.black, 0.2)), ([4, 5, 6, 7], main.mix(.white, 0.25)), ([0, 3, 2, 1], main.mix(.black, 0.5))]
        for (f, k) in faces.sorted(by: { $0.0.map { v[$0].1 }.reduce(0, +) > $1.0.map { v[$0].1 }.reduce(0, +) }) { let s = f.map { CGPoint(x: 50 + v[$0].0, y: 50 - v[$0].2) }; p.shape(s, k); p.poly(s + [s[0]], 0.8, RGBA(0, 0, 0, 0.5)) }
        let l = q((0, Y, 0)), m = q((0, Y + 13, 0)); if m.1 > l.1 - 40 { p.line(CGPoint(x: 50 + l.0, y: 50 - l.2), CGPoint(x: 50 + m.0, y: 50 - m.2), 5, text, round: true) }
        if o.text.show { p.text("R \(Int((a / pi).rounded()))°  P \(Int((b / pi).rounded()))°", 50, 86, 7.5 * o.text.size, text, fit: 60) }
    }

    func thumbsticks() {
        panel()
        for (i, ids) in [("stick rudder", "stick throttle"), ("stick aileron", "stick elevator")].enumerated() {
            let cx = 38 + Double(i) * 74, cy = 34.0, R = 26.0, x = stick(ids.0), y = stick(ids.1)
            p.box(CGRect(x: cx - R, y: cy - R, width: 2 * R, height: 2 * R), 8, track.opacity(0.6)); p.line(cx - R, cy, cx + R, cy, 0.6, text.opacity(0.35)); p.line(cx, cy - R, cx, cy + R, 0.6, text.opacity(0.35))
            if let x, let y { p.line(cx, cy, cx + x * (R - 6), cy - y * (R - 6), 2, main.opacity(0.6), round: true); p.circle(cx + x * (R - 6), cy - y * (R - 6), 5.5 * o.markerSize, main) }
            p.text(i == 0 ? "Throttle and yaw" : "Pitch and roll", cx, 67, 6.5, faint)
        }
    }
    /// Sticks are logged as -1 to 1, -100 to 100 or 1000 to 2000. Work out which from the data.
    private func stick(_ id: String) -> Double? {
        let x = e.reading(id, g, at: t); guard let v = x.value, let s = x.series else { return nil }
        let r = e.once(["stick", x.data?.id, id] as [AnyHashable]) { s.extent() ?? -1...1 }
        return r.upperBound > 900 ? (v - 1500) / 500 : max(abs(r.lowerBound), r.upperBound) > 1.5 ? (r.upperBound > 101 ? v / max(abs(r.lowerBound), r.upperBound) : v / 100) : v
    }

    // MARK: Flight instruments

    private var ink: RGBA { RGBA(hex: 0xF5F5F0) }
    private func bezel() { p.circle(50, 50, 49, RGBA(hex: 0x2A2F37)); p.circle(50, 50, 46, RGBA(hex: 0x0B0D11)) }

    func attitude() {
        let roll = e.reading("roll", g, at: t).value, pitch = e.reading("pitch", g, at: t).value, k = 1.15
        if o.square { p.box(CGRect(x: 1, y: 1, width: 98, height: 98), 8, RGBA(hex: 0x2A2F37)) } else { p.circle(50, 50, 49, RGBA(hex: 0x2A2F37)) }
        p.saved {
            p.c.addPath(o.square ? CGPath(roundedRect: CGRect(x: 4, y: 4, width: 92, height: 92), cornerWidth: 6, cornerHeight: 6, transform: nil) : CGPath(ellipseIn: CGRect(x: 4, y: 4, width: 92, height: 92), transform: nil)); p.c.clip()
            p.turned(-(roll ?? 0), 50, 50) {
                let y = 50 + (pitch ?? 0) * k; p.c.setFillColor(RGBA(hex: 0x2F7FD1).cg); p.c.fill(CGRect(x: -60, y: -300, width: 220, height: 300 + y)); p.c.setFillColor(RGBA(hex: 0x7A5230).cg); p.c.fill(CGRect(x: -60, y: y, width: 220, height: 400)); p.line(-60, y, 160, y, 1.2, .white)
                p.clip(CGRect(x: 10, y: 18, width: 80, height: 64), 0) { for d in stride(from: -90, through: 90, by: 5) where d != 0 { let q = y - Double(d) * k; guard abs(q - 50) < 31 else { continue }; let l = d % 10 == 0 ? 13.0 : 6; p.line(50 - l, q, 50 + l, q, 0.9, .white); if d % 10 == 0 { p.text("\(abs(d))", 50 - l - 5, q, 5.5, .white); p.text("\(abs(d))", 50 + l + 5, q, 5.5, .white) } } }
                for d in [-60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60] { p.line(Pen.at(Double(d), 45, 50, 50), Pen.at(Double(d), d % 30 == 0 ? 39 : 41.5, 50, 50), 1.1, .white) }
            }
        }
        p.shape([(50, 13), (47, 18), (53, 18)], main); p.line(9, 50, 25, 50, 2.6, main); p.line(23.7, 50, 23.7, 54, 2.6, main); p.line(75, 50, 91, 50, 2.6, main); p.line(76.3, 50, 76.3, 54, 2.6, main); p.circle(50, 50, 1.9, main)
        if roll == nil && pitch == nil { p.box(CGRect(x: 25, y: 60, width: 50, height: 13), 3, RGBA(0, 0, 0, 0.7)); p.text("No attitude data", 50, 66.5, 6, up, fit: 46) }
    }

    /// Only lines, so the view stays clear: horizon, pitch ladder and bank scale.
    func horizon() {
        let roll = e.reading("roll", g, at: t).value, pitch = e.reading("pitch", g, at: t).value, k = 1.7, thick = o.thickness
        p.saved {
            p.c.addEllipse(in: CGRect(x: 6, y: 6, width: 88, height: 88)); p.c.clip()
            p.turned(-(roll ?? 0), 50, 50) {
                let y = 50 + (pitch ?? 0) * k
                p.line(-60, y, 38, y, 1.1 * thick, text); p.line(62, y, 160, y, 1.1 * thick, text)
                if o.ticks.show { for d in stride(from: -90, through: 90, by: 10) where d != 0 {
                    let q = y - Double(d) * k, tip = d > 0 ? 3.0 : -3; guard abs(q - 50) < 30 else { continue }
                    for side in [-1.0, 1] {
                        if d > 0 { p.line(50 + side * 12, q, 50 + side * 27, q, 0.9 * thick, text) } else { for i in 0..<3 { p.line(50 + side * (12 + Double(i) * 5.4), q, 50 + side * (16 + Double(i) * 5.4), q, 0.9 * thick, text) } }      // dashed below the horizon
                        p.line(50 + side * 27, q, 50 + side * 27, q + tip, 0.9 * thick, text)
                        let clear = min(max((41 - hypot(32, q - 50)) / 3, 0), 1)     // fade before the edge cuts a number
                        if o.ticks.numbers, clear > 0 { p.text("\(abs(d))", 50 + side * 32, q, 5, text.opacity(clear)) }
                    }
                } }
            }
        }
        if o.ticks.show { for d in [-60, -45, -30, -20, -10, 0, 10, 20, 30, 45, 60] { let a = Double(d); p.line(Pen.at(a, 44, 50, 50), Pen.at(a, d % 30 == 0 ? 48.5 : 46.5, 50, 50), 0.9 * thick, text) } }
        let a = min(max(-(roll ?? 0), -62), 62); p.turned(a, 50, 50) { p.shape([(50, 7), (47.6, 11.5), (52.4, 11.5)], main) }
        p.ring(50, 50, 3, 1.2 * thick, main); p.line(38, 50, 47, 50, 1.2 * thick, main); p.line(53, 50, 62, 50, 1.2 * thick, main); p.line(50, 47, 50, 43, 1.2 * thick, main)
        if roll == nil && pitch == nil { p.text("No attitude data", 50, 66, 6, up, fit: 60) }
    }

    func headingIndicator() {
        bezel(); let v = e.reading("heading", g, at: t).value ?? e.reading("bearing", g, at: t).value, a = v ?? 0
        for d in stride(from: 0, to: 360, by: 5) { let q = Double(d) - a, big = d % 10 == 0; p.line(Pen.at(q, 44, 50, 50), Pen.at(q, big ? 38 : 41, 50, 50), big ? 1.1 : 0.7, ink)
            if d % 30 == 0 { let z = Pen.at(q, 32, 50, 50), s = d % 90 == 0 ? ["N", "E", "S", "W"][d / 90] : "\(d / 10)"; p.turned(q, z.x, z.y) { p.text(s, z.x, z.y, 8.5, ink, weight: 0.4) } } }
        p.shape([(50, 3), (46.5, 10), (53.5, 10)], main)
        p.line(50, 30, 50, 58, 3, main, round: true); p.line(37, 43, 63, 43, 3, main, round: true); p.line(45, 57, 55, 57, 2.4, main, round: true)      // aircraft seen from above
        if o.text.show { p.text(v.map { String(format: "%03d°", Int($0.rounded()) % 360) } ?? "--", 50, 67.5, 7.5, ink) }
    }

    func turnCoordinator() {
        bezel(); let v = e.reading("turn rate", g, at: t), std = Double.pi / 60, rate = v.series?.smoothed(at: v.time, each: 4), bank = min(max((rate ?? 0) / std, -2), 2) * 20
        for a in [-90.0, -70, 70, 90] { p.line(Pen.at(a, 44, 50, 46), Pen.at(a, 38, 50, 46), 2, ink) }; p.text("L", 12, 60, 7, ink); p.text("R", 88, 60, 7, ink)
        p.turned(bank, 50, 46) { p.line(16, 46, 84, 46, 3, ink, round: true); p.circle(50, 46, 5, ink); p.line(50, 46, 50, 36, 2.4, ink, round: true); p.line(41, 40, 59, 40, 2, ink, round: true) }
        p.text("2 MIN", 50, 88, 5.5, ink.opacity(0.8))
        // Ball: the sensor's sideways force when there is one, otherwise centred.
        p.arc(50, 34, 38, from: 148, to: 212, width: 9, RGBA(hex: 0xE9E3C8)); let s = e.reading("slip", g, at: t), x = min(max((s.value ?? 0) / 0.3, -1), 1), q = Pen.at(180 - x * 26, 38, 50, 34); p.circle(q.x, q.y, 4.2, .black)
        for d in [173.5, 186.5] { p.line(Pen.at(d, 33, 50, 34), Pen.at(d, 43, 50, 34), 0.9, .black) }
        if rate == nil { p.text("No data", 50, 62, 6.5, up) }
    }

    func verticalSpeed() {
        bezel(); let v = e.reading("vertical speed", g, at: t), u = v.unit.symbol, top = o.maximum ?? (u == "ft/min" ? 2000 : u == "m/s" ? 10 : u == "m/min" ? 600 : 40)
        func a(_ x: Double) -> Double { 270 + min(max(x / top, -1), 1) * 170 }
        for i in -10...10 { let f = Double(i) / 10, big = i % 5 == 0; p.line(Pen.at(a(top * f), 44, 50, 50), Pen.at(a(top * f), big ? 37 : 41, 50, 50), big ? 1.6 : 0.8, ink); if big { let q = abs(i) == 10 ? CGPoint(x: 80, y: 50) : Pen.at(a(top * f), 30, 50, 50); if i == -10 { continue }; p.text(Ticks.text(abs(top * f) / (u == "ft/min" ? 1000 : 1)), q.x, q.y, 7.5, ink, weight: 0.4) } }
        p.text("UP", 26, 38, 5, ink.opacity(0.8)); p.text("DOWN", 28, 62, 5, ink.opacity(0.8)); label(u == "ft/min" ? "x1000 ft/min" : u, 62, 62, 5.5)
        if o.text.show { p.text(v.number, 62, 38, 8, ink) }
        if let x = v.value { p.needle(50, 50, a(x), tip: 40, tail: 9, half: 2, main) }; p.circle(50, 50, 4, RGBA(hex: 0x3A414C))
    }

    func altimeter() {
        bezel(); let id = e.source(for: g, metric: "baro alt") != nil && g.metric != "alt" ? "baro alt" : "alt", v = e.reading(id, g, at: t), x = v.value
        for i in 0..<50 { let q = Double(i) * 7.2, big = i % 5 == 0; p.line(Pen.at(q, 44, 50, 50), Pen.at(q, big ? 38 : 41, 50, 50), big ? 1.5 : 0.7, ink); if big { let z = Pen.at(q, 32, 50, 50); p.text("\(i / 5)", z.x, z.y, 9, ink, weight: 0.4) } }
        if let b = e.source(for: g, metric: "barometer setting").flatMap({ $0.data.series("barometer setting")?.value(at: $0.link.data(t)) }) { p.text(String(format: "%.2f", b), 70, 50, 5.5, ink) }
        if let x { p.needle(50, 50, x / 10_000 * 360 , tip: 24, tail: 6, half: 3, ink.opacity(0.85)); p.needle(50, 50, x.truncatingRemainder(dividingBy: 1000) / 1000 * 360, tip: 41, tail: 9, half: 1.8, main) }
        p.circle(50, 50, 4, RGBA(hex: 0x3A414C))
        // Over the needles, so the number can always be read.
        p.box(CGRect(x: 33, y: 56, width: 34, height: 18), 2, RGBA(hex: 0x20252D, 0.94)); p.text(v.number, 50, 61.5, 8, ink, weight: 0.4, fit: 30); label("ALT \(v.unit.symbol)", 50, 70, 4.8)
    }

    func airspeed() {
        bezel(); let id: String = ["ias", "tas", "speed"].first { e.source(for: g, metric: $0) != nil } ?? "ias", v = e.reading(id, g, at: t), top = o.maximum ?? max(v.high, 40)
        func a(_ x: Double) -> Double { 20 + 320 * min(max(x / top, 0), 1) }
        p.arc(50, 50, 42.5, from: a(top * 0.3), to: a(top * 0.75), width: 3, RGBA(hex: 0x35B558)); p.arc(50, 50, 42.5, from: a(top * 0.75), to: a(top * 0.93), width: 3, RGBA(hex: 0xF2C230)); p.arc(50, 50, 39.5, from: a(top * 0.2), to: a(top * 0.5), width: 2.4, .white)
        let s = Ticks.step(top, 8); for i in 0...Int(top / s + 1e-6) { let x = Double(i) * s; p.line(Pen.at(a(x), 44, 50, 50), Pen.at(a(x), 37, 50, 50), 1.4, ink); let q = Pen.at(a(x), 30, 50, 50); p.text(Ticks.text(x), q.x, q.y, 6.8, ink, weight: 0.4) }
        p.line(Pen.at(a(top * 0.93), 45, 50, 50), Pen.at(a(top * 0.93), 36, 50, 50), 2, RGBA(hex: 0xE8412F))
        label(id == "speed" ? "GROUND" : "AIRSPEED", 50, 38, 5); p.text(v.unit.symbol, 50, 60.5, 6, ink.opacity(0.85)); if o.text.show { p.text(v.number, 50, 69, 8.5, ink, weight: 0.4) }
        if let x = v.value { p.needle(50, 50, a(x), tip: 40, tail: 10, half: 2, main) }; p.circle(50, 50, 4, RGBA(hex: 0x3A414C))
    }

    // MARK: Text and media

    func words() {
        let s = GaugeRenderer.words(g, e, t).components(separatedBy: "\n"), k = 28 * o.text.size, x = [8, w / 2, w - 8][min(max(o.alignment, 0), 2)]
        if o.backdrop, g.colors.shade != nil { panel(6) }
        for (i, l) in s.enumerated() { p.text(l, x, 4 + k * (Double(i) + 0.5), 22 * o.text.size, text, [.left, .center, .right][min(max(o.alignment, 0), 2)], weight: 0.4) }
    }
    func video() {
        let b = CGRect(x: 0, y: 0, width: w, height: h)
        guard let i = e.media?.frame(o.content, at: t - o.mediaOffset) else { placeholder("video"); return }
        p.saved {
            p.c.addPath(o.square || o.roundCaps == false ? CGPath(rect: b, transform: nil) : CGPath(roundedRect: b, cornerWidth: 5, cornerHeight: 5, transform: nil)); p.c.clip()
            let k = max(b.width / Double(i.width), b.height / Double(i.height)), s = CGSize(width: Double(i.width) * k, height: Double(i.height) * k); p.image(i, CGRect(x: b.midX - s.width / 2, y: b.midY - s.height / 2, width: s.width, height: s.height)) }
        if o.thickness > 0 { p.frame(b.insetBy(dx: 0.6, dy: 0.6), 5, 1.2 * o.thickness, text) }
    }
}
