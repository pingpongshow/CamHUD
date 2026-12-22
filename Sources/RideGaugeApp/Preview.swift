import AVFoundation
import AppKit
import Combine
import GaugeKit
import RenderKit
import SwiftUI

/// The video with live gauges on top. Gauges can be picked, dragged and resized here.
final class PreviewView: NSView {
    let model: AppModel, editable: Bool
    private let stage = CALayer(), video = AVPlayerLayer(), shadeLayer = CALayer(), gaugeLayer = CALayer(), marks = CAShapeLayer(), handles = CAShapeLayer(), guides = CAShapeLayer()
    private var layers: [UUID: CALayer] = [:], link: CADisplayLink?, drawing = false, drawn: (Double, Int, CGSize)?, bag = Set<AnyCancellable>()
    private let queue = DispatchQueue(label: "ridegauge.preview", qos: .userInteractive)
    private enum Drag { case move(CGPoint, Gauge), size(CGPoint, Gauge) }
    private var drag: Drag?, last = CACurrentMediaTime(), drawers: (Drawers, CGSize)?

    init(_ m: AppModel, editable: Bool) {
        model = m; self.editable = editable; super.init(frame: .zero)
        wantsLayer = true; layer?.backgroundColor = NSColor(white: 0.08, alpha: 1).cgColor
        video.player = m.player; stage.masksToBounds = true; stage.backgroundColor = .black
        layer?.addSublayer(stage); for l in [video, shadeLayer, gaugeLayer] as [CALayer] { stage.addSublayer(l) }; for l in [guides, marks, handles] { layer?.addSublayer(l) }
        marks.fillColor = nil; marks.strokeColor = NSColor.controlAccentColor.cgColor; marks.lineWidth = 1.5; handles.fillColor = NSColor.white.cgColor; handles.strokeColor = NSColor.controlAccentColor.cgColor; handles.lineWidth = 1.5
        guides.fillColor = nil; guides.strokeColor = NSColor(white: 1, alpha: 0.35).cgColor; guides.lineWidth = 1
        m.$selection.sink { [weak self] _ in DispatchQueue.main.async { self?.outline() } }.store(in: &bag)
        setAccessibilityElement(true); setAccessibilityRole(.group); setAccessibilityLabel("Video preview with gauges")
    }
    required init?(coder: NSCoder) { nil }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    /// Set when making pictures without a screen, where there's no display refresh to follow.
    static var usesTimer = false
    static var still: CGImage?
    private var timer: Timer?
    override func viewDidMoveToWindow() { link?.invalidate(); link = nil; timer?.invalidate(); timer = nil
        if window != nil, Self.usesTimer { timer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.refresh() } }; return }
        if window != nil { let l = displayLink(target: self, selector: #selector(refresh)); l.preferredFrameRateRange = .init(minimum: 24, maximum: 60, preferred: 60); l.add(to: .main, forMode: .common); link = l } }

    var canvasRect: CGRect {
        let c = model.canvas, b = bounds.insetBy(dx: editable ? 10 : 0, dy: editable ? 10 : 0), k = max(0.001, min(b.width / c.width, b.height / c.height))
        let r = CGRect(x: b.midX - c.width * k / 2, y: b.midY - c.height * k / 2, width: c.width * k, height: c.height * k)
        return window == nil ? r : backingAlignedRect(r, options: .alignAllEdgesNearest)     // on whole screen pixels, or everything looks soft
    }
    private func still(_ f: () -> Void) { CATransaction.begin(); CATransaction.setDisableActions(true); f(); CATransaction.commit() }

    override func layout() {
        super.layout(); let r = canvasRect
        still { stage.frame = r; for l in [video, shadeLayer, gaugeLayer] as [CALayer] { l.frame = stage.bounds } }
        drawn = nil; outline()
    }
    @objc private func refresh() {
        let now = CACurrentMediaTime(); if editable { model.tick(now - last) }; last = now
        let p = model.project, r = canvasRect; guard r.width > 4 else { return }
        still {
            if stage.frame != r { stage.frame = r; for l in [video, shadeLayer, gaugeLayer] as [CALayer] { l.frame = stage.bounds }; outline() }
            let shown = p.export.background == .video && !p.export.format.isTransparent
            if Self.usesTimer { stage.contents = Self.still }
            video.isHidden = !shown; video.videoGravity = p.fill ? .resizeAspectFill : .resizeAspect
            stage.backgroundColor = shown || p.export.format.isTransparent ? (model.loaded.timeline.isBlank ? NSColor(srgbRed: 0.2, green: 0.25, blue: 0.29, alpha: 1).cgColor : .black) : p.export.background == .green ? RGBA(0, 1, 0).cg : p.export.background == .blue ? RGBA(0, 0, 1).cg : .black
            if drawers.map({ $0.0 != p.drawers || $0.1 != r.size }) ?? true { drawers = (p.drawers, r.size)
                shadeLayer.contents = Painter.shade(p.drawers, CGSize(width: 320, height: 180)).flatMap { CIContext().createCGImage($0, from: CGRect(x: 0, y: 0, width: 320, height: 180)) } }
        }
        let scale = Self.usesTimer ? 2 : window?.backingScaleFactor ?? 2, size = CGSize(width: r.width * scale, height: r.height * scale), t = model.time, key = model.redraw
        guard !drawing, drawn == nil || drawn!.0 != t || drawn!.1 != key || drawn!.2 != size else { return }
        drawing = true; drawn = (t, key, size)
        let e = model.environment, gauges = p.gauges
        queue.async { [weak self] in
            var out = [(CGImage, CGRect)?](repeating: nil, count: gauges.count)
            out.withUnsafeMutableBufferPointer { b in nonisolated(unsafe) let o = b; DispatchQueue.concurrentPerform(iterations: gauges.count) { i in autoreleasepool { o[i] = GaugeRenderer.image(gauges[i], e, at: t, canvas: size).map { ($0.image, $0.rect) } } } }
            let made = out
            DispatchQueue.main.async {
                guard let self else { return }; self.drawing = false
                self.still {
                    var used = Set<UUID>()
                    for (i, g) in gauges.enumerated() {
                        used.insert(g.id); let l = self.layers[g.id] ?? { let l = CALayer(); self.gaugeLayer.addSublayer(l); self.layers[g.id] = l; return l }()
                        l.zPosition = CGFloat(i); if let (img, q) = made[i] { l.isHidden = false; l.contents = img; l.contentsScale = scale; l.frame = CGRect(x: q.minX / scale, y: q.minY / scale, width: q.width / scale, height: q.height / scale) } else { l.isHidden = true }
                    }
                    for (k, l) in self.layers where !used.contains(k) { l.removeFromSuperlayer(); self.layers[k] = nil }
                }
                self.outline()
            }
        }
    }

    // MARK: Selection

    private func frame(_ g: Gauge) -> CGRect { let r = canvasRect, f = GaugeRenderer.frame(g, model.environment, at: model.time, canvas: r.size); return f.offsetBy(dx: r.minX, dy: r.minY) }
    private func corners(_ g: Gauge) -> [CGPoint] { let f = frame(g), a = g.rotation * .pi / 180; return [(f.minX, f.minY), (f.maxX, f.minY), (f.maxX, f.maxY), (f.minX, f.maxY)].map { let x = $0.0 - f.midX, y = $0.1 - f.midY; return CGPoint(x: f.midX + x * cos(a) - y * sin(a), y: f.midY + x * sin(a) + y * cos(a)) } }
    private func outline() {
        still {
            let r = canvasRect, p = CGMutablePath()
            if editable, model.showGuides {
                for i in 1...2 { let k = Double(i) / 3; p.move(to: CGPoint(x: r.minX + r.width * k, y: r.minY)); p.addLine(to: CGPoint(x: r.minX + r.width * k, y: r.maxY)); p.move(to: CGPoint(x: r.minX, y: r.minY + r.height * k)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * k)) }
                p.addRect(r.insetBy(dx: r.width * 0.05, dy: r.height * 0.05)); p.addRect(r.insetBy(dx: r.width * 0.1, dy: r.height * 0.1)); p.addEllipse(in: CGRect(x: r.midX - 5, y: r.midY - 5, width: 10, height: 10))
            }
            guides.path = p
            guard editable, let g = model.selected else { marks.path = nil; handles.path = nil; return }
            let c = corners(g), m = CGMutablePath(); m.addLines(between: c); m.closeSubpath()
            if case .move = drag, model.snaps { let f = frame(g); if abs(f.midX - r.midX) < 0.7 { m.move(to: CGPoint(x: r.midX, y: r.minY)); m.addLine(to: CGPoint(x: r.midX, y: r.maxY)) }; if abs(f.midY - r.midY) < 0.7 { m.move(to: CGPoint(x: r.minX, y: r.midY)); m.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } }
            marks.path = m; marks.lineDashPattern = g.locked || g.hidden ? [4, 3] : nil
            let h = CGMutablePath(); if !g.locked { for q in c { h.addEllipse(in: CGRect(x: q.x - 4.5, y: q.y - 4.5, width: 9, height: 9)) } }; handles.path = h
        }
    }
    private func hit(_ q: CGPoint) -> Gauge? {
        model.project.gauges.last { g in guard !g.hidden else { return false }; let f = frame(g), a = -g.rotation * .pi / 180, x = q.x - f.midX, y = q.y - f.midY
            return f.insetBy(dx: -2, dy: -2).contains(CGPoint(x: f.midX + x * cos(a) - y * sin(a), y: f.midY + x * sin(a) + y * cos(a))) && !(g.size > 1 && g.locked) }
    }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self); guard editable else { return }
        let q = convert(e.locationInWindow, from: nil)
        if let g = model.selected, !g.locked, corners(g).contains(where: { hypot($0.x - q.x, $0.y - q.y) < 10 }) { drag = .size(q, g); return }
        let g = hit(q); model.selection = g?.id; if let g { model.panel = .gauge; if !g.locked { drag = .move(q, g) } }
    }
    override func mouseDragged(with e: NSEvent) {
        let q = convert(e.locationInWindow, from: nil), r = canvasRect
        switch drag {
        case .move(let from, let g)?:
            var x = g.x + (q.x - from.x) / r.width, y = g.y + (q.y - from.y) / r.height
            if model.snaps, !e.modifierFlags.contains(.command) { (x, y) = snap(g, x, y, r) }
            model.change("Move gauge", key: "drag\(from)", id: g.id) { $0.x = min(max(x, 0), 1); $0.y = min(max(y, 0), 1) }
        case .size(let from, let g)?:
            let c = CGPoint(x: frame(g).midX, y: frame(g).midY), k = hypot(q.x - c.x, q.y - c.y) / max(hypot(from.x - c.x, from.y - c.y), 1)
            model.change("Resize gauge", key: "size\(from)", id: g.id) { $0.size = min(max(g.size * k, 0.03), 4) }
        case nil: break
        }
        outline()
    }
    override func mouseUp(with e: NSEvent) { drag = nil; outline() }

    /// Lines gauges up with the middle, the safe margins and each other.
    private func snap(_ g: Gauge, _ x: Double, _ y: Double, _ r: CGRect) -> (Double, Double) {
        let f = frame(g), w = f.width / r.width / 2, h = f.height / r.height / 2, others = model.project.gauges.filter { $0.id != g.id && !$0.hidden }.map { ($0, frame($0)) }
        func best(_ v: Double, _ half: Double, _ lines: [Double], _ mids: [Double], _ reach: Double) -> Double {
            var out = v, near = reach
            for l in lines { for d in [l - half, l + half] where abs(d - v) < near { near = abs(d - v); out = d } }; for m in mids where abs(m - v) < near { near = abs(m - v); out = m }
            return out
        }
        return (best(x, w, [0.02, 0.98, 0.05, 0.95] + others.flatMap { [($0.1.minX - r.minX) / r.width, ($0.1.maxX - r.minX) / r.width] }, [0.5] + others.map(\.0.x), 6 / r.width),
                best(y, h, [0.03, 0.97, 0.05, 0.95] + others.flatMap { [($0.1.minY - r.minY) / r.height, ($0.1.maxY - r.minY) / r.height] }, [0.5] + others.map(\.0.y), 6 / r.height))
    }

    override func menu(for e: NSEvent) -> NSMenu? {
        guard editable, let g = hit(convert(e.locationInWindow, from: nil)) else { return nil }; model.selection = g.id
        let m = NSMenu(); func item(_ t: String, _ f: @escaping () -> Void) { let i = ClosureItem(t, f); m.addItem(i) }
        item("Duplicate") { self.model.duplicate() }; item("Bring to Front") { self.model.reorder(.max) }; item("Send to Back") { self.model.reorder(.min) }; m.addItem(.separator())
        item(g.locked ? "Unlock" : "Lock") { self.model.change("Lock gauge") { $0.locked.toggle() } }; item("Hide") { self.model.change("Hide gauge") { $0.hidden = true } }; item("Reset") { self.model.reset() }; m.addItem(.separator()); item("Delete") { self.model.remove() }
        return m
    }
}
final class ClosureItem: NSMenuItem { let f: () -> Void; init(_ t: String, _ f: @escaping () -> Void) { self.f = f; super.init(title: t, action: #selector(go), keyEquivalent: ""); target = self }; required init(coder: NSCoder) { fatalError() }; @objc func go() { f() } }

struct Preview: NSViewRepresentable {
    let model: AppModel; var editable = true
    func makeNSView(context: Context) -> PreviewView { PreviewView(model, editable: editable) }
    func updateNSView(_ v: PreviewView, context: Context) { v.needsLayout = true }
}
