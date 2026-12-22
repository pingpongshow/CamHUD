import CoreGraphics
import Foundation
import GaugeKit
import RenderKit
import TelemetryKit

/// Writes docs/gauges.md and its pictures from the gauges themselves: camhud reference <docs folder>
enum Reference {
    static let words: [GaugeOption: String] = [.text: "text and size", .textPlace: "text place", .label: "label", .labelText: "label text", .symbol: "choose icon", .ticks: "ticks", .tickNumbers: "tick numbers", .tickFill: "colour up to value", .tickLength: "tick length", .tickThickness: "tick thickness", .tickCount: "number of steps", .roundCaps: "round ends", .adaptive: "colour follows value", .warnAbove: "warn above", .minimum: "lowest", .maximum: "highest", .relative: "from lowest value", .reversed: "reverse", .threshold: "on from", .onText: "on text", .offText: "off text", .seconds: "graph length", .pathWidth: "line width", .markerSize: "marker size", .colorBy: "colour line by data", .mapStyle: "map", .mapOpacity: "map opacity", .square: "square frame", .trackUp: "turn with travel", .zoom: "distance shown", .showAll: "route ahead", .clock: "what it shows", .clockSource: "clock source", .clockFormat: "format", .target: "target", .content: "text or file", .alignment: "alignment", .motion: "movement", .motionFrom: "movement start", .motionTo: "movement end", .mediaOffset: "start time", .aspect: "shape", .mainColor: "main colour", .pathColor: "route colour", .textColor: "text colour", .upColor: "high colour", .downColor: "low colour", .shadeColor: "background colour", .dataRange: "part of the data"]
    static func settings(_ g: Gauge) -> String { let s = OptionProbe.options(for: g); return GaugeOption.allCases.filter(s.contains).map { words[$0] ?? $0.rawValue }.joined(separator: ", ") }

    static func sheet(_ list: [(String, Gauge)], _ e: GaugeEnvironment, to file: URL) throws {
        let across = 5, u = 2.0, cell = CGSize(width: 260 * u, height: 190 * u), W = across * Int(cell.width), H = (list.count + across - 1) / across * Int(cell.height)
        guard let c = GaugeRenderer.canvas(W, H) else { return }
        c.setFillColor(CGColor(srgbRed: 0.27, green: 0.35, blue: 0.4, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: W, height: H)); c.translateBy(x: 0, y: Double(H)); c.scaleBy(x: 1, y: -1)
        let size = CGSize(width: W, height: H)
        for (i, (name, g)) in list.enumerated() {
            var g = g; g.size = 1; g.opacity = 1; g.x = (Double(i % across) + 0.5) * cell.width / size.width; g.y = (Double(i / across) * cell.height + 80 * u) / size.height
            let f = GaugeRenderer.frame(g, e, at: 60, canvas: size); g.size = min(220 * u / f.width, 136 * u / f.height); GaugeRenderer.draw(g, e, at: 60, in: c, canvas: size)
            var t = Gauge(); t.form = .text; t.options.content = name; t.options.backdrop = false; t.x = g.x; t.y = (Double(i / across) * cell.height + 171 * u) / size.height; t.size = 1; t.size = min(22 * u / GaugeRenderer.frame(t, e, at: 60, canvas: size).height, 250 * u / GaugeRenderer.frame(t, e, at: 60, canvas: size).width); GaugeRenderer.draw(t, e, at: 60, in: c, canvas: size)
        }
        let out = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!; out.draw(c.makeImage()!, in: CGRect(origin: .zero, size: size)); try Exporter.png(out.makeImage()!, to: file)
    }

    static func write(_ docs: URL) throws {
        let o = OptionProbe.sample, map = DrawnMap(around: Place(46.2, 7.3)), e = GaugeEnvironment(sources: o.sources, laps: o.laps, range: o.range, map: map, media: o.media), images = docs.appendingPathComponent("images"); try FileManager.default.createDirectory(at: images, withIntermediateDirectories: true)
        func file(_ s: String) -> String { s.lowercased().map { $0.isLetter || $0.isNumber ? String($0) : "-" }.joined() }
        var x = """
        # Gauges, styles and settings

        This page is written by the program itself (`scripts/docs.sh`), so it always matches what the app does. A setting is listed only when changing it was seen to change that gauge.

        Every gauge also has: name, position, size, rotation, opacity, lock, hide, layer order, when it appears, fade in and out, and which data file it uses.

        ## Styles

        Any gauge that shows one measurement can use any of these \(GaugeStyle.allCases.count) styles.

        ![All styles](images/all-styles.png)

        | Style | Settings |
        |---|---|

        """
        func styled(_ s: GaugeStyle) -> Gauge { var g = Gauge(); g.style = s; if s == .tilt || s == .positiveNegative { g.metric = "gps lean" }; if s == .compass || s == .protractor { g.metric = "bearing" }; return g }
        try sheet(GaugeStyle.allCases.map { ($0.title, styled($0)) }, e, to: images.appendingPathComponent("all-styles.png"))
        for s in GaugeStyle.allCases { x += "| \(s.title) | \(settings(styled(s))) |\n" }
        x += "\n## Gauges\n\nThere are \(GaugeType.all.count), in \(GaugeType.groups.count) groups.\n"
        for g in GaugeType.groups {
            let list = GaugeType.all.filter { $0.group == g }.map { t -> (String, Gauge) in var q = t.make(); if q.metric.isEmpty { q.metric = "battery" }; if q.form == .image || q.form == .video { q.options.content = "x" }; return (t.name, q) }
            try sheet(list, e, to: images.appendingPathComponent("gauges-\(file(g)).png"))
            x += "\n### \(g)\n\n![\(g)](images/gauges-\(file(g)).png)\n\n| Gauge | Starts as | Settings |\n|---|---|---|\n"
            for (n, q) in list { x += "| \(n) | \(q.form == .value ? q.style.title : "Its own design") | \(settings(q)) |\n" }
        }
        x += "\n## Measurements\n\nEach can be shown by any one-measurement gauge, with these units.\n\n| Measurement | Units |\n|---|---|\n"
        for m in Metric.all { let u = m.quantity.units.map(\.symbol).filter { !$0.isEmpty }; x += "| \(m.title) | \(u.isEmpty ? "none" : u.joined(separator: ", ")) |\n" }
        try x.write(to: docs.appendingPathComponent("gauges.md"), atomically: true, encoding: .utf8)
        var y = "# Ready-made layouts\n\nChoose **Layouts** in the toolbar. A layout replaces your gauges, and you can undo it. Gauges your data can't fill are hidden, not removed.\n\n| Layout | For |\n|---|---|\n"
        for p in Preset.all { y += "| [\(p.name)](#\(p.name.lowercased().replacingOccurrences(of: " ", with: "-"))) | \(p.about) |\n" }
        y += "\n![Layouts](images/layouts.png)\n\n## Your own layouts\n\nArrange the gauges, open **Layouts**, type a name and choose **Save current**. A saved layout holds the gauges, colours, units and shaded edges. It doesn't hold your files, or times that belong to one clip. Saved layouts are in `~/Library/Application Support/CamHUD/Patterns`; copy a `.pattern` file to share one, and drop it on the window to use it.\n"
        y += "\n## Pictures of every layout\n\nDrawn on black with an invented ride and map, so you can see the gauges clearly. On your video, the black is your footage.\n"
        for p in Preset.all {
            var q = Project(); p.apply(to: &q); q.export.background = .black; let name = "layout-\(file(p.name)).png"
            let env = GaugeEnvironment(sources: o.sources, look: q.look, laps: o.laps, range: o.range, map: map, media: o.media)
            try Exporter.png(Exporter.still(q, env, size: CGSize(width: 1600, height: 900), at: 148), to: images.appendingPathComponent(name))
            y += "\n### \(p.name)\n\n\(p.about).\n\n![\(p.name)](images/\(name))\n"
        }
        try y.write(to: docs.appendingPathComponent("layouts.md"), atomically: true, encoding: .utf8)
        print("Wrote \(GaugeType.all.count) gauges, \(GaugeStyle.allCases.count) styles, \(Preset.all.count) layouts")
    }
}
