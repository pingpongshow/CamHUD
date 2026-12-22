import CoreGraphics
import Foundation
import GaugeKit
import TelemetryKit

/// An invented map for the documentation's pictures, so they hold no real place and no one else's map.
final class DrawnMap: MapSource, @unchecked Sendable {
    private let image: CGImage, area: WorldRect

    init(around p: Place, metres: Double = 2400) {
        let n = 2400, c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        func colour(_ r: Double, _ g: Double, _ b: Double) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }
        let N = Double(n)
        c.setFillColor(colour(0.90, 0.91, 0.87)); c.fill(CGRect(x: 0, y: 0, width: n, height: n))
        c.setFillColor(colour(0.74, 0.86, 0.68))
        let parks: [(Double, Double, Double, Double)] = [(0.36, 0.52, 0.2, 0.12), (0.55, 0.38, 0.16, 0.1), (0.1, 0.15, 0.22, 0.2), (0.7, 0.68, 0.2, 0.18), (0.42, 0.28, 0.1, 0.12)]
        for (x, y, w, h) in parks { c.addPath(CGPath(roundedRect: CGRect(x: x * N, y: y * N, width: w * N, height: h * N), cornerWidth: 50, cornerHeight: 50, transform: nil)); c.fillPath() }
        c.setLineCap(.round)
        func wave(_ at: Double, _ bend: Double, _ upright: Bool, _ width: Double, _ colour: CGColor) {
            c.setStrokeColor(colour); c.setLineWidth(width)
            for i in 0...120 { let t: Double = Double(i) / 120 * N, swing: Double = sin(t / 260 + at * 20), s: Double = at * N + bend * swing; let q = upright ? CGPoint(x: s, y: t) : CGPoint(x: t, y: s); if i == 0 { c.move(to: q) } else { c.addLine(to: q) } }
            c.strokePath()
        }
        wave(0.44, 60, false, 46, colour(0.62, 0.80, 0.92))
        var roads: [(Double, Bool)] = []
        for i in 0..<14 { let a = Double(i) / 14; roads.append((a + 0.03, true)); roads.append((a + 0.05, false)) }
        for (a, up) in roads { wave(a, 14, up, 13, colour(0.78, 0.78, 0.76)) }
        for (a, up) in roads { wave(a, 14, up, 9, colour(1, 1, 1)) }
        for (a, up) in [(0.53, true), (0.57, false)] { wave(a, 36, up, 22, colour(0.86, 0.66, 0.3)); wave(a, 36, up, 16, colour(1, 0.85, 0.5)) }
        image = c.makeImage()!
        let w = metres * worldPerMetre(at: p.lat), m = worldPoint(p); area = WorldRect(m.x - w / 2, m.y - w / 2, w, w)
    }
    func pictures(_ a: WorldRect, style: MapStyle, pixelsAcross: Double) -> [(CGImage, WorldRect)] { 
        guard style != .none else { return [] }
        // The same drawing again on every side, for gauges that show a wide area.
        var out: [(CGImage, WorldRect)] = []
        for i in -6...6 { for j in -6...6 { let r = WorldRect(area.x + Double(i) * area.w, area.y + Double(j) * area.h, area.w, area.h); if r.intersects(a) { out.append((image, r)) } } }
        return out
    }
    func credit(_ style: MapStyle) -> String { "" }
}
