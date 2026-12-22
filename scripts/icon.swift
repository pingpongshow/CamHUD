// Draws the app's icon: a gauge over a winding road. swift scripts/icon.swift <iconset folder>
import AppKit
let out = URL(fileURLWithPath: CommandLine.arguments[1])
func icon(_ n: Int) -> Data {
    let s = CGFloat(n), k = s / 1024, c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
    c.scaleBy(x: k, y: k)
    let box = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -10 * k), blur: 24 * k, color: rgb(0, 0.35)); c.addPath(box); c.setFillColor(rgb(0x12202C)); c.fillPath(); c.restoreGState()
    c.saveGState(); c.addPath(box); c.clip()
    c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: [rgb(0x24506B), rgb(0x0D1822)] as CFArray, locations: nil)!, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
    c.setLineWidth(46); c.setLineCap(.round); c.setStrokeColor(rgb(0x2EC4FF)); c.move(to: CGPoint(x: 300, y: 60)); c.addCurve(to: CGPoint(x: 520, y: 300), control1: CGPoint(x: 360, y: 260), control2: CGPoint(x: 660, y: 130)); c.strokePath(); c.restoreGState()
    let m = CGPoint(x: 512, y: 540); c.setLineCap(.round); c.setLineWidth(70)
    c.setStrokeColor(rgb(0xFFFFFF, 0.18)); c.addArc(center: m, radius: 270, startAngle: .pi * 1.25, endAngle: -.pi * 0.25, clockwise: true); c.strokePath()
    c.setStrokeColor(rgb(0xFF9F1C)); c.addArc(center: m, radius: 270, startAngle: .pi * 1.25, endAngle: .pi * 0.2, clockwise: true); c.strokePath()
    let a = CGFloat.pi * 0.2, t = CGPoint(x: m.x + cos(a) * 190, y: m.y + sin(a) * 190), p = CGMutablePath(); p.move(to: t); p.addLine(to: CGPoint(x: m.x - sin(a) * 30, y: m.y + cos(a) * 30)); p.addLine(to: CGPoint(x: m.x + sin(a) * 30, y: m.y - cos(a) * 30)); p.closeSubpath()
    c.setFillColor(rgb(0xFFFFFF)); c.addPath(p); c.fillPath(); c.fillEllipse(in: CGRect(x: m.x - 46, y: m.y - 46, width: 92, height: 92))
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for b in [16, 32, 128, 256, 512] { try! icon(b).write(to: out.appendingPathComponent("icon_\(b)x\(b).png")); try! icon(b * 2).write(to: out.appendingPathComponent("icon_\(b)x\(b)@2x.png")) }
