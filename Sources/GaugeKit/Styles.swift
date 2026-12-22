import CoreGraphics
import Foundation
import TelemetryKit

/// The styles any single measurement can be shown in.
extension Artist {
    static let a0 = -135.0, a1 = 135.0
    func angle(_ v: Double) -> Double { Self.a0 + (Self.a1 - Self.a0) * r.fraction(v) }
    /// Where a bar begins: zero when the scale spans it.
    var zero: Double { min(max(0, r.low), r.high) }

    func value() {
        switch g.style {
        case .mini: mini()
        case .vsTime: versusTime()
        case .scope: scope()
        case .circular: circular()
        case .completion: completion()
        case .gradient: gradientBar()
        case .positiveNegative: positiveNegative()
        case .valueInRange: valueInRange()
        case .compass: compass()
        case .protractor: protractor()
        case .tilt: tilt()
        case .digital: digital()
        case .onOff: onOff()
        case .tape: tape()
        case .ticksDial: ticksDial()
        case .glowingDial: glowingDial()
        case .needleDial: needleDial()
        case .arcDial: arcDial()
        case .radialDial: radialDial()
        case .stats: stats()
        case .design: hardware()
        case .image: moving()
        case .vsDistance: versusDistance()
        case .color: colorBlock()
        }
    }

    func dialTicks(_ cx: Double, _ cy: Double, outer: Double, parts: Int, minor: Int, numbers: Double, size: Double) {
        guard o.ticks.show else { return }
        let steps = majors(parts), long = 6.5 * o.ticks.length, thick = 1.5 * o.ticks.thickness
        for (i, v) in steps.enumerated() {
            let a = angle(v), c = o.ticks.fill && v <= (r.value ?? -.infinity) ? tone(v) : text.opacity(0.85)
            p.line(Pen.at(a, outer, cx, cy), Pen.at(a, outer - long, cx, cy), thick, c)
            if i + 1 < steps.count { for m in 1..<max(minor, 2) {
                let x = v + (steps[i + 1] - v) * Double(m) / Double(minor), b = angle(x)
                p.line(Pen.at(b, outer, cx, cy), Pen.at(b, outer - long * 0.55, cx, cy), thick * 0.6, o.ticks.fill && x <= (r.value ?? -.infinity) ? tone(x) : text.opacity(0.5))
            } }
        }
        dialNumbers(steps, cx, cy, inside: outer - max(long, 0) - 1.6, size: size) { _ in text.opacity(0.9) }
    }
    func majors(_ parts: Int) -> [Double] {
        guard r.metric.quantity == .pace, o.ticks.count == 0 else { return Ticks.major(r.low, r.high, o.ticks, parts, degrees: r.unit.symbol == "°") }
        let want = (r.high - r.low) / Double(parts), s = [5.0, 10, 15, 30, 60, 120, 300, 600].first { $0 >= want } ?? 1200     // whole parts of a minute
        return stride(from: (r.low / s - 1e-6).rounded(.up) * s, through: r.high + 1e-6, by: s).map { $0 }
    }
    /// A number on a scale. Paces are written as minutes and seconds.
    func tick(_ v: Double) -> String { r.metric.quantity == .pace ? r.text(v) : Ticks.text(v) }
    /// The widest text that fits at this height, centred, without touching the numbers around the dial.
    func room(_ y: Double, _ size: Double, _ most: Double) -> Double {
        taken.filter { abs($0.midY - y) < $0.height / 2 + size * 0.4 + 0.4 }.reduce(most) { min($0, 2 * (max($1.minX - w / 2, w / 2 - $1.maxX, 0) - 1.2)) }
    }
    /// Big scales count in thousands, like a rev counter.
    var thousands: Bool { r.metric.quantity != .pace && max(abs(r.low), abs(r.high)) >= 2000 }
    /// Puts each number just inside the ticks however wide it is, and leaves some out if they would touch.
    func dialNumbers(_ steps: [Double], _ cx: Double, _ cy: Double, inside: Double, size: Double, weight: Double = 0.3, _ color: (Double) -> RGBA) {
        guard o.ticks.numbers, o.ticks.show, !steps.isEmpty else { return }
        let all = steps.map { v -> (v: Double, s: String, box: CGRect) in
            let s = thousands ? Ticks.text(v / 1000) : tick(v), a = angle(v), wide = p.width(s, size, weight), tall = size * 0.72, k = a * .pi / 180
            let q = Pen.at(a, inside - abs(sin(k)) * wide / 2 - abs(cos(k)) * tall / 2, cx, cy)
            return (v, s, CGRect(x: q.x - wide / 2, y: q.y - tall / 2, width: wide, height: tall))
        }
        let every = [1, 2, 4, 8].first { n in let some = stride(from: 0, to: all.count, by: n).map { all[$0].box.insetBy(dx: -0.8, dy: -0.5) }; return !zip(some, some.dropFirst()).contains { $0.intersects($1) } } ?? 16
        for (i, q) in all.enumerated() where i % every == 0 { taken.append(q.box); p.text(q.s, q.box.midX, q.box.midY, size, color(q.v), weight: weight) }
        if thousands { p.text("x1000", cx, cy - 14, size * 0.8, faint) }
    }
    /// The unit as written after a number.
    var tail: String { unit.isEmpty ? "" : ["°", "%"].contains(unit) ? unit : " " + unit }

    func mini() {
        if o.backdrop { panel(10) }
        let left = o.icon.show ? 42.0 : 8.0
        icon(22, h / 2, 25)
        p.saved { if o.text.show { p.pair(r.number, unit == "°" ? "" : (o.label.show ? unit : ""), left + o.text.x, 17 + o.text.y, 22 * o.text.size, text, .left, fit: (w - left - 9) * max(1, o.text.size)) } }
        let e2 = r.series.flatMap { s in e.once(["mini", r.data?.id, r.metric.id, r.window] as [AnyHashable]) { s.extent(r.window) } }
        let low = r.metric.quantity == .pace, peak = (low ? e2?.lowerBound : e2?.upperBound).map { "\(low ? "Best" : "Max") \(r.text(r.show($0)))" }
        label(r.metric.cumulative || [Quantity.none, .shutter, .kelvin, .fNumber, .focal].contains(r.metric.quantity) || r.data == nil || peak == nil ? r.metric.title : peak!, left, 35, 9, .left, fit: w - left - 9)
    }

    // MARK: Graphs

    func area(_ pts: [CGPoint], base: Double, _ line: RGBA, _ width: Double) {
        guard pts.count > 1 else { return }
        p.saved {
            p.c.addLines(between: [CGPoint(x: pts[0].x, y: base)] + pts + [CGPoint(x: pts.last!.x, y: base)]); p.c.clip()
            let top = min(pts.map(\.y).min()!, base), bottom = max(pts.map(\.y).max()!, base)
            p.gradient(top < base ? [line.opacity(0.55), line.opacity(0.12)] : [line.opacity(0.12), line.opacity(0.5)], from: CGPoint(x: 0, y: top), to: CGPoint(x: 0, y: bottom))
        }
        p.poly(pts, width, line)
    }
    /// Splits where data is missing, so gaps look like gaps.
    func runs(_ pts: [(x: Double, y: Double?)]) -> [[CGPoint]] {
        var out: [[CGPoint]] = [[]]
        for q in pts { if let y = q.y { out[out.count - 1].append(CGPoint(x: q.x, y: y)) } else if !out.last!.isEmpty { out.append([]) } }
        return out.filter { $0.count > 1 }
    }

    func versusTime() {
        panel()
        let x0 = 8.0, x1 = o.ticks.show && o.ticks.numbers ? w - 30 : w - 8, y0 = 22.0, y1 = h - 9, all = e.graph(r)
        guard let first = all.first?.t, let last = all.last?.t, last > first else { p.text("No data", w / 2, h / 2, 11, faint); return }
        let good = all.compactMap(\.v), lo = o.minimum ?? good.min() ?? 0, hi = o.maximum ?? good.max() ?? 1, span = max(hi - lo, 1e-9)
        func x(_ t: Double) -> Double { x0 + (x1 - x0) * min(max((t - first) / (last - first), 0), 1) }
        func y(_ v: Double) -> Double { y1 - (y1 - y0) * min(max((v - lo) / span, 0), 1) }
        for s in runs(all.map { (x($0.t), $0.v.map(y)) }) { area(s, base: y1, path, 1.4 * o.pathWidth) }
        if o.ticks.show {
            for v in [lo, hi] { p.c.setLineDash(phase: 0, lengths: [3, 3]); p.line(x0, y(v), x1, y(v), 0.7, text.opacity(0.4)); p.c.setLineDash(phase: 0, lengths: []) }
            if o.ticks.numbers { p.text(r.text(hi), x1 + 4, y0 + 1, 7.5, faint, .left, fit: 24); p.text(r.text(lo), x1 + 4, y1 - 2, 7.5, faint, .left, fit: 24) }
        }
        icon(14, 10.5, 11)
        label("\(r.metric.title)\(unit.isEmpty ? "" : " (\(unit))")", o.icon.show ? 23 : 8, 10.5, 8.5, .left, fit: w * 0.62)
        if let v = r.value, r.time >= first, r.time <= last {
            let q = CGPoint(x: x(r.time), y: y(v)); p.line(q.x, y0, q.x, y1, 0.8, text.opacity(0.5))
            p.circle(q.x, q.y, 3.4 * o.markerSize, .white); p.circle(q.x, q.y, 2.3 * o.markerSize, tone())
            number(r.number, w - 8, 10.5, 13, nil, .right, fit: 60)
        }
    }

    func versusDistance() {
        panel()
        guard let s = r.data, let d = s.data.series("distance") else { p.text("No data", w / 2, h / 2, 11, faint); return }
        let all = e.graph(r), base = d.value(at: all.first?.t ?? 0) ?? 0, du = e.look.unit(.distance, "")
        let pts = all.map { (d: d.value(at: $0.t).map { du.from($0 - base, .distance) }, v: $0.v) }, end = pts.compactMap(\.d).max() ?? 0
        guard end > 0 else { p.text("No data", w / 2, h / 2, 11, faint); return }
        let good = pts.compactMap(\.v), pad = max(((good.max() ?? 1) - (good.min() ?? 0)) * 0.1, 0.5), lo = o.minimum ?? (good.min() ?? 0) - pad, hi = o.maximum ?? (good.max() ?? 1) + pad
        let x0 = 26.0, x1 = w - 8, y0 = 18.0, y1 = h - 16
        func x(_ v: Double) -> Double { x0 + (x1 - x0) * min(max(v / end, 0), 1) }
        func y(_ v: Double) -> Double { y1 - (y1 - y0) * min(max((v - lo) / (hi - lo), 0), 1) }
        if o.ticks.show {
            for v in Ticks.major(lo, hi, o.ticks, 4) { p.line(x0, y(v), x1, y(v), 0.5 * o.ticks.thickness, text.opacity(0.25)); if o.ticks.numbers { p.text(tick(v), x0 - 3, y(v), 7.5, faint, .right, fit: 21) } }
            for v in Ticks.major(0, end, TickOptions(), 5) { p.line(x(v), y0, x(v), y1, 0.5 * o.ticks.thickness, text.opacity(0.25)); if o.ticks.numbers { p.text(Ticks.text(v) + (v == 0 ? " " + du.symbol : ""), x(v), h - 8, 7.5, faint) } }
        }
        for s in runs(pts.map { ($0.d.map(x) ?? 0, $0.d == nil ? nil : $0.v.map(y)) }) { area(s, base: y1, path, 1.4 * o.pathWidth) }
        label("\(r.metric.title)\(unit.isEmpty ? "" : " (\(unit))")", x0, 9.5, 8.5, .left, fit: w * 0.6)
        if let v = r.value, let here = d.value(at: r.time).map({ du.from($0 - base, .distance) }), here >= 0, here <= end {
            p.line(x(here), y0, x(here), y1, 1.2, tone()); p.circle(x(here), y(v), 3 * o.markerSize, .white); p.circle(x(here), y(v), 2 * o.markerSize, tone())
            number(r.number, x1, 9.5, 12, nil, .right)
        }
    }

    func scope() {
        panel()
        let x0 = 8.0, x1 = w - 41, y0 = 8.0, y1 = h - 15, span = max(o.seconds, 0.5)
        func y(_ v: Double) -> Double { y1 - (y1 - y0) * r.fraction(v) }
        let base = y(zero)
        if let s = r.series, let d = r.data {
            let a = d.link.data(t - span), b = r.time, i = s.indices(min(a, b)...max(a, b)), n = max(1, i.count / 300)
            var pts: [(x: Double, y: Double?)] = stride(from: i.lowerBound, to: i.upperBound, by: n).map { k in (x1 - (x1 - x0) * (b - s.times[k]) / (b - a), s.values[k].isFinite ? y(r.show(s.values[k])) : nil) }
            if let v = r.value { pts.append((x1, y(v))) }
            for q in runs(pts) { area(q, base: base, path, 1.4 * o.pathWidth) }
        }
        p.line(x0, base, x1, base, 0.7, text.opacity(0.5))
        if o.ticks.show {
            for k in 0...3 { let f = Double(k) / 3, x = x0 + (x1 - x0) * f, s = span * (1 - f)
                p.line(x, y1, x, y1 + 3, 0.8, text.opacity(0.6))
                if o.ticks.numbers { p.text(String(format: s == 0 ? "00:00" : "-%02d:%02d", Int(s.rounded()) / 60, Int(s.rounded()) % 60), x, h - 6, 6.5, faint, k == 0 ? .left : .center) } }
            if o.ticks.numbers { p.text(tick(r.high), x0 + 2, y0 + 3, 6.5, faint, .left); if r.low < 0 { p.text(tick(r.low), x0 + 2, y1 - 5, 6.5, faint, .left) } }
        }
        if let v = r.value { p.circle(x1, y(v), 2.6 * o.markerSize, tone()) }
        number(r.number, w - 20, h / 2 - 8, 14, nil, fit: 29); label(unit, w - 20, h / 2 + 6, 7.5, fit: 29)
    }

    // MARK: Bars

    func completion() {
        panel(8)
        let c = tone(), n = 4
        if o.horizontal {
            let y = o.label.show || o.text.show ? 21.0 : 12.0, b = CGRect(x: 10, y: y, width: w - 20, height: 9 * o.thickness), q = b.width * r.f
            label(r.metric.title, 10, 10.5, 8.5, .left, fit: w * 0.6); number(r.number + tail, w - 10, 10.5, 11, nil, .right, fit: w * 0.4)
            p.box(b, o.roundCaps ? 5 : 1, track); if q > 0 { p.clip(b, o.roundCaps ? 5 : 1) { p.c.setFillColor(c.cg); p.c.fill(CGRect(x: b.minX, y: b.minY, width: q, height: b.height)) } }
            if o.ticks.show { for i in 0...n { let f = Double(i) / Double(n), x = b.minX + b.width * f
                p.line(x, b.maxY + 1.5, x, b.maxY + 1.5 + 3 * o.ticks.length, 0.9 * o.ticks.thickness, o.ticks.fill && f <= r.f ? c : text.opacity(0.6))
                if o.ticks.numbers { p.text(tickText(f), x, b.maxY + 10, 6.5, faint, i == 0 ? .left : i == n ? .right : .center) } } }
        } else {
            let b = CGRect(x: 12, y: 12, width: 14 * o.thickness, height: h - 44), q = b.height * r.f
            p.box(b, o.roundCaps ? 6 : 1, track); if q > 0 { p.clip(b, o.roundCaps ? 6 : 1) { p.c.setFillColor(c.cg); p.c.fill(CGRect(x: b.minX, y: b.maxY - q, width: b.width, height: q)) } }
            if o.ticks.show { for i in 0...n { let f = Double(i) / Double(n), y = b.maxY - b.height * f
                p.line(b.maxX + 2, y, b.maxX + 2 + 3.5 * o.ticks.length, y, 0.9 * o.ticks.thickness, o.ticks.fill && f <= r.f ? c : text.opacity(0.6))
                if o.ticks.numbers { p.text(tickText(f), b.maxX + 7.5, y, 7, faint, .left, fit: 20) } } }
            number(r.number, w / 2, h - 21, 13, nil, fit: w - 8); label(unit == "%" ? r.metric.title : unit, w / 2, h - 8.5, 7.5, fit: w - 6)
        }
    }
    /// Percentages for things measured in percent, otherwise real values.
    private func tickText(_ f: Double) -> String { let v = r.low + (r.high - r.low) * f; return r.unit.symbol == "%" ? "\(Int(v.rounded()))%" : tick((v * 100).rounded() / 100) }

    func gradientBar() {
        panel(8)
        let steps = majors(o.horizontal ? 5 : 6)
        if o.horizontal {
            let b = CGRect(x: 10, y: 21, width: w - 20, height: 8 * o.thickness)
            label(r.metric.title, 10, 10.5, 8.5, .left, fit: w * 0.6); number(r.number + tail, w - 10, 10.5, 11, nil, .right, fit: w * 0.4)
            p.clip(b, o.roundCaps ? 4 : 0) { p.gradient([down, up], from: CGPoint(x: b.minX, y: 0), to: CGPoint(x: b.maxX, y: 0)) }
            if o.ticks.show { for v in steps { let x = b.minX + b.width * r.fraction(v); p.line(x, b.maxY + 1, x, b.maxY + 1 + 3 * o.ticks.length, 0.9 * o.ticks.thickness, text.opacity(0.6)); if o.ticks.numbers { let half = p.width(tick(v), 6.5) / 2; p.text(tick(v), min(max(x, 5 + half), w - 5 - half), b.maxY + 10, 6.5, faint) } } }
            if r.value != nil { let x = b.minX + b.width * r.f; p.box(CGRect(x: x - 1.7, y: b.minY - 3, width: 3.4, height: b.height + 6), 1.7, text) }
        } else {
            let b = CGRect(x: 12, y: 12, width: 12 * o.thickness, height: h - 44)
            p.clip(b, o.roundCaps ? 5 : 0) { p.gradient([up, down], from: CGPoint(x: 0, y: b.minY), to: CGPoint(x: 0, y: b.maxY)) }
            if o.ticks.show { for v in steps { let y = b.maxY - b.height * r.fraction(v); p.line(b.maxX + 2, y, b.maxX + 2 + 3.5 * o.ticks.length, y, 0.9 * o.ticks.thickness, text.opacity(0.6)); if o.ticks.numbers { p.text(tick(v), b.maxX + 7.5, y, 7, faint, .left, fit: 20) } } }
            if r.value != nil { let y = b.maxY - b.height * r.f; p.box(CGRect(x: b.minX - 3, y: y - 1.7, width: b.width + 6, height: 3.4), 1.7, text) }
            number(r.number, w / 2, h - 21, 13, nil, fit: w - 8); label(unit, w / 2, h - 8.5, 7.5, fit: w - 6)
        }
    }

    func positiveNegative() {
        panel(8)
        let mid = w / 2, half = w / 2 - 10, y = 25.0, k = 5.5 * o.thickness, top = max(abs(r.low), abs(r.high), 1e-9)
        func arrow(_ s: Double) -> [CGPoint] { [(0.0, -k), (half - k, -k), (half, 0), (half - k, k), (0, k)].map { CGPoint(x: mid + s * $0.0, y: y + $0.1) } }
        for s in [-1.0, 1] {
            p.shape(arrow(s), track)
            if let v = r.value, v * s > 0 {
                p.saved { p.c.addLines(between: arrow(s)); p.c.clip(); let q = half * min(abs(v) / top, 1); p.c.setFillColor((s > 0 ? (g.colors.main ?? down) : up).cg); p.c.fill(CGRect(x: s > 0 ? mid : mid - q, y: y - k, width: q, height: 2 * k)) }
            }
        }
        p.line(mid, y - k - 2, mid, y + k + 2, 1.4, text)
        if o.ticks.show { for i in -2...2 { let f = Double(i) / 2, x = mid + half * f; p.line(x, y + k + 1.5, x, y + k + 1.5 + 2.5 * o.ticks.length, 0.8 * o.ticks.thickness, text.opacity(0.6)); if o.ticks.numbers { p.text(Ticks.text((top * f * 100).rounded() / 100), x, h - 7.5, 6.5, faint, i == -2 ? .left : i == 2 ? .right : .center) } } }
        label(r.metric.title, 10, 10.5, 8, .left, fit: w * 0.62); number(r.number + tail, w - 10, 10.5, 11, nil, .right, fit: w * 0.36)
    }

    func valueInRange() {
        panel(8)
        let x0 = 12.0, x1 = w - 12, n = 40
        label(r.metric.title, x0, 10, 8.5, .left, fit: w * 0.55); number(r.number + tail, x1, 10, 11.5, nil, .right, fit: w * 0.36)
        for i in 0...n {
            let f = Double(i) / Double(n), x = x0 + (x1 - x0) * f, big = i % 10 == 0
            p.line(x, 20, x, 20 + (big ? 9 : 5.5) * o.ticks.length, (big ? 1.3 : 0.8) * o.ticks.thickness, text.opacity(big ? 0.9 : 0.5))
            if big, o.ticks.show, o.ticks.numbers { p.text(tick(((r.low + (r.high - r.low) * f) * 10).rounded() / 10), x, 43.5, 7, faint, i == 0 ? .left : i == n ? .right : .center, fit: 30) }
        }
        guard r.value != nil else { return }
        let x = x0 + (x1 - x0) * r.f, c = tone()
        p.line(x, 19, x, 31, 2.6 * o.thickness, c, round: true); p.shape([(x, 31), (x - 3.5, 36.5), (x + 3.5, 36.5)], c)
    }

    // MARK: Direction and tilt

    static let points = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
    func compass() {
        let c = 50.0
        p.circle(c, c, 48, shade); p.ring(c, c, 46, 1.2 * o.thickness, text.opacity(0.5))
        let card = o.reversed ? 0 : -(r.value ?? 0) + o.turn
        if o.ticks.show { for d in stride(from: 0, to: 360, by: 10) { let a = Double(d) + card, big = d % 30 == 0
            p.line(Pen.at(a, 45, c, c), Pen.at(a, 45 - (big ? 5 : 3) * o.ticks.length, c, c), (big ? 1.3 : 0.7) * o.ticks.thickness, text.opacity(big ? 0.9 : 0.5)) } }
        if o.ticks.numbers { for (i, s) in Self.points.enumerated() { let q = Pen.at(Double(i) * 45 + card, 33, c, c); p.text(s, q.x, q.y, i % 2 == 0 ? 10 : 6, i == 0 ? up : text.opacity(i % 2 == 0 ? 0.95 : 0.7), weight: 0.4) } }
        guard let v = r.value else { number("--", c, c, 18); return }
        let a = o.reversed ? v + o.turn : 0
        p.shape([Pen.at(a, 47, c, c), Pen.at(a - 7, 38.5, c, c), Pen.at(a, 40.5, c, c), Pen.at(a + 7, 38.5, c, c)], main)
        number("\(Int(wrap360(v).rounded()) % 360)°", c, c - 2, 17, nil, fit: 42); label(Self.points[Int((wrap360(v) / 45).rounded()) % 8], c, c + 12, 8)
    }

    func protractor() {
        panel(9)
        let cx = w / 2, cy = 172.0, R = 158.0, spread = 34.0, wraps = r.series?.wraps ?? (r.metric.range == 0...360), v = r.value ?? 0
        let perUnit = wraps ? spread / 60 : spread * 2 / max(r.high - r.low, 1e-9) * 1.6
        p.clip(CGRect(x: 4, y: 3, width: w - 8, height: h - 6), 6) {
            p.arc(cx, cy, R, from: -31.5, to: 31.5, width: 1.2, text.opacity(0.6))
            let step = wraps ? 5.0 : Ticks.step(r.high - r.low, 40), first = Int(((v - spread * 1.1 / perUnit) / step).rounded(.up)), last = Int(((v + spread * 1.1 / perUnit) / step).rounded(.down))
            for i in first...max(first, last) {
                let x = Double(i) * step, a = (x - v) * perUnit, big = i % (wraps ? 3 : 5) == 0, near = min(max((31.5 - abs(a)) / 4, 0), 1)
                if near <= 0 { continue }
                if !wraps, x < r.low - 1e-9 || x > r.high + 1e-9 { continue }
                if o.ticks.show { p.line(Pen.at(a, R, cx, cy), Pen.at(a, R - (big ? 9 : 5) * o.ticks.length, cx, cy), (big ? 1.3 : 0.8) * o.ticks.thickness, text.opacity((big ? 0.9 : 0.5) * near)) }
                if big, o.ticks.numbers { let q = Pen.at(a, R - 16, cx, cy), n = Int(wrap360(x).rounded()) % 360, s = wraps ? (n % 45 == 0 ? Self.points[n / 45] : "\(n)") : Ticks.text(x)
                    p.turned(a, q.x, q.y) { p.text(s, q.x, q.y, wraps && n % 90 == 0 ? 10 : 8, (wraps && n == 0 ? up : text).opacity(0.9 * near)) } }
            }
        }
        p.shape([(cx, 15.5), (cx - 4.5, 6), (cx + 4.5, 6)], main); p.line(cx, 14, cx, 26, 1.5, main)
        number(r.number + (unit == "°" ? unit : ""), cx, h - 11, 14); if unit != "°" { label(unit, cx + 24, h - 10, 8, .left) }
    }

    func tilt() {
        let cx = w / 2, cy = 58.0, R = 50.0, top = max(abs(r.low), abs(r.high), 1e-9), fan = 75.0
        if o.backdrop { p.wedge(cx, cy, R + 6, from: -fan - 6, to: fan + 6, shade) }
        p.arc(cx, cy, R - 5, from: -fan, to: fan, width: 9 * o.thickness, track)
        if let v = r.value { let a = fan * min(max(v / top, -1), 1) * (o.reversed ? -1 : 1)
            p.arc(cx, cy, R - 5, from: 0, to: a, width: 9 * o.thickness, tone(abs(v))); p.needle(cx, cy, a, tip: R - 11, tail: 4, half: 1.8, text) }
        p.circle(cx, cy, 3, text)
        if o.ticks.show { for i in -4...4 { let f = Double(i) / 4, a = fan * f, big = i % 2 == 0
            p.line(Pen.at(a, R + 0.5, cx, cy), Pen.at(a, R + (big ? 4 : 2.5) * o.ticks.length, cx, cy), 0.9 * o.ticks.thickness, text.opacity(0.7))
            if big, o.ticks.numbers, i != 0 { let q = Pen.at(a, R - 16.5, cx, cy); p.text(Ticks.text((abs(top * f) * 10).rounded() / 10), q.x, q.y, 6.5, faint) } } }
        number(r.number + tail, cx, cy + 14, 15); label(r.metric.title, cx, h - 5.5, 7, fit: w)
    }

    // MARK: Digital and simple

    func digital() {
        panel(8)
        let n = 20, x0 = 8.0, wide = (w - 16) / Double(n)
        for i in 0..<n {
            let f = (Double(i) + 0.5) / Double(n), c = down.mix(RGBA(hex: 0xFFD23F), f * 2).mix(up, f * 2 - 1), tall = 8 + 16 * f, on = r.value != nil && f <= r.f
            let b = CGRect(x: x0 + Double(i) * wide + 0.8, y: 30 - tall, width: wide - 1.6, height: tall)
            if on { p.glow(c.opacity(0.9), 3) { p.box(b, 0.8, c) } } else { p.box(b, 0.8, c.opacity(0.18)) }
        }
        let c = o.warnAbove != nil ? tone() : text
        if o.text.show { p.glow(c.opacity(0.6), 3) { p.segments(r.number.allSatisfy { "0123456789-.: ".contains($0) } ? r.number : "--", w / 2 - 8 + o.text.x, 53 + o.text.y, 30 * o.text.size, c, text.opacity(0.07)) } }
        label(unit, w - 8, 62, 10, .right)
    }

    func onOff() {
        let on = (r.value ?? -.infinity) >= (o.threshold ?? (r.low + r.high) / 2), c = on ? main : text.opacity(0.3)
        let s = on ? (o.onText.isEmpty ? r.metric.title.uppercased() : o.onText) : (o.offText.isEmpty ? (o.onText.isEmpty ? r.metric.title.uppercased() : o.onText) : o.offText)
        p.box(CGRect(x: 1, y: 1, width: w - 2, height: h - 2), 7, on ? main.opacity(0.22) : shade); p.frame(CGRect(x: 2, y: 2, width: w - 4, height: h - 4), 6, 1.6 * o.thickness, c)
        if on { p.glow(main, 6) { p.text(s, w / 2, h / 2, 15 * o.text.size, c, weight: 0.5, fit: w - 14) } } else { p.text(s, w / 2, h / 2, 15 * o.text.size, c, weight: 0.5, fit: w - 14) }
    }

    func tape() {
        panel(6)
        let v = r.value ?? r.low, mid = h / 2, step = o.ticks.count > 0 ? (r.high - r.low) / Double(o.ticks.count) : Ticks.step(max(r.high - r.low, 1e-9), 10), k = 24 / step, x = w - 16
        p.clip(CGRect(x: 0, y: 2, width: w, height: h - (o.label.show && !unit.isEmpty ? 18 : 4)), 5) {
            for i in Int(((v - mid / k) / step * 5).rounded(.down))...Int(((v + mid / k) / step * 5).rounded(.up)) {
                let q = Double(i) * step / 5, y = mid - (q - v) * k * (o.reversed ? -1 : 1), big = i % 5 == 0, end = h - (o.label.show && !unit.isEmpty ? 16 : 2), near = min(max(min(y - 7, end - 5 - y) / 9, 0), 1)
                if near <= 0 { continue }
                if r.low >= 0, q < 0 { continue }
                if o.ticks.show { p.line(x + 4, y, x + 4 + (big ? 10 : 5) * o.ticks.length, y, (big ? 1.3 : 0.8) * o.ticks.thickness, text.opacity((big ? 0.9 : 0.5) * near)) }
                let clear = min(max((abs(y - mid) - 11) / 5, 0), 1)     // numbers fade out before they slide behind the reading
                if big, o.ticks.numbers, clear > 0 { p.text(tick(q), x, y, 9.5, text.opacity(0.85 * near * clear), .right, fit: w - 24) }
            }
        }
        let b = CGRect(x: 3, y: mid - 11, width: w - 17, height: 22), c = tone()
        p.shape([(w - 14.5, mid - 5), (w - 6, mid), (w - 14.5, mid + 5)], c); p.box(b, 4, RGBA(hex: 0x0A0F17)); p.frame(b, 4, 1.4, c)
        number(r.number, b.midX, mid, 14, nil, fit: b.width - 6)
        if o.label.show, !unit.isEmpty { p.box(CGRect(x: 3, y: h - 15, width: w - 6, height: 12), 3, RGBA(hex: 0x0A0F17)); label(unit, w / 2, h - 9, 8) }
    }

    func colorBlock() {
        let c = tone(), fill = o.adaptive || o.warnAbove != nil ? c : shade
        p.box(CGRect(x: 0, y: 0, width: w, height: h), 10, fill.opacity(fill == shade ? 1 : 0.85)); p.frame(CGRect(x: 1, y: 1, width: w - 2, height: h - 2), 9, 1.4 * o.thickness, c)
        let s = r.metric.id == "gear" && r.value.map({ Int($0) }) == 0 ? "N" : r.number
        number(s, w / 2, unit.isEmpty && !o.label.show ? h / 2 : h / 2 - 7, 30, fill == shade ? c : text, fit: w - 12); label(unit.isEmpty ? r.metric.title : unit, w / 2, h - 12, 9, fit: w - 12, text.opacity(0.9))
    }

    func stats() {
        panel(8)
        let now = r.time, a = max(r.window.lowerBound, r.series?.times.first ?? 0)
        // Running average: summed once, then looked up.
        let sums = r.series.map { s in e.once(["sums", r.data?.id, r.metric.id, r.window] as [AnyHashable]) { () -> (Series, Series) in
            var area = 0.0, span = 0.0, high = -Double.infinity, last: Int?; var m: [Double] = [], x: [Double] = [], ts: [Double] = []
            for i in s.indices(r.window) { if s.values[i].isFinite {
                if let l = last, s.times[i] - s.times[l] <= s.maxGap { let d = s.times[i] - s.times[l]; area += d * (s.values[i] + s.values[l]) / 2; span += d }
                last = i; high = max(high, s.values[i]) }
                ts.append(s.times[i]); m.append(span > 0 ? area / span : last.map { s.values[$0] } ?? .nan); x.append(high.isFinite ? high : .nan) }
            return (Series(ts, m, maxGap: .infinity), Series(ts, x, steps: true))
        } }
        let far = now >= a ? now : -.infinity
        let rows: [(String, Double?)] = [("Average", sums?.0.value(at: far).map(r.show)), ("5 s average", r.series?.average(max(a, now - 5)...max(now, a)).map(r.show)), ("Max", sums?.1.value(at: far).map(r.show))]
        label("\(r.metric.title)\(unit.isEmpty ? "" : " (\(unit))")", w / 2, 10, 8, fit: w - 14)
        for (i, q) in rows.enumerated() { let y = 28 + Double(i) * 22
            p.text(q.0, 9, y, 9.5, faint, .left); p.text(r.text(q.1), w - 9, y, 15 * o.text.size, i == 2 ? main : text, .right, weight: 0.4, fit: 58)
            if i < 2 { p.line(9, y + 11, w - 9, y + 11, 0.5, text.opacity(0.2)) } }
    }

    // MARK: Dials

    /// Degrees belong to the number. Other units go underneath.
    private var whole: String { r.number + (unit == "°" ? unit : "") }
    private var under: String { unit == "°" ? "" : unit }

    func arcDial() {
        let c = 50.0; p.circle(c, c, 48, shade)
        let k = 7.5 * o.thickness, c0 = tone()
        p.arc(c, c, 40, from: Self.a0, to: Self.a1, width: k, track, round: o.roundCaps)
        if let v = r.value { let a = angle(zero), b = angle(v); if abs(b - a) > 0.5 { p.arc(c, c, 40, from: a, to: b, width: k, c0, round: o.roundCaps) } }
        dialTicks(c, c, outer: 34, parts: 6, minor: 1, numbers: 23, size: 5.3)
        number(whole, c, 48, 19, nil, fit: room(48, 19, 29)); let low = room(61, 7, 26) < p.width(under, 7); label(under, c, low ? 76 : 61, 7, fit: low ? 34 : 26); if o.icon.show, o.symbol != "" { icon(c, 84, 11) } else { label(o.title.show ? "" : r.metric.title, c, 88, 6, fit: 53) }
    }

    func ticksDial() {
        let c = 50.0, n = o.ticks.count > 0 ? o.ticks.count * 5 : 60; p.circle(c, c, 48, shade)
        for i in 0...n { let f = Double(i) / Double(n), v = r.low + (r.high - r.low) * f, on = r.value.map { zero <= $0 ? v >= zero - 1e-9 && v <= $0 : v <= zero && v >= $0 } ?? false
            p.line(Pen.at(angle(v), 45, c, c), Pen.at(angle(v), 45 - 9 * o.ticks.length, c, c), 1.5 * o.ticks.thickness, on ? tone(o.adaptive || o.warnAbove != nil ? v : nil) : text.opacity(0.25), round: o.roundCaps) }
        number(whole, c, 48, 27, nil, fit: 58); label(under, c, 66, 9, fit: 44)
        if o.ticks.numbers { for v in [r.low, r.high] { let q = Pen.at(angle(v), 42, c, c + 7); p.text((thousands ? Ticks.text(v / 1000) : tick(v)) + (thousands ? "k" : ""), q.x + (v == r.low ? 6 : -6), q.y, 6, faint) } }
    }

    func circular() {
        let c = 50.0; p.circle(c, c, 48, shade); p.ring(c, c, 46.5, 1.2 * o.thickness, text.opacity(0.6))
        dialTicks(c, c, outer: 45, parts: 8, minor: 5, numbers: 32.5, size: 6.5)
        if let v = r.value {
            if o.needle { p.needle(c, c, angle(v), tip: 38, tail: 8, half: 2, tone()); p.circle(c, c, 4, tone()); p.circle(c, c, 1.6, .black) }
            else { p.arc(c, c, 23, from: angle(zero), to: angle(v), width: 4 * o.thickness, tone(), round: o.roundCaps) }
        }
        let low = o.needle && room(72, 13, 26) < min(26, p.width(whole, 13, 0.4))      // below the scale when it is crowded
        number(whole, c, low ? 79 : o.needle ? 72 : 48, o.needle ? 13 : 16, nil, fit: o.needle ? 26 : 34); label(under, c, low ? 88.5 : o.needle ? 83 : 60, low ? 6 : 7, fit: 30)
    }

    func needleDial() {
        let c = 50.0; p.circle(c, c, 48, shade)
        p.arc(c, c, 45, from: Self.a0, to: Self.a1, width: 2 * o.thickness, text.opacity(0.85))
        if let q = o.warnAbove, q < r.high { p.arc(c, c, 42.5, from: angle(q), to: Self.a1, width: 3.5 * o.thickness, up) }
        var plain = o; plain.ticks.fill = false; let keep = Artist(plainGauge(plain), e, t, p, CGSize(width: w, height: h), pixels: pixels); keep.dialTicks(c, c, outer: 44, parts: 8, minor: 5, numbers: 31, size: 7)
        taken = keep.taken; let low = room(74, 14, 28) < min(28, p.width(whole, 14, 0.4))
        number(whole, c, low ? 80 : 74, low ? 12.5 : 14, nil, fit: 28); label(under, c, low ? 89.5 : 86, low ? 6 : 7, fit: 30)
        if let v = r.value { p.needle(c, c, angle(v), tip: 40, tail: 10, half: 2.3, main) }
        p.circle(c, c, 5, RGBA(hex: 0x1C222B)); p.ring(c, c, 5, 1, text.opacity(0.7))
    }
    private func plainGauge(_ q: GaugeOptions) -> Gauge { var x = g; x.options = q; return x }

    func glowingDial() {
        let c = 50.0, high = o.warnAbove ?? r.low + (r.high - r.low) * 0.8
        p.circle(c, c, 48, o.backdrop ? RGBA(hex: 0x05070B, 0.85) : shade); p.glow(main, 3) { p.ring(c, c, 46, 1.1 * o.thickness, main.opacity(0.85)) }
        if o.ticks.show { for v in majors(8) { let a = angle(v), k = v >= high ? up : text
            p.line(Pen.at(a, 43, c, c), Pen.at(a, 43 - 6 * o.ticks.length, c, c), 1.7 * o.ticks.thickness, k) }
            dialNumbers(majors(8), c, c, inside: 35.6, size: 7) { $0 >= high ? up : text } }
        p.arc(c, c, 43.4, from: angle(high), to: Self.a1, width: 1.6, up)
        if o.text.show { p.segments(r.number.allSatisfy { "0123456789-.: ".contains($0) } ? r.number : "--", c + o.text.x, 80 + o.text.y, 10.5 * o.text.size, (r.value ?? 0) >= high ? up : text, text.opacity(0.08)) }
        label(unit, c, 91, 6, fit: 26)
        if let v = r.value { p.glow(up.mix(main, 0.4), 5) { p.needle(c, c, angle(v), tip: 38, tail: 0, half: 1.7, up.mix(main, 0.4)) } }
        p.circle(c, c, 6.5, RGBA(hex: 0x11151C)); p.ring(c, c, 6.5, 0.9, main.opacity(0.7))
    }

    func radialDial() {
        let c = 50.0; p.circle(c, c, 48, shade)
        let a = angle(zero), b = r.value.map(angle) ?? a, k = tone(), n = max(1, Int(abs(b - a) / 3))
        for i in 0..<n where b != a { let f = Double(i) / Double(n), q = a + (b - a) * f; p.wedge(c, c, 45, from: q, to: a + (b - a) * (f + 1.15 / Double(n)), k.opacity(0.08 + 0.72 * (f + 1 / Double(n)))) }
        if r.value != nil { p.line(Pen.at(b, 14, c, c), Pen.at(b, 45, c, c), 1.6, text) }
        p.arc(c, c, 45.7, from: Self.a0, to: Self.a1, width: 1.4 * o.thickness, text.opacity(0.7))
        dialTicks(c, c, outer: 45, parts: 6, minor: 1, numbers: 35, size: 5.5)
        number(whole, c, 48, 25, nil, fit: room(48, 25, 50)); label(under, c, 65, 8.5, fit: room(65, 8.5, 40))
    }

    /// Looks like an instrument in a metal housing.
    func hardware() {
        let c = 50.0
        p.saved { p.c.addEllipse(in: CGRect(x: 1, y: 1, width: 98, height: 98)); p.c.clip(); p.gradient([RGBA(hex: 0xF2F4F7), RGBA(hex: 0x6D7682), RGBA(hex: 0xC3CAD3)], from: CGPoint(x: 15, y: 0), to: CGPoint(x: 85, y: 100)) }
        p.circle(c, c, 44.5, RGBA(hex: 0x0E1116)); p.ring(c, c, 44.5, 0.8, .black)
        if o.ticks.show { for v in majors(8) { let a = angle(v)
            p.line(Pen.at(a, 42.5, c, c), Pen.at(a, 35, c, c), 1.8, RGBA(hex: 0xF4F1E6)); }
            dialNumbers(majors(8), c, c, inside: 33.6, size: 7.5, weight: 0.4) { _ in RGBA(hex: 0xF4F1E6) }
            for i in 0...50 { let a = Self.a0 + 270 * Double(i) / 50; p.line(Pen.at(a, 42.5, c, c), Pen.at(a, 39.5, c, c), 0.7, RGBA(hex: 0xF4F1E6, 0.7)) } }
        let b = CGRect(x: 37, y: 74, width: 26, height: 12); p.box(b, 2, RGBA(hex: 0xC9D3B4)); p.frame(b, 2, 0.8, .black)
        if o.text.show { p.text(whole, c, 80, 9.5 * o.text.size, RGBA(hex: 0x1A1F14), weight: 0.4, fit: 23) }
        let low = room(66, 6.5, 30) < min(30, p.width(under, 6.5)); label(under, c, low ? 90 : 66, low ? 5.5 : 6.5, fit: 30, RGBA(hex: 0xF4F1E6, 0.85))
        if let v = r.value { p.needle(c, c, angle(v), tip: 39, tail: 11, half: 2, RGBA(hex: 0xE8412F)) }
        p.circle(c, c, 6, RGBA(hex: 0x2B313A)); p.circle(c - 1.2, c - 1.2, 2.5, RGBA(hex: 0x59626F))
        p.saved { p.c.addEllipse(in: CGRect(x: 5.5, y: 5.5, width: 89, height: 89)); p.c.clip(); p.gradient([RGBA(1, 1, 1, 0.16), RGBA(1, 1, 1, 0)], from: CGPoint(x: 20, y: 5), to: CGPoint(x: 45, y: 55)) }
    }

    // MARK: Moving picture

    func moving() {
        let f = r.f, v = o.motionFrom + (o.motionTo - o.motionFrom) * f, b = CGRect(x: 6, y: 6, width: w - 12, height: h - (o.text.show ? 26 : 12)), side = min(b.width, b.height)
        let art = o.content.isEmpty ? nil : e.media?.picture(o.content)
        func picture(_ q: CGRect, _ alpha: Double = 1) {
            if let art { let k = min(q.width / Double(art.width), q.height / Double(art.height)), s = CGSize(width: Double(art.width) * k, height: Double(art.height) * k); p.image(art, CGRect(x: q.midX - s.width / 2, y: q.midY - s.height / 2, width: s.width, height: s.height), alpha) }
            else if r.metric.id == "steering" { wheel(q, alpha) } else { p.icon(o.symbol.isEmpty ? r.metric.symbol : o.symbol, q.midX, q.midY, min(q.width, q.height) * 0.9, main.opacity(alpha)) }
        }
        let box = CGRect(x: b.midX - side / 2, y: b.midY - side / 2, width: side, height: side)
        switch o.motion {
        case .rotate: p.turned(v, box.midX, box.midY) { picture(box) }
        case .scale: let k = side * max(0.02, v); picture(CGRect(x: box.midX - k / 2, y: box.midY - k / 2, width: k, height: k))
        case .progress: picture(box, 0.25); p.saved { p.c.clip(to: o.horizontal ? CGRect(x: box.minX, y: box.minY, width: side * f, height: side) : CGRect(x: box.minX, y: box.maxY - side * f, width: side, height: side * f)); picture(box) }
        case .move: let k = side * 0.45, span = b.width - k; p.line(b.minX + k / 2, b.maxY - 2, b.maxX - k / 2, b.maxY - 2, 1.5, track, round: true); p.line(b.midX, b.maxY - 5, b.midX, b.maxY + 1, 1.2, faint); picture(CGRect(x: b.minX + span * f, y: b.midY - k / 2, width: k, height: k))
        case .fade: picture(box, f)
        case .none: picture(box)
        }
        number(r.number + tail, w / 2, h - 9, 13, nil, fit: w - 4)
    }
    private func wheel(_ q: CGRect, _ alpha: Double) {
        let c = CGPoint(x: q.midX, y: q.midY), R = q.width / 2 - 4, k = text.opacity(alpha)
        p.ring(c.x, c.y, R, 6, k); p.circle(c.x, c.y, R * 0.24, k)
        for a in [90.0, 180, 270] { p.line(Pen.at(a, R * 0.2, c.x, c.y), Pen.at(a, R, c.x, c.y), 5.5, k) }
        p.arc(c.x, c.y, R, from: -7, to: 7, width: 6.4, main.opacity(alpha))
    }
}
