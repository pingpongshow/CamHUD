import AppKit
import CoreText

/// Draws in design units with the origin at the top left. Angles are clock-like: degrees clockwise from the top.
final class Pen {
    let c: CGContext
    let font: String, border: Double
    enum Align { case left, center, right }

    init(_ c: CGContext, font: String = "", border: Double = 0) { self.c = c; self.font = font; self.border = border }

    static func at(_ a: Double, _ r: Double, _ x: Double, _ y: Double) -> CGPoint { let k = a * .pi / 180; return CGPoint(x: x + sin(k) * r, y: y - cos(k) * r) }

    // MARK: Shapes

    func arc(_ x: Double, _ y: Double, _ r: Double, from: Double, to: Double, width: Double, _ color: RGBA, round: Bool = false) {
        guard abs(to - from) > 0.01, r > 0 else { return }
        c.setStrokeColor(color.cg); c.setLineWidth(width); c.setLineCap(round ? .round : .butt)
        c.addPath(arcPath(x, y, r, from, to)); c.strokePath()
    }
    func arcPath(_ x: Double, _ y: Double, _ r: Double, _ from: Double, _ to: Double) -> CGPath {
        let p = CGMutablePath(), a = (from - 90) * .pi / 180
        p.addRelativeArc(center: CGPoint(x: x, y: y), radius: r, startAngle: a, delta: (to - from) * .pi / 180); return p
    }
    func wedge(_ x: Double, _ y: Double, _ r: Double, from: Double, to: Double, _ color: RGBA) {
        let p = CGMutablePath(); p.move(to: CGPoint(x: x, y: y)); p.addRelativeArc(center: CGPoint(x: x, y: y), radius: r, startAngle: (from - 90) * .pi / 180, delta: (to - from) * .pi / 180); p.closeSubpath()
        c.setFillColor(color.cg); c.addPath(p); c.fillPath()
    }
    func circle(_ x: Double, _ y: Double, _ r: Double, _ fill: RGBA) { c.setFillColor(fill.cg); c.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
    func ring(_ x: Double, _ y: Double, _ r: Double, _ w: Double, _ color: RGBA) { c.setStrokeColor(color.cg); c.setLineWidth(w); c.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
    func line(_ a: CGPoint, _ b: CGPoint, _ w: Double, _ color: RGBA, round: Bool = false) { c.setStrokeColor(color.cg); c.setLineWidth(w); c.setLineCap(round ? .round : .butt); c.move(to: a); c.addLine(to: b); c.strokePath() }
    func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ w: Double, _ color: RGBA, round: Bool = false) { line(CGPoint(x: x1, y: y1), CGPoint(x: x2, y: y2), w, color, round: round) }
    func box(_ r: CGRect, _ radius: Double, _ fill: RGBA) { let k = min(radius, r.width / 2, r.height / 2); guard r.width > 0, r.height > 0 else { return }; c.setFillColor(fill.cg); c.addPath(CGPath(roundedRect: r, cornerWidth: k, cornerHeight: k, transform: nil)); c.fillPath() }
    func frame(_ r: CGRect, _ radius: Double, _ w: Double, _ color: RGBA) { c.setStrokeColor(color.cg); c.setLineWidth(w); c.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)); c.strokePath() }
    func shape(_ p: [CGPoint], _ fill: RGBA) { guard p.count > 2 else { return }; c.setFillColor(fill.cg); c.addLines(between: p); c.closePath(); c.fillPath() }
    func shape(_ p: [(Double, Double)], _ fill: RGBA) { shape(p.map { CGPoint(x: $0.0, y: $0.1) }, fill) }
    func poly(_ p: [CGPoint], _ w: Double, _ color: RGBA) { guard p.count > 1 else { return }; c.setStrokeColor(color.cg); c.setLineWidth(w); c.setLineJoin(.round); c.setLineCap(.round); c.addLines(between: p); c.strokePath() }
    func needle(_ x: Double, _ y: Double, _ a: Double, tip: Double, tail: Double, half: Double, _ color: RGBA) {
        shape([Pen.at(a, tip, x, y), Pen.at(a + 90, half, x, y), Pen.at(a + 180, tail, x, y), Pen.at(a - 90, half, x, y)], color)
    }
    func saved(_ f: () -> Void) { c.saveGState(); f(); c.restoreGState() }
    func turned(_ a: Double, _ x: Double, _ y: Double, _ f: () -> Void) { saved { c.translateBy(x: x, y: y); c.rotate(by: a * .pi / 180); c.translateBy(x: -x, y: -y); f() } }
    func clip(_ r: CGRect, _ radius: Double, _ f: () -> Void) { saved { let k = min(radius, r.width / 2, r.height / 2); c.addPath(CGPath(roundedRect: r, cornerWidth: k, cornerHeight: k, transform: nil)); c.clip(); f() } }
    func gradient(_ colors: [RGBA], from a: CGPoint, to b: CGPoint) {
        if let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(\.cg) as CFArray, locations: nil) { c.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
    }
    func glow(_ color: RGBA, _ r: Double, _ f: () -> Void) { saved { let k = abs(c.ctm.a) + abs(c.ctm.b); c.setShadow(offset: .zero, blur: r * k, color: color.cg); f() } }

    /// Pictures are stored bottom up, so flip while drawing.
    func image(_ i: CGImage, _ r: CGRect, _ alpha: Double = 1) { saved { c.setAlpha(alpha); c.interpolationQuality = .high; c.translateBy(x: r.minX, y: r.maxY); c.scaleBy(x: 1, y: -1); c.draw(i, in: CGRect(origin: .zero, size: r.size)) } }

    // MARK: Text

    private struct FontKey: Hashable { let name: String, size: Double, weight: Double }
    nonisolated(unsafe) private static var fonts: [FontKey: CTFont] = [:]
    nonisolated(unsafe) private static var icons: [String: CGImage] = [:]
    private static let lock = NSLock()

    private static func face(_ name: String, _ size: Double, _ weight: Double) -> CTFont {
        lock.withLock {
            let k = FontKey(name: name, size: size, weight: weight)
            if let f = fonts[k] { return f }
            var traits: [CFString: Any] = [kCTFontWeightTrait: weight]
            if !name.isEmpty, weight > 0.3 { traits[kCTFontSymbolicTrait] = CTFontSymbolicTraits.traitBold.rawValue }
            var a: [CFString: Any] = [kCTFontTraitsAttribute: traits, kCTFontFeatureSettingsAttribute: [[kCTFontFeatureTypeIdentifierKey: kNumberSpacingType, kCTFontFeatureSelectorIdentifierKey: kMonospacedNumbersSelector]]]
            let f: CTFont
            if name.isEmpty { f = CTFontCreateCopyWithAttributes(CTFontCreateUIFontForLanguage(.system, size, nil)!, size, nil, CTFontDescriptorCreateWithAttributes(a as CFDictionary)) }
            else { a[kCTFontFamilyNameAttribute] = name; f = CTFontCreateWithFontDescriptor(CTFontDescriptorCreateWithAttributes(a as CFDictionary), size, nil) }
            if fonts.count > 400 { fonts.removeAll() }
            fonts[k] = f; return f
        }
    }

    private func layout(_ s: String, _ size: Double, _ weight: Double, _ color: RGBA) -> (CTLine, Double, Double) {
        let f = Pen.face(font, (size * 8).rounded() / 8, weight)
        var a: [NSAttributedString.Key: Any] = [.init(kCTFontAttributeName as String): f, .init(kCTForegroundColorAttributeName as String): color.cg]
        if border > 0 { a[.init(kCTStrokeWidthAttributeName as String)] = -border * 8; a[.init(kCTStrokeColorAttributeName as String)] = RGBA(0, 0, 0, 0.85 * color.a).cg }
        let l = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: a))
        return (l, CTLineGetTypographicBounds(l, nil, nil, nil), CTFontGetCapHeight(f))
    }
    func width(_ s: String, _ size: Double, _ weight: Double = 0.3) -> Double { layout(s, size, weight, .white).1 }

    /// For tests: where each piece of text was drawn, and what it was clipped to.
    nonisolated(unsafe) static var seen: [(text: String, corners: [CGPoint], clip: CGRect, alpha: Double)]?

    /// `y` is the middle of the capital letters. Shrinks to `fit` when needed. Returns the drawn width.
    @discardableResult
    func text(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ color: RGBA, _ align: Align = .center, weight: Double = 0.3, fit: Double = .infinity, steady: Bool = false) -> Double {
        guard !s.isEmpty, size > 0.1 else { return 0 }
        let (l, w, cap) = layout(s, size, weight, color), k = min(1, fit / max(w, 0.001)), wide = w * k
        saved {
            var base = y + cap * k / 2; let m = c.ctm
            if steady, abs(m.b) < 1e-9, abs(m.c) < 1e-9, m.d != 0 { base = ((base * m.d + m.ty).rounded() - m.ty) / m.d }
            c.translateBy(x: align == .left ? x : align == .center ? x - wide / 2 : x - wide, y: base); c.scaleBy(x: k, y: -k)
            if Pen.seen != nil { Pen.seen!.append((s, [CGPoint(x: 0, y: 0), CGPoint(x: w, y: 0), CGPoint(x: w, y: cap), CGPoint(x: 0, y: cap)].map { $0.applying(c.ctm) }, c.boundingBoxOfClipPath.applying(c.ctm), color.a)) }
            c.textMatrix = .identity; c.textPosition = .zero; CTLineDraw(l, c)
        }
        return wide
    }

    /// Number with a smaller unit beside it, centred as a pair.
    func pair(_ n: String, _ u: String, _ x: Double, _ y: Double, _ size: Double, _ color: RGBA, _ align: Align = .center, fit: Double = .infinity) {
        func across(_ z: Double) -> (Double, Double) { let a = width(n, z, 0.4); return (a, u.isEmpty ? a : a + z * 0.16 + width(u, z * 0.5)) }
        // Measured at the size it will be drawn, since letters don't shrink exactly in proportion.
        var z = size, (a, total) = across(z); for _ in 0..<3 where total > fit { z *= fit / total * 0.995; (a, total) = across(z) }
        let left = align == .left ? x : align == .center ? x - total / 2 : x - total
        text(n, left, y, z, color, .left, weight: 0.4, steady: true)
        if !u.isEmpty { text(u, left + a + z * 0.16, y + z * 0.18, z * 0.5, color.opacity(0.9), .left, steady: true) }
    }

    func icon(_ name: String, _ x: Double, _ y: Double, _ size: Double, _ color: RGBA) {
        let need = size * hypot(c.ctm.a, c.ctm.b), points = need <= 110 ? 128.0 : need <= 450 ? 512 : 1536, key = "\(name) \(Int(points))"
        let img = Pen.lock.withLock { () -> CGImage? in
            if let i = Pen.icons[key] { return i }
            guard let s = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: points, weight: .semibold)) else { return nil }
            var r = CGRect(origin: .zero, size: s.size)
            guard let i = s.cgImage(forProposedRect: &r, context: nil, hints: nil) else { return nil }
            Pen.icons[key] = i; return i
        }
        guard let img else { return }
        let w = Double(img.width), h = Double(img.height), k = size / max(w, h), r = CGRect(x: x - w * k / 2, y: y - h * k / 2, width: w * k, height: h * k)
        // Tint in a small layer: fill, keep only where the symbol is.
        saved {
            c.beginTransparencyLayer(in: r.insetBy(dx: -1, dy: -1), auxiliaryInfo: nil)
            image(img, r)
            c.setBlendMode(.sourceIn); c.setFillColor(color.cg); c.fill(r.insetBy(dx: -1, dy: -1))
            c.endTransparencyLayer()
        }
    }

    /// Segmented digits, drawn from scratch. `y` is the middle.
    func segments(_ s: String, _ x: Double, _ y: Double, _ h: Double, _ on: RGBA, _ off: RGBA) {
        let map: [Character: Int] = ["0": 0b1110111, "1": 0b0100100, "2": 0b1011101, "3": 0b1101101, "4": 0b0101110, "5": 0b1101011, "6": 0b1111011, "7": 0b0100101, "8": 0b1111111, "9": 0b1101111, "-": 0b0001000, " ": 0]
        let w = h * 0.52, gap = h * 0.16, t = h * 0.115
        let total = s.reduce(0.0) { $0 + (".:".contains($1) ? t * 1.6 : w + gap) } - gap
        var px = x - total / 2; let top = y - h / 2
        if Pen.seen != nil { let r = CGRect(x: px, y: top, width: total, height: h); Pen.seen!.append((s, [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)].map { $0.applying(c.ctm) }, .infinite, on.a)) }
        func bar(_ a: (Double, Double), _ b: (Double, Double), _ lit: Bool) {
            let horizontal = a.1 == b.1, g = t * 0.12
            let (x0, y0, x1, y1) = (px + a.0, top + a.1, px + b.0, top + b.1), q = t / 2
            shape(horizontal ? [(x0 + g, y0), (x0 + q + g, y0 - q), (x1 - q - g, y0 - q), (x1 - g, y0), (x1 - q - g, y0 + q), (x0 + q + g, y0 + q)]
                : [(x0, y0 + g), (x0 + q, y0 + q + g), (x0 + q, y1 - q - g), (x0, y1 - g), (x0 - q, y1 - q - g), (x0 - q, y0 + q + g)], lit ? on : off)
        }
        for ch in s {
            if ".:".contains(ch) {
                circle(px + t * 0.3, top + h - t / 2 - (ch == ":" ? h * 0.2 : 0), t * 0.55, on); if ch == ":" { circle(px + t * 0.3, top + h * 0.3, t * 0.55, on) }
                px += t * 1.6; continue
            }
            let m = map[ch] ?? 0, a = t / 2, b = w - t / 2, mid = h / 2, low = h - t / 2
            for (bit, p, q) in [(0, (a, a), (b, a)), (1, (a, a), (a, mid)), (2, (b, a), (b, mid)), (3, (a, mid), (b, mid)), (4, (a, mid), (a, low)), (5, (b, mid), (b, low)), (6, (a, low), (b, low))] as [(Int, (Double, Double), (Double, Double))] {
                bar(p, q, m >> bit & 1 == 1)
            }
            px += w + gap
        }
    }
}
