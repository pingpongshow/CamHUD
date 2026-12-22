import CoreGraphics
import CoreText
import Foundation

public enum SpeedUnit: String, CaseIterable, Sendable {
    case kmh, mph, kn, ms
    public var label: String { ["kmh": "km/h", "mph": "mph", "kn": "kn", "ms": "m/s"][rawValue]! }
    /// Multiply metres per second by this.
    public var factor: Double {
        switch self { case .kmh: 3.6; case .mph: 2.2369362920544; case .kn: 1.9438444924406; case .ms: 1 }
    }
}

public struct RGBA: Equatable, Sendable {
    public var r, g, b, a: Double
    public init(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) { self.r = r; self.g = g; self.b = b; self.a = a }
    var cg: CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
}

/// An open arc that fills with the value, with the number in the middle.
/// Drawing depends only on the settings and the value, so preview and export always match.
public struct ArcGauge: Sendable {
    public var label: String
    public var maximum: Double
    public var decimals = 0
    /// Centre as a fraction of the picture, from the top left.
    public var center = CGPoint(x: 0.12, y: 0.80)
    /// Diameter as a fraction of picture height.
    public var size = 0.26
    public var accent = RGBA(1.0, 0.62, 0.11)
    public var text = RGBA(1, 1, 1)

    public init(label: String, maximum: Double) { self.label = label; self.maximum = max(maximum, 1) }

    private static let sweep = Double.pi * 1.4
    private static let start = Double.pi / 2 + sweep / 2     // left end; angles fall clockwise

    /// A round full-scale value a little above the highest reading, so the arc uses its range.
    public static func niceMaximum(_ peak: Double) -> Double {
        let target = max(peak * 1.1, 5)
        let p = pow(10, floor(log10(target)))
        return [1, 1.2, 1.5, 2, 3, 4, 5, 6, 8, 10].map { $0 * p }.first { $0 >= target } ?? 10 * p
    }

    /// Pixel rectangle on a canvas, origin at the bottom left. Kept inside the picture.
    public func frame(in canvas: CGSize) -> CGRect {
        let d = min((size * canvas.height).rounded(), canvas.width, canvas.height)
        let x = (center.x * canvas.width - d / 2).rounded(), y = ((1 - center.y) * canvas.height - d / 2).rounded()
        return CGRect(x: min(max(x, 0), canvas.width - d), y: min(max(y, 0), canvas.height - d), width: d, height: d)
    }

    /// Draws into a square with its origin at the context's origin. `value` nil means no reliable data.
    public func draw(_ value: Double?, in c: CGContext, diameter d: CGFloat) {
        let mid = CGPoint(x: d / 2, y: d / 2), radius = d * 0.40, width = d * 0.055
        c.saveGState(); defer { c.restoreGState() }

        c.setFillColor(CGColor(srgbRed: 0.04, green: 0.06, blue: 0.09, alpha: 0.45))
        c.fillEllipse(in: CGRect(x: d * 0.02, y: d * 0.02, width: d * 0.96, height: d * 0.96))

        c.setLineCap(.round); c.setLineWidth(width)
        c.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: value == nil ? 0.12 : 0.22))
        c.addArc(center: mid, radius: radius, startAngle: Self.start, endAngle: Self.start - Self.sweep, clockwise: true)
        c.strokePath()

        if let value {
            let f = min(max(value / maximum, 0), 1)
            if f > 0.002 {
                c.setStrokeColor(accent.cg)
                c.addArc(center: mid, radius: radius, startAngle: Self.start, endAngle: Self.start - Self.sweep * f, clockwise: true)
                c.strokePath()
            }
        }

        let number = value.map { String(format: "%.\(decimals)f", abs($0) < 0.5 && decimals == 0 ? 0 : $0) } ?? "--"
        text(number, size: d * 0.27, weight: 0.4, color: text.cg, at: CGPoint(x: mid.x, y: mid.y - d * 0.085), fit: d * 0.62, c)
        text(value == nil ? "no signal" : label, size: d * 0.085, weight: 0.23, color: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.8),
             at: CGPoint(x: mid.x, y: mid.y - d * 0.21), fit: d * 0.5, c)
        if value != nil {
            let y = mid.y + sin(Self.start) * radius - d * 0.095
            for (s, x) in [("0", mid.x + cos(Self.start) * radius), (String(format: "%g", maximum), mid.x - cos(Self.start) * radius)] {
                text(s, size: d * 0.06, weight: 0, color: CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.7), at: CGPoint(x: x, y: y), fit: d * 0.2, c)
            }
        }
    }

    /// Centred on `at.x` with its baseline at `at.y`. Digits share one width so the number doesn't jitter.
    private func text(_ s: String, size: CGFloat, weight: CGFloat, color: CGColor, at: CGPoint, fit: CGFloat, _ c: CGContext) {
        let base = CTFontCreateUIFontForLanguage(.system, size, nil)!
        let attributes: [CFString: Any] = [
            kCTFontTraitsAttribute: [kCTFontWeightTrait: weight],
            kCTFontFeatureSettingsAttribute: [[kCTFontFeatureTypeIdentifierKey: kNumberSpacingType,
                                              kCTFontFeatureSelectorIdentifierKey: kMonospacedNumbersSelector]],
        ]
        let font = CTFontCreateCopyWithAttributes(base, size, nil, CTFontDescriptorCreateWithAttributes(attributes as CFDictionary))
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]))
        let w = CTLineGetTypographicBounds(line, nil, nil, nil), k = min(1, fit / max(w, 1))
        c.saveGState()
        c.translateBy(x: at.x - w * k / 2, y: at.y); c.scaleBy(x: k, y: k)
        c.textMatrix = .identity; c.textPosition = .zero
        CTLineDraw(line, c)
        c.restoreGState()
    }
}
