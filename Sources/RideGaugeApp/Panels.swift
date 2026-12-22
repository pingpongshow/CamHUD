import AppKit
import GaugeKit
import RenderKit
import SwiftUI
import TelemetryKit

struct DataPanel: View {
    @EnvironmentObject var m: AppModel
    @State private var link = ""
    var body: some View {
        Block("Add data") {
            HStack { Button("Add file\u{2026}") { for u in m.choose(Array(TelemetryFile.dataExtensions), title: "Choose a GPX, FIT, TCX, KML, CSV, NMEA, IGC, VBO, SRT or JSON file.") { Task { await m.addData(u) } } }; Button("Try the demo ride") { m.demo() } }
            Text("Flite ride").font(.callout).padding(.top, 4)
            HStack { TextField("Flite share link", text: $link, prompt: Text("Paste a share link from the Flite app")).labelsHidden().textFieldStyle(.roundedBorder); Button("Get") { m.addFlite(link); link = "" }.disabled(FliteReader.check(link) == nil) }
            Text("Only the ride in your link is fetched, from Flite's own server.").font(.caption).foregroundStyle(.secondary)
        }
        ForEach(m.project.sources) { s in
            if let r = m.loaded.data[s.id], let set = m.environment.sources.first(where: { $0.id == s.id }) { SourceView(s: s, r: r, set: set) }
            else { Block(s.name) { Label("Couldn't be opened.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange); Button("Remove") { m.removeSource(s.id) } } }
        }
    }
}
struct SourceView: View {
    @EnvironmentObject var m: AppModel; @ObservedObject var clock: Playhead
    let s: SourceRef, r: Recording, set: DataSource
    init(s: SourceRef, r: Recording, set: DataSource) { self.s = s; self.r = r; self.set = set; clock = Playhead() }
    private func f<T: Equatable>(_ k: WritableKeyPath<DataFilter, T>, _ d: T) -> Binding<T> { Binding(get: { m.project.sources.first { $0.id == s.id }?.filter[keyPath: k] ?? d }, set: { v in m.edit("Change data filter", key: "filter\(k)") { p in if let i = p.sources.firstIndex(where: { $0.id == s.id }) { p.sources[i].filter[keyPath: k] = v } } }) }
    var body: some View {
        Block(s.name) {
            LabeledContent("Source", value: r.device); LabeledContent("Length", value: clockText(r.duration, tenths: false))
            if let d = r.startDate { LabeledContent("Recorded", value: d.formatted(date: .abbreviated, time: .standard)) }
            LabeledContent("GPS points", value: "\(set.data.track.times.count)")
            ForEach(r.warnings, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout) }
            DisclosureGroup("Recorded streams (\(r.streams.count))") { VStack(alignment: .leading, spacing: 4) { ForEach(r.streams.indices, id: \.self) { i in let k = r.streams[i]; HStack { Text(k.name).lineLimit(1); Spacer(); Text("\(k.count) at \(k.rate.formatted(.number.precision(.fractionLength(0...1)))) Hz").foregroundStyle(.secondary) } } }.font(.callout).padding(.top, 4) }
            DisclosureGroup("Values at the playhead") { LiveValues(set: set, clock: m.playhead).padding(.top, 4) }
            DisclosureGroup("Clean up") { VStack(alignment: .leading, spacing: 8) {
                Stepper("At least \(f(\.minimumSatellites, 0).wrappedValue) satellites", value: f(\.minimumSatellites, 0), in: 0...20)
                Slide(title: "Worst DOP", value: f(\.maximumDOP, 0), range: 0...20, places: 1); Text("0 accepts any. Lower means only accurate points.").font(.caption).foregroundStyle(.secondary)
                Toggle("Only 3D positions", isOn: f(\.needs3DFix, false))
                Slide(title: "Top speed", value: Binding(get: { f(\.maximumSpeed, 0).wrappedValue * 3.6 }, set: { f(\.maximumSpeed, 0).wrappedValue = $0 / 3.6 }), range: 0...500, places: 0); Text("In km/h. Faster readings are ignored. 0 means no limit.").font(.caption).foregroundStyle(.secondary)
                Pick(title: "File's speed is in", value: f(\.speedScale, 1), options: [(1, "As labelled"), (1 / 3.6, "km/h"), (0.44704, "mph"), (0.514444, "knots")])
                ForEach(0..<3) { i in Pick(title: "\(["X", "Y", "Z"][i]) sensor axis", value: Binding(get: { f(\.axes, [1, 2, 3]).wrappedValue[i] }, set: { var a = f(\.axes, [1, 2, 3]).wrappedValue; a[i] = $0; f(\.axes, []).wrappedValue = a }), options: [(1, "X"), (2, "Y"), (3, "Z"), (-1, "X reversed"), (-2, "Y reversed"), (-3, "Z reversed")]) }
            }.padding(.top, 6) }
            HStack { Button("Save GPX\u{2026}") { m.exportData(s.id, gpx: true) }; Button("Save CSV\u{2026}") { m.exportData(s.id, gpx: false) }; Spacer(); if s.kind != .clips { Button("Remove", role: .destructive) { m.removeSource(s.id) } } }.controlSize(.small)
        }
    }
}
struct LiveValues: View {
    @EnvironmentObject var m: AppModel; let set: DataSource; @ObservedObject var clock: Playhead
    var body: some View {
        VStack(alignment: .leading, spacing: 3) { ForEach(set.data.available, id: \.self) { id in let k = Metric.named(id), u = m.project.look.unit(k.quantity, ""), v = set.data.series(id)?.value(at: set.link.data(clock.time))
            HStack { Text(k.title).lineLimit(1); Spacer(); Text(v.map { u.from($0, k.quantity).formatted(.number.precision(.fractionLength(0...2))) + " " + u.symbol } ?? "\u{2013}").monospacedDigit().foregroundStyle(.secondary) } } }.font(.callout)
    }
}

struct SyncPanel: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        Block("About sync") { Text("Camera data is already lined up with its video. A separate log needs to be matched. Drag its graph until the shapes agree, or use a button.").font(.callout).foregroundStyle(.secondary) }
        if m.project.sources.isEmpty { ContentUnavailableView("No data yet", systemImage: "arrow.left.arrow.right", description: Text("Add a clip or a data file first.")).padding(.top, 40) }
        ForEach(m.project.sources) { s in if let d = m.environment.sources.first(where: { $0.id == s.id }) { SyncView(s: s, d: d, clock: m.playhead) } }
    }
}
struct SyncView: View {
    @EnvironmentObject var m: AppModel; let s: SourceRef, d: DataSource; @ObservedObject var clock: Playhead
    @State private var metric = "speed"; @State private var stamp = Date(); @State private var span = 0.0; @State private var start: Double?
    private var others: [DataSource] { m.environment.sources.filter { $0.id != s.id } }
    private func move(_ dt: Double) { m.link(s.id) { $0.offset += dt } }
    var body: some View {
        let L = m.duration, first = d.link.video(0), last = d.link.video(d.data.recording.duration)
        Block(s.name) {
            if !s.syncNote.isEmpty { Label(s.syncNote, systemImage: s.syncNote.hasPrefix("Not") ? "exclamationmark.triangle" : "checkmark.circle").font(.callout).foregroundStyle(s.syncNote.hasPrefix("Not") ? .orange : .secondary) }
            Picker("Graph", selection: $metric) { ForEach(["speed", "alt", "accel total", "heart rate", "bearing", "vertical speed"].filter { d.data.has($0) }, id: \.self) { Text(Metric.named($0).title).tag($0) } }
            graph(L).frame(height: 110).clipShape(RoundedRectangle(cornerRadius: 6))
                .gesture(DragGesture(minimumDistance: 1).onChanged { g in if start == nil { start = s.link.offset }; let k = (span == 0 ? L : span) / 318; m.link(s.id) { $0.offset = start! + g.translation.width * k } }.onEnded { _ in start = nil })
                .accessibilityLabel("Speed graph. Drag to line up.")
            Slide(title: "Graph shows", value: Binding(get: { span == 0 ? L : span }, set: { span = $0 >= L - 0.01 ? 0 : $0 }), range: min(5, L / 2)...max(L, 6), places: 0, suffix: "s")
            if !others.isEmpty { HStack(spacing: 10) { Label("Reference", systemImage: "minus").foregroundStyle(.cyan); Label("This data", systemImage: "minus").foregroundStyle(.orange) }.font(.caption) }
            Maybe(title: "Data starts at", value: Binding(get: { s.link.offset }, set: { v in if let v { m.link(s.id) { $0.offset = v } } }), suffix: "s")
            HStack(spacing: 4) { ForEach([-10.0, -1, -0.1, 0.1, 1, 10], id: \.self) { v in Button((v > 0 ? "+" : "\u{2212}") + abs(v).formatted()) { move(v) } }; Spacer(); Button { move(-1 / m.fps) } label: { Image(systemName: "backward.frame") }.help("One frame earlier").accessibilityLabel("One frame earlier"); Button { move(1 / m.fps) } label: { Image(systemName: "forward.frame") }.help("One frame later").accessibilityLabel("One frame later") }.controlSize(.small)
            Menu("Line up") {
                Button("Match speeds automatically") { m.autoSync(s.id) }.disabled(!others.contains { $0.data.has("speed") })
                if let v = m.loaded.timeline.date ?? others.first?.data.recording.startDate { Button("Match by clock time") { if let r = m.loaded.data[s.id], let l = SyncLink.byClock(r, videoStart: v) { m.link(s.id, note: "Matched by clock time") { $0.offset = l.offset } } else { m.message = "This data has no clock time." } } }
                Divider()
                Button("Start of data at start of video") { m.link(s.id) { $0.offset = 0 } }; Button("End of data at end of video") { m.link(s.id) { $0.offset = L - d.data.recording.duration / $0.rate } }
                Button("Start of data at In point") { m.link(s.id) { $0.offset = m.range.lowerBound } }; Button("End of data at Out point") { m.link(s.id) { $0.offset = m.range.upperBound - d.data.recording.duration / $0.rate } }
                Button("Start of data at playhead") { m.link(s.id) { $0.offset = m.time } }
                ForEach(others, id: \.id) { o in Button("Same as \(o.name)") { m.link(s.id) { $0 = o.link } } }
            }
            Maybe(title: "Data time at playhead", value: Binding(get: { s.link.data(clock.time) }, set: { v in if let v { m.link(s.id) { $0.offset = m.time - v / $0.rate } } }), suffix: "s")
            if let b = d.data.recording.startDate {
                HStack { DatePicker("Clock at playhead", selection: $stamp, displayedComponents: [.date, .hourAndMinute]).controlSize(.small); TextField("Seconds", value: Binding(get: { stamp.timeIntervalSince1970.truncatingRemainder(dividingBy: 60) }, set: { stamp = Date(timeIntervalSince1970: (stamp.timeIntervalSince1970 / 60).rounded(.down) * 60 + min(max($0, 0), 59.999)) }), format: .number.precision(.fractionLength(0...2))).labelsHidden().frame(width: 44); Button("Set") { m.link(s.id) { $0.offset = m.time - stamp.timeIntervalSince(b) / $0.rate } }.controlSize(.small) }
                    .onAppear { stamp = b.addingTimeInterval(d.link.data(m.time)) }
            }
            Slide(title: "Data speed", value: Binding(get: { s.link.rate * 100 }, set: { v in m.link(s.id) { let keep = $0.data(m.time); $0.rate = min(max(v, 1), 10_000) / 100; $0.offset = m.time - keep / $0.rate } }), range: 10...1000, places: 2, suffix: "%")
            HStack { Button("Real time") { m.link(s.id) { let keep = $0.data(m.time); $0.rate = 1; $0.offset = m.time - keep } }; Button("Fit to video") { m.link(s.id) { $0.rate = d.data.recording.duration / L; $0.offset = 0 } }; Button("Fit In to Out") { m.link(s.id) { $0.rate = d.data.recording.duration / (m.range.upperBound - m.range.lowerBound); $0.offset = m.range.lowerBound } } }.controlSize(.small)
            Text("Change the speed only for time-lapse or slow motion video.").font(.caption).foregroundStyle(.secondary)
            if last < 0 || first > L { Label("This data doesn't overlap the video.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout) }
        }
    }
    private func graph(_ L: Double) -> some View {
        Canvas { c, z in
            c.fill(Path(CGRect(origin: .zero, size: z)), with: .color(Color(white: 0.12)))
            let w = span == 0 ? L : min(span, L), a = span == 0 ? 0 : min(max(clock.time - w / 2, 0), L - w)
            for (src, color) in others.prefix(1).map({ ($0, Color.cyan) }) + [(d, Color.orange)] {
                guard let q = src.data.series(metric) else { continue }
                let n = Int(z.width), v = (0...n).map { q.value(at: src.link.data(a + Double($0) / Double(n) * w)) }, all = v.compactMap { $0 }; guard let lo = all.min(), let hi = all.max() else { continue }
                var p = Path(), pen = false
                for (i, x) in v.enumerated() { guard let x else { pen = false; continue }; let y = z.height - 6 - (hi > lo ? (x - lo) / (hi - lo) : 0.5) * (z.height - 12), k = CGPoint(x: Double(i) / Double(n) * z.width, y: y); pen ? p.addLine(to: k) : p.move(to: k); pen = true }
                c.stroke(p, with: .color(color), lineWidth: 1.5)
            }
            let x = (clock.time - a) / w * z.width; c.fill(Path(CGRect(x: x - 0.5, y: 0, width: 1, height: z.height)), with: .color(.white))
        }
    }
}

struct LapsPanel: View {
    @EnvironmentObject var m: AppModel
    private func gate(_ t: Double) -> GateLine? { m.environment.sources.first { $0.data.track.times.count > 1 }.flatMap { s in GateLine(across: s.data, at: s.link.data(t), width: width) } }
    @AppStorage("gate width") private var width = 30.0
    var body: some View {
        Block("Lines") {
            LabeledContent("Finish line", value: m.project.laps.finish == nil ? "Automatic" : "Set by you")
            HStack { Button("Set at playhead") { if let g = gate(m.time) { m.edit("Set finish line") { $0.laps.finish = g } } else { m.message = "There's no GPS position and direction at the playhead." } }; Button("Automatic") { m.edit("Automatic finish line") { $0.laps.finish = nil } }.disabled(m.project.laps.finish == nil) }
            LabeledContent("Sector lines", value: "\(m.project.laps.sectors.count)")
            HStack { Button("Add at playhead") { if let g = gate(m.time) { m.edit("Add sector line") { $0.laps.sectors.append(g) } } else { m.message = "There's no GPS position and direction at the playhead." } }; Button("Remove last") { m.edit("Remove sector line") { _ = $0.laps.sectors.popLast() } }.disabled(m.project.laps.sectors.isEmpty) }
            Slide(title: "Line width", value: $width, range: 5...200, places: 0, suffix: "m"); Slide(title: "Shortest lap", value: m.bind(\.laps.minimumLap), range: 2...300, places: 0, suffix: "s")
            Text("Play to the spot, pause, then set the line. It's drawn across your direction of travel.").font(.caption).foregroundStyle(.secondary)
        }
        if let s = m.environment.sources.first(where: { $0.data.track.times.count > 1 }) {
            let a = s.link.data(m.range.lowerBound), b = s.link.data(m.range.upperBound), laps = Laps(s.data, m.project.laps, within: min(a, b)...max(a, b)), best = laps.laps.map(\.time).min()
            Block("Laps") {
                if laps.laps.isEmpty { Text("No complete laps were found in the selected part.").foregroundStyle(.secondary) }
                ForEach(laps.laps.indices, id: \.self) { i in let l = laps.laps[i]
                    Button { m.jump(s.link.video(l.start)) } label: { VStack(alignment: .leading, spacing: 2) { HStack { Text("Lap \(i + 1)"); Spacer(); Text(String(format: "%d:%05.2f", Int(l.time) / 60, l.time.truncatingRemainder(dividingBy: 60))).monospacedDigit().foregroundStyle(l.time == best ? .green : .primary) }
                        if !l.sectors.isEmpty { let e = [0] + l.sectors + [l.time]; Text(zip(e.dropFirst(), e).enumerated().map { String(format: "S%d %.2f", $0.offset + 1, $0.element.0 - $0.element.1) }.joined(separator: "   ")).font(.caption).foregroundStyle(.secondary) } }.contentShape(Rectangle()) }.buttonStyle(.plain).help("Go to this lap") }
                if !laps.laps.isEmpty { HStack { Button("Use best lap only") { if let k = laps.laps.min(by: { $0.time < $1.time }) { m.edit("Use best lap") { $0.inPoint = max(0, s.link.video(k.start)); $0.outPoint = min(m.duration, s.link.video(k.end)) } } }; Button("Copy times") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(laps.laps.enumerated().map { "\($0.offset + 1)\t\(String(format: "%.3f", $0.element.time))" }.joined(separator: "\n"), forType: .string) } }.controlSize(.small) }
            }
        } else { ContentUnavailableView("No route", systemImage: "flag.checkered", description: Text("Laps need GPS data.")).padding(.top, 40) }
    }
}

struct ProjectPanel: View {
    @EnvironmentObject var m: AppModel
    static let palettes: [(String, Palette)] = [("Amber", Palette()), ("Ocean", Palette(0x2EC4FF, 0xFFB703)), ("Leaf", Palette(0x35D07F, 0x2EC4FF)), ("Rose", Palette(0xFF5C8A, 0x7AA8FF)), ("Violet", Palette(0xA78BFA, 0x34D399)), ("Racing", Palette(0xFF4D3D, 0xFFD23F)), ("Gold", Palette(0xFFD23F, 0x5AA9FF)), ("White", Palette(0xFFFFFF, 0xB8C4D0)), ("Night", Palette(0x7CFFB2, 0x7CFFB2, text: 0x7CFFB2))]
    static let sizes: [(String, Int, Int)] = [("Same as video", 0, 0), ("4K 3840 x 2160", 3840, 2160), ("2.7K 2704 x 1520", 2704, 1520), ("1440p 2560 x 1440", 2560, 1440), ("1080p 1920 x 1080", 1920, 1080), ("720p 1280 x 720", 1280, 720), ("Vertical 1080 x 1920", 1080, 1920), ("Vertical 4K 2160 x 3840", 2160, 3840), ("Square 1080 x 1080", 1080, 1080), ("Portrait 1080 x 1350", 1080, 1350)]
    var body: some View {
        Block("Picture") {
            Picker("Size", selection: Binding(get: { Self.sizes.first { $0.1 == m.project.width && $0.2 == m.project.height }?.0 ?? "Custom" }, set: { n in if let s = Self.sizes.first(where: { $0.0 == n }) { m.edit("Change size") { $0.width = s.1; $0.height = s.2 } } else { m.edit("Change size") { $0.width = Int(m.canvas.width) + ($0.width == 0 ? 2 : 0); $0.height = Int(m.canvas.height) } } })) { ForEach(Self.sizes, id: \.0) { Text($0.0) }; Text("Custom").tag("Custom") }
            if m.project.width > 0 { HStack { Text("Custom size"); Spacer(); TextField("Width", value: Binding(get: { m.project.width }, set: { v in m.edit("Change size") { $0.width = min(max(v, 16), 8192) } }), format: .number.grouping(.never)).frame(width: 64); Text("x"); TextField("Height", value: Binding(get: { m.project.height }, set: { v in m.edit("Change size") { $0.height = min(max(v, 16), 8192) } }), format: .number.grouping(.never)).frame(width: 64) }.textFieldStyle(.roundedBorder).labelsHidden() }
            Pick(title: "Frame rate", value: m.bind(\.fps), options: [(0, "Same as video"), (24000.0 / 1001, "23.976"), (24, "24"), (25, "25"), (30000.0 / 1001, "29.97"), (30, "30"), (50, "50"), (60000.0 / 1001, "59.94"), (60, "60"), (120000.0 / 1001, "119.88"), (120, "120")])
            Pick(title: "Video", value: m.bind(\.fill), options: [(false, "Fit inside"), (true, "Fill and crop")])
            if m.loaded.timeline.isBlank { Slide(title: "Length", value: m.bind(\.blankSeconds), range: 1...7200, places: 1, suffix: "s") }
        }
        Block("Units") {
            Picker("Units", selection: Binding(get: { m.project.look.units }, set: { v in m.edit("Change units") { $0.look.units = v; $0.look.unitChoice = [:] } })) { Text("Metric").tag(UnitSystem.metric); Text("Imperial").tag(UnitSystem.imperial); Text("Nautical").tag(UnitSystem.nautical) }.pickerStyle(.segmented).labelsHidden()
            DisclosureGroup("Each measurement") { VStack { ForEach(Quantity.allCases.filter { $0.units.count > 1 }, id: \.self) { q in Picker(q.rawValue.reduce(into: "") { $0 += $1.isUppercase ? " " + $1.lowercased() : String($1) }.capitalized(with: nil), selection: Binding(get: { m.project.look.unit(q, "").symbol }, set: { v in m.edit("Change units") { $0.look.unitChoice[q.rawValue] = v } })) { ForEach(q.units, id: \.symbol) { Text($0.symbol).tag($0.symbol) } } } }.padding(.top, 6) }
            Picker("Clock zone", selection: m.bind(\.zoneMinutes)) { Text("This Mac's").tag(Int?.none); ForEach(Array(stride(from: -720, through: 840, by: 30)) + [345, 525, 765], id: \.self) { z in Text(String(format: "UTC%@%d:%02d", z < 0 ? "\u{2212}" : "+", abs(z) / 60, abs(z) % 60)).tag(Int?.some(z)) } }
        }
        Block("Colours and text") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) { ForEach(Self.palettes, id: \.0) { k in Button { m.edit("Use \(k.0) colours") { $0.look.palette = k.1 } } label: { HStack(spacing: 4) { Circle().fill(Color(cgColor: k.1.main.cg)).frame(width: 11); Circle().fill(Color(cgColor: k.1.path.cg)).frame(width: 11); Text(k.0).font(.caption) }.frame(maxWidth: .infinity) }.controlSize(.small) } }
            Paint(title: "Main", color: m.bind(\.look.palette.main)); Paint(title: "Route", color: m.bind(\.look.palette.path)); Paint(title: "Text", color: m.bind(\.look.palette.text)); Paint(title: "High", color: m.bind(\.look.palette.up)); Paint(title: "Low", color: m.bind(\.look.palette.down)); Paint(title: "Background", color: m.bind(\.look.palette.shade))
            Picker("Font", selection: m.bind(\.look.font)) { Text("System").tag(""); ForEach(NSFontManager.shared.availableFontFamilies, id: \.self) { Text($0).tag($0) } }
            Slide(title: "Shadow", value: m.bind(\.look.shadow), range: 0...1); Slide(title: "Text outline", value: m.bind(\.look.textBorder), range: 0...3)
        }
        Block("Picture adjustments", open: false) {
            Slide(title: "Exposure", value: m.bind(\.grade.exposure), range: -3...3); Slide(title: "Contrast", value: m.bind(\.grade.contrast), range: 0.5...1.8); Slide(title: "Saturation", value: m.bind(\.grade.saturation), range: 0...2); Slide(title: "Warmth", value: m.bind(\.grade.warmth), range: -1...1); Slide(title: "Highlights", value: m.bind(\.grade.highlights), range: -1...0); Slide(title: "Shadows", value: m.bind(\.grade.shadows), range: -1...1)
            Button("Reset") { m.edit("Reset picture") { $0.grade = Grade() } }.disabled(m.project.grade.isNeutral)
        }
        Block("Shaded edges", open: false) {
            Slide(title: "Top", value: m.bind(\.drawers.top), range: 0...0.5); Slide(title: "Bottom", value: m.bind(\.drawers.bottom), range: 0...0.5); Slide(title: "Left", value: m.bind(\.drawers.left), range: 0...0.5); Slide(title: "Right", value: m.bind(\.drawers.right), range: 0...0.5); Paint(title: "Colour", color: m.bind(\.drawers.color)); Toggle("Soft edge", isOn: m.bind(\.drawers.soft))
        }
        Block("Sound", open: false) {
            Slide(title: "Clip volume", value: m.bind(\.sound.clipVolume), range: 0...1)
            HStack { Text(m.project.sound.path.isEmpty ? "No music" : (m.project.sound.path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary); Spacer(); if !m.project.sound.path.isEmpty { Button("Remove") { m.edit("Remove music") { $0.sound.path = "" } } }; Button("Choose\u{2026}") { if let u = m.choose(["mp3", "m4a", "wav", "aiff", "aac"], many: false, title: "Choose music.").first { m.edit("Add music") { $0.sound.path = u.path } } } }
            if !m.project.sound.path.isEmpty { Slide(title: "Music volume", value: m.bind(\.sound.volume), range: 0...1); Toggle("Repeat to the end", isOn: m.bind(\.sound.loop)); Text("Music is added when you export. It isn't played in the preview.").font(.caption).foregroundStyle(.secondary) }
        }
        Block("Rider and wind", open: false) {
            Stepper("Age: \(m.project.rider.age)", value: m.bind(\.rider.age), in: 5...110); Stepper("Highest heart rate: \(m.project.rider.maxHeartRate == 0 ? "\(Int(m.project.rider.topHeartRate)) (from age)" : "\(m.project.rider.maxHeartRate)")", value: m.bind(\.rider.maxHeartRate), in: 0...230)
            Slide(title: "Threshold W", value: m.bind(\.rider.thresholdPower), range: 50...600, places: 0); Slide(title: "Weight kg", value: m.bind(\.rider.bodyWeight), range: 20...200, places: 1)
            Maybe(title: "Wind from", value: m.bind(\.rider.windFrom), prompt: "From data", suffix: "\u{B0}"); Maybe(title: "Wind speed", value: m.bind(\.rider.windSpeed), prompt: "From data", suffix: "m/s")
            Maybe(title: "Target latitude", value: Binding(get: { m.project.rider.target?.lat }, set: { v in m.edit("Set target") { p in p.rider.target = v.map { Place($0, p.rider.target?.lon ?? 0) } } }), prompt: "None"); Maybe(title: "Target longitude", value: Binding(get: { m.project.rider.target?.lon }, set: { v in m.edit("Set target") { p in p.rider.target = v.map { Place(p.rider.target?.lat ?? 0, $0) } } }), prompt: "None")
        }
        Block("360 video", open: false) {
            Toggle("Place gauges inside a 360 video", isOn: m.bind(\.panorama.enabled)); Text("For stitched, wide 2:1 video. Gauges float on a screen in front of the viewer. The placement shows in screenshots and exports.").font(.caption).foregroundStyle(.secondary)
            if m.project.panorama.enabled { Slide(title: "Left or right", value: m.bind(\.panorama.yaw), range: -180...180, places: 0, suffix: "\u{B0}"); Slide(title: "Up or down", value: m.bind(\.panorama.pitch), range: -80...80, places: 0, suffix: "\u{B0}"); Slide(title: "Screen width", value: m.bind(\.panorama.width), range: 20...140, places: 0, suffix: "\u{B0}") }
        }
        Block("Custom map", open: false) {
            TextField("Address", text: m.bind(\.tileAddress), prompt: Text("https://example.com/{z}/{x}/{y}.png")).textFieldStyle(.roundedBorder).labelsHidden(); TextField("Credit", text: m.bind(\.tileCredit), prompt: Text("Credit the map's maker asks for")).textFieldStyle(.roundedBorder).labelsHidden()
            Text("Use a service that allows this. Your route's area is sent to it.").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct ExportPanel: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        let x = m.project.export
        Block("Export") {
            Pick(title: "Format", value: m.bind(\.export.format), options: ExportSettings.Format.allCases.map { ($0, $0.title) })
            if x.format.isTransparent { Text("Gauges only, with a see-through background, to place over your video in an editor.").font(.caption).foregroundStyle(.secondary) }
            else { Pick(title: "Behind gauges", value: m.bind(\.export.background), options: [(.video, "The video"), (.green, "Green"), (.blue, "Blue"), (.black, "Black")]); Slide(title: "Mbit/s", value: m.bind(\.export.megabits), range: 0...200, places: 0); Text(x.megabits == 0 ? "0 keeps quality close to the original." : "Higher is better quality and a larger file.").font(.caption).foregroundStyle(.secondary); Toggle("Sound", isOn: m.bind(\.export.audio)) }
            Pick(title: "Gauge updates", value: m.bind(\.export.gaugeStep), options: [(1, "Every frame"), (2, "Every 2nd frame"), (4, "Every 4th frame"), (8, "Every 8th frame")])
            if x.format != .png { Toggle("Timecode track (.mov)", isOn: m.bind(\.export.timecode)) }
            LabeledContent("Will export", value: "\(Int(m.canvas.width)) x \(Int(m.canvas.height)), \(m.fps.formatted(.number.precision(.fractionLength(0...3)))) fps, \(clockText(m.range.upperBound - m.range.lowerBound))")
            HStack { Button("Export\u{2026}") { m.export() }.buttonStyle(.borderedProminent); Button("Many clips\u{2026}") { m.batch() }.help("Use this layout on many clips") }
            HStack { Button("Save picture\u{2026}") { m.screenshot() }; Button("Save gauges only\u{2026}") { m.screenshot(transparent: true) } }.controlSize(.small)
        }
        if !m.jobs.isEmpty { Block("Exports") { ForEach(m.jobs) { j in VStack(alignment: .leading, spacing: 4) {
            HStack { Text(j.name).lineLimit(1).truncationMode(.middle); Spacer()
                switch j.state {
                case .waiting, .running: Button { j.cancel.cancel(); if j.state == .waiting { m.jobs.removeAll { $0.id == j.id } } } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless).accessibilityLabel("Cancel")
                case .done: Button("Show") { NSWorkspace.shared.activateFileViewerSelecting([j.url]) }.controlSize(.small)
                case .failed: Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange) } }
            switch j.state { case .waiting: Text("Waiting").font(.caption).foregroundStyle(.secondary); case .running(let v): ProgressView(value: v); case .done(let s), .failed(let s): Text(s).font(.caption).foregroundStyle(.secondary) }
        } }; Button("Clear finished") { m.jobs.removeAll { switch $0.state { case .done, .failed: true; default: false } } }.controlSize(.small) } }
    }
}
