import CoreGraphics
import Foundation
import TelemetryKit

/// Draws any gauge. Preview, pictures and video all use this, so they always match.
public enum GaugeRenderer {
    /// Size in design units. 100 units is the gauge's `size`.
    static func design(_ g: Gauge) -> CGSize {
        let o = g.options
        switch g.form {
        case .value:
            switch g.style {
            case .mini: return .init(width: 128, height: 44)
            case .vsTime, .vsDistance: return .init(width: 240, height: 100)
            case .scope: return .init(width: 200, height: 84)
            case .completion, .gradient: return o.horizontal ? .init(width: 160, height: 46) : .init(width: 58, height: 130)
            case .positiveNegative: return .init(width: 180, height: 48)
            case .valueInRange: return .init(width: 180, height: 52)
            case .protractor: return .init(width: 190, height: 66)
            case .tilt: return .init(width: 120, height: 92)
            case .digital: return .init(width: 170, height: 76)
            case .onOff: return .init(width: 110, height: 36)
            case .tape: return .init(width: 76, height: 130)
            case .stats: return .init(width: 120, height: 88)
            case .color: return .init(width: 96, height: 62)
            case .image: return o.motion == .move ? .init(width: 120, height: 100) : .init(width: 100, height: 100)
            default: return .init(width: 100, height: 100)
            }
        case .lapTimer: return .init(width: 150, height: 64 + Double(max(0, min(o.rows, 12))) * 13)
        case .sectorTimes: return .init(width: 150, height: 100)
        case .cornerSpeeds: return .init(width: 130, height: 34 + Double(max(1, min(o.rows, 12))) * 14)
        case .clock: return .init(width: 150, height: o.clock == .dateAndTime && o.clockFormat.isEmpty ? 48 : 32)
        case .coordinates: return .init(width: 150, height: 44)
        case .dashboard: return .init(width: 150, height: 120)
        case .thumbsticks: return .init(width: 150, height: 74)
        case .oil, .coolant: return .init(width: 100, height: 100)
        case .gears: return .init(width: 130, height: 64)
        case .heartZones, .powerZones: return .init(width: 190, height: 62)
        case .sprint, .distanceTimer: return .init(width: 130, height: 62)
        case .text, .dynamicText: return .init(width: 100, height: 30)      // measured below
        case .timecode: return .init(width: 130, height: 28)
        case .image, .video: return .init(width: 100 * max(0.1, min(o.aspect, 10)), height: 100)
        default: return .init(width: 100, height: 100)
        }
    }

    static func design(_ g: Gauge, _ e: GaugeEnvironment, _ t: Double) -> CGSize {
        var s = design(g)
        if g.form == .text || g.form == .dynamicText {
            let lines = words(g, e, t).components(separatedBy: "\n")
            let ctx = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            let p = Pen(ctx, font: e.look.font), k = g.options.text.size
            s = CGSize(width: max(20, lines.map { p.width($0, 22 * k, 0.4) }.max() ?? 0) + 16, height: Double(lines.count) * 28 * k + 8)
        } else if g.form == .image, let i = e.media?.picture(g.options.content) { s.width = 100 * Double(i.width) / Double(max(i.height, 1)) }
        if g.form == .sectorTimes { s.height = min(100, 24 + 20 * Double(max(e.laps.sectors.count, 1))) }
        if g.options.title.show { s.height += 16 * g.options.title.size }
        return s
    }
    static func words(_ g: Gauge, _ e: GaugeEnvironment, _ t: Double) -> String {
        guard g.form == .dynamicText else { return g.options.content }
        for s in e.sources where g.source == nil || g.source == s.id {
            if let x = s.data.recording.texts.first(where: { g.options.content.isEmpty || $0.name == g.options.content }) { return x.value(at: s.link.data(t)) ?? "" }
        }
        return ""
    }

    /// Unrotated rectangle in the picture, in pixels from the top left.
    public static func frame(_ g: Gauge, _ e: GaugeEnvironment, at t: Double, canvas: CGSize) -> CGRect {
        let d = design(g, e, t), k = g.size * canvas.height / 100
        return CGRect(x: g.x * canvas.width - d.width * k / 2, y: g.y * canvas.height - d.height * k / 2, width: d.width * k, height: d.height * k)
    }
    /// Pixels the gauge can touch, including rotation and shadow.
    public static func bounds(_ g: Gauge, _ e: GaugeEnvironment, at t: Double, canvas: CGSize) -> CGRect {
        let f = frame(g, e, at: t, canvas: canvas), a = g.rotation * .pi / 180, pad = 2 + g.size * canvas.height * 0.05
        let w = abs(f.width * cos(a)) + abs(f.height * sin(a)) + 2 * pad, h = abs(f.width * sin(a)) + abs(f.height * cos(a)) + 2 * pad
        return CGRect(x: f.midX - w / 2, y: f.midY - h / 2, width: w, height: h).integral
    }
    public static func opacity(_ g: Gauge, _ e: GaugeEnvironment, at t: Double) -> Double {
        guard !g.hidden else { return 0 }
        let a = g.visible.start ?? -.infinity, b = g.visible.end ?? .infinity
        guard t >= a, t <= b else { return 0 }
        let k = g.fade > 0 ? min(1, (t - a) / g.fade, (b - t) / g.fade) : 1
        return g.opacity * max(0, k)
    }

    /// Draws at its place on a canvas. The context must have its origin at the top left of `canvas`.
    public static func draw(_ g: Gauge, _ e: GaugeEnvironment, at t: Double, in c: CGContext, canvas: CGSize) {
        let alpha = opacity(g, e, at: t); guard alpha > 0 else { return }
        let f = frame(g, e, at: t, canvas: canvas), k = g.size * canvas.height / 100
        guard k > 0, f.width.isFinite else { return }
        c.saveGState(); defer { c.restoreGState() }
        c.translateBy(x: f.midX, y: f.midY); c.rotate(by: g.rotation * .pi / 180); c.scaleBy(x: k, y: k); c.translateBy(x: -f.width / k / 2, y: -f.height / k / 2)
        c.setAlpha(alpha)
        if e.look.shadow > 0 {
            let blur = 1.1 * k * abs(c.userSpaceToDeviceSpaceTransform.a / max(c.ctm.a, 1e-9))
            c.setShadow(offset: .zero, blur: blur, color: RGBA(0, 0, 0, e.look.shadow).cg)
        }
        let pad = 5.0
        c.beginTransparencyLayer(in: CGRect(x: -pad, y: -pad, width: f.width / k + 2 * pad, height: f.height / k + 2 * pad), auxiliaryInfo: nil)
        let a = Artist(g, e, t, Pen(c, font: e.look.font, border: e.look.textBorder), CGSize(width: f.width / k, height: f.height / k), pixels: k)
        a.draw()
        c.endTransparencyLayer()
    }

    /// A clear picture to draw gauges on, in half-precision floating point.
    ///
    /// Don't use 8 bits here. When several 8-bit pictures are drawn at once, Core Graphics on macOS 26 paints shapes that use
    /// one colour at several transparencies in the wrong colour, which makes gauges flicker. RepeatTests checks for this.
    public static func canvas(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 16, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)
    }
    /// Plain RGBA bytes, for comparing pictures.
    static func bytes(_ i: CGImage) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: i.width * i.height * 4)
        out.withUnsafeMutableBytes { m in let c = CGContext(data: m.baseAddress, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: i.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setBlendMode(.copy); c.interpolationQuality = .none; c.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)) }
        return out
    }

    /// The gauge alone, with the rectangle it belongs in.
    public static func image(_ g: Gauge, _ e: GaugeEnvironment, at t: Double, canvas size: CGSize) -> (image: CGImage, rect: CGRect)? {
        guard opacity(g, e, at: t) > 0 else { return nil }
        let b = bounds(g, e, at: t, canvas: size); guard b.width >= 1, b.height >= 1, b.width < 16_000, b.height < 16_000 else { return nil }
        guard let c = canvas(Int(b.width), Int(b.height)) else { return nil }
        c.translateBy(x: -b.minX, y: b.height + b.minY); c.scaleBy(x: 1, y: -1)
        draw(g, e, at: t, in: c, canvas: size)
        return c.makeImage().map { ($0, b) }
    }
}

/// One gauge being drawn once.
final class Artist {
    let g: Gauge, e: GaugeEnvironment, t: Double, p: Pen, o: GaugeOptions
    var w: Double, h: Double
    let pixels: Double
    var taken: [CGRect] = []        // where a dial's numbers are
    let main, path, text, up, down, shade, track, faint: RGBA
    lazy var r = e.reading(g.metric, g, at: t)

    init(_ g: Gauge, _ e: GaugeEnvironment, _ t: Double, _ p: Pen, _ size: CGSize, pixels: Double) {
        self.g = g; self.e = e; self.t = t; self.p = p; o = g.options; w = size.width; h = size.height; self.pixels = pixels
        let q = e.look.palette, c = g.colors
        main = c.main ?? q.main; path = c.path ?? q.path; text = c.text ?? q.text; up = c.up ?? q.up; down = c.down ?? q.down
        shade = g.options.backdrop ? (c.shade ?? q.shade) : RGBA(0, 0, 0, 0)
        track = (c.text ?? q.text).opacity(0.22); faint = (c.text ?? q.text).opacity(0.86)
    }

    /// Colour for the current value.
    func tone(_ v: Double? = nil) -> RGBA {
        let v = v ?? r.value
        if let limit = o.warnAbove, let v, v >= limit { return up }
        return o.adaptive ? down.mix(RGBA(hex: 0xFFD23F), r.fraction(v) * 2).mix(up, r.fraction(v) * 2 - 1) : main
    }
    var unit: String { o.labelText.isEmpty ? r.unitText : o.labelText }

    // Text pieces that follow the user's size and position settings.
    func number(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ c: RGBA? = nil, _ a: Pen.Align = .center, fit: Double = .infinity) {
        if o.text.show { p.text(s, x + o.text.x, y + o.text.y, size * o.text.size, c ?? text, a, weight: 0.4, fit: fit * max(1, o.text.size)) }
    }
    func label(_ s: String, _ x: Double, _ y: Double, _ size: Double, _ a: Pen.Align = .center, fit: Double = .infinity, _ c: RGBA? = nil) {
        if o.label.show { p.text(s, x + o.label.x, y + o.label.y, size * o.label.size, c ?? faint, a, fit: fit * max(1, o.label.size)) }
    }
    func icon(_ x: Double, _ y: Double, _ size: Double, _ c: RGBA? = nil) {
        if o.icon.show { p.icon(o.symbol.isEmpty ? r.metric.symbol : o.symbol, x + o.icon.x, y + o.icon.y, size * o.icon.size, c ?? main) }
    }
    func panel(_ radius: Double = 9) { p.box(CGRect(x: 0, y: 0, width: w, height: h), radius, shade) }

    func draw() {
        if o.title.show {
            let k = 16 * o.title.size
            p.text(g.name, w / 2 + o.title.x, k * 0.42 + o.title.y, 10 * o.title.size, text, fit: w)
            p.c.translateBy(x: 0, y: k); h -= k
        }
        switch g.form {
        case .value: value()
        case .path: gpsPath(CGRect(x: 0, y: 0, width: w, height: h))
        case .map: dynamicMap()
        case .pathCompass: pathCompass()
        case .lapTimer: lapTimer()
        case .sectorTimes: sectors()
        case .cornerSpeeds: corners()
        case .clock: clock()
        case .coordinates: coordinates()
        case .dashboard: dashboard()
        case .attitude: attitude()
        case .horizon: horizon()
        case .headingIndicator: headingIndicator()
        case .turnCoordinator: turnCoordinator()
        case .vsi: verticalSpeed()
        case .altimeter: altimeter()
        case .airspeed: airspeed()
        case .windCMG, .windCompass, .headingBearing: directions()
        case .thumbsticks: thumbsticks()
        case .gForce: gForce()
        case .orientation: orientation()
        case .oil: pair("oil temperature", "oil pressure", "OIL")
        case .coolant: pair("coolant temperature", "coolant pressure", "COOLANT")
        case .gears: gears()
        case .heartZones, .powerZones: zones()
        case .sprint, .distanceTimer: run()
        case .text, .dynamicText: words()
        case .image: if let i = e.media?.picture(o.content) { p.image(i, CGRect(x: 0, y: 0, width: w, height: h)) } else { placeholder("photo") }
        case .video: video()
        case .timecode: timecode()
        }
    }
    func placeholder(_ s: String) { p.box(CGRect(x: 0, y: 0, width: w, height: h), 6, shade.opacity(0.8)); p.icon(s, w / 2, h / 2, min(w, h) * 0.4, faint) }
}
