import AppKit
import GaugeKit
import RenderKit
import SwiftUI
import TelemetryKit

/// Small pictures of gauges, drawn on a sample ride.
@MainActor enum Thumbs {
    private static let kept = NSCache<NSString, NSImage>()
    static func image(_ g: Gauge, key: String, _ box: CGSize) -> NSImage {
        if let i = kept.object(forKey: key as NSString) { return i }
        var q = g; q.x = 0.5; q.y = 0.5; q.opacity = 1; q.hidden = false; q.rotation = 0; q.visible = TrimRange(); q.source = nil; q.size = 1; if q.metric.isEmpty { q.metric = "battery" }
        q.options.mapStyle = .none
        let e = OptionProbe.sample, f = GaugeRenderer.frame(q, e, at: 60, canvas: CGSize(width: 1000, height: 1000)), k = min(box.width * 3.8 / f.width, box.height * 3.8 / f.height)
        q.size = k; let canvas = CGSize(width: 1000, height: 1000)
        let i = GaugeRenderer.image(q, e, at: 60, canvas: canvas).map { NSImage(cgImage: $0.image, size: CGSize(width: Double($0.image.width) / 4, height: Double($0.image.height) / 4)) } ?? NSImage(size: box)
        kept.setObject(i, forKey: key as NSString); return i
    }
    static func layout(_ p: Preset) -> NSImage {
        if let i = kept.object(forKey: "layout \(p.name)" as NSString) { return i }
        let W = 1280, H = 720; var q = Project(); p.apply(to: &q)
        let c = GaugeRenderer.canvas(W, H)!
        c.setFillColor(CGColor(srgbRed: 0.24, green: 0.31, blue: 0.36, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: W, height: H)); c.translateBy(x: 0, y: CGFloat(H)); c.scaleBy(x: 1, y: -1)
        let s = OptionProbe.sample, e = GaugeEnvironment(sources: s.sources, look: q.look, laps: s.laps, range: s.range)
        for var g in q.gauges { g.options.mapStyle = .none; GaugeRenderer.draw(g, e, at: 60, in: c, canvas: CGSize(width: W, height: H)) }
        let i = NSImage(cgImage: c.makeImage()!, size: CGSize(width: W / 2, height: H / 2)); kept.setObject(i, forKey: "layout \(p.name)" as NSString); return i
    }
}

struct Slide: View {
    let title: String; @Binding var value: Double; let range: ClosedRange<Double>; var places = 2; var suffix = ""
    var body: some View {
        HStack(spacing: 8) {
            Text(title).frame(width: 96, alignment: .leading).lineLimit(1).minimumScaleFactor(0.8)
            Slider(value: Binding(get: { min(max(value, range.lowerBound), range.upperBound) }, set: { value = $0 }), in: range).controlSize(.small).accessibilityLabel(title)
            TextField(title, value: $value, format: .number.precision(.fractionLength(0...places))).labelsHidden().textFieldStyle(.roundedBorder).frame(width: 56).multilineTextAlignment(.trailing)
            if !suffix.isEmpty { Text(suffix).foregroundStyle(.secondary).frame(width: 18, alignment: .leading) }
        }
    }
}
/// A number that can be left empty for automatic.
struct Maybe: View {
    let title: String; @Binding var value: Double?; var prompt = "Auto"; var suffix = ""
    @State private var text = ""; @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 8) {
            Text(title); Spacer()
            TextField(title, text: $text, prompt: Text(prompt)).labelsHidden().textFieldStyle(.roundedBorder).frame(width: 90).multilineTextAlignment(.trailing).focused($focused)
                .onAppear(perform: show).onChange(of: value) { if !focused { show() } }.onChange(of: focused) { if !focused { commit() } }.onSubmit(commit)
            if !suffix.isEmpty { Text(suffix).foregroundStyle(.secondary) }
        }
    }
    private func show() { text = value.map { $0.formatted(.number.grouping(.never).precision(.fractionLength(0...3))) } ?? "" }
    private func commit() { let t = text.trimmingCharacters(in: .whitespaces); if t.isEmpty { value = nil } else if let v = (try? Double(t, format: .number)) ?? Double(t), v.isFinite { value = v }; show() }
}
struct Paint: View {
    let title: String; @Binding var color: RGBA; var reset: (() -> Void)?
    var body: some View {
        HStack {
            Text(title); Spacer()
            if let reset { Button(action: reset) { Image(systemName: "arrow.uturn.backward") }.buttonStyle(.borderless).help("Use the project colour").accessibilityLabel("Use the project colour for \(title)") }
            ColorPicker(title, selection: Binding(get: { color.cg }, set: { c in if let k = c.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components, k.count == 4 { color = RGBA(k[0], k[1], k[2], k[3]) } })).labelsHidden()
        }
    }
}
struct Pick<T: Hashable>: View {
    let title: String; @Binding var value: T; let options: [(T, String)]
    var body: some View { Picker(title, selection: $value) { ForEach(options.indices, id: \.self) { Text(options[$0].1).tag(options[$0].0) } } }
}
struct Block<C: View>: View {
    let title: String; @ViewBuilder let content: C
    @AppStorage private var open: Bool
    init(_ title: String, open: Bool = true, @ViewBuilder content: () -> C) { self.title = title; self.content = content(); _open = AppStorage(wrappedValue: open, "open " + title) }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Button { open.toggle() } label: { HStack { Text(title).font(.headline); Spacer(); Image(systemName: open ? "chevron.down" : "chevron.right").foregroundStyle(.secondary).font(.caption) }.contentShape(Rectangle()) }.buttonStyle(.plain)
            if open { content }
        }.padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
        Divider()
    }
}
func clockText(_ t: Double, tenths: Bool = true) -> String {
    let s = abs(t), h = Int(s) / 3600, m = Int(s) / 60 % 60, r = s.truncatingRemainder(dividingBy: 60), sign = t < 0 ? "-" : ""
    let sec = tenths ? String(format: "%04.1f", min(r, 59.94)) : String(format: "%02d", Int(r))
    return sign + (h > 0 ? "\(h):" + String(format: "%02d", m) : "\(m)") + ":" + sec
}
