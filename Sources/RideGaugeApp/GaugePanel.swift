import AppKit
import GaugeKit
import RenderKit
import SwiftUI
import TelemetryKit

struct GaugePanel: View {
    @EnvironmentObject var m: AppModel
    @State private var styles = false
    private func o<T: Equatable>(_ k: WritableKeyPath<GaugeOptions, T>, _ d: T) -> Binding<T> { m.bindGauge((\Gauge.options).appending(path: k), d) }

    var body: some View {
        if let g = m.selected { panel(g, OptionProbe.options(for: g)) }
        else { ContentUnavailableView("No gauge selected", systemImage: "gauge.with.dots.needle.50percent", description: Text("Click a gauge in the picture or the list, or add one.")).padding(.top, 60) }
    }

    @ViewBuilder private func panel(_ g: Gauge, _ on: Set<GaugeOption>) -> some View {
        let q = Metric.named(g.metric).quantity, d = GaugeOptions()
        Block("Gauge") {
            TextField("Name", text: m.bindGauge(\.name, "")).textFieldStyle(.roundedBorder)
            if g.form == .value {
                let have = m.environment.sources.flatMap(\.data.available)
                Picker("Shows", selection: Binding(get: { g.metric }, set: { v in m.change("Change measurement") { if $0.name == Metric.named($0.metric).title || $0.name == "Custom data" { $0.name = Metric.named(v).title }; $0.metric = v; $0.options.unit = ""; $0.options.minimum = nil; $0.options.maximum = nil } })) {
                    if !have.isEmpty { Section("In your data") { ForEach(Array(NSOrderedSet(array: have)) as! [String], id: \.self) { Text(Metric.named($0).title).tag($0) } } }
                    Section("Not in your data") { ForEach(Metric.all.filter { !have.contains($0.id) }) { Text($0.title).tag($0.id) } }
                    if !have.contains(g.metric), Metric.byID[g.metric] == nil { Text(g.metric.isEmpty ? "Choose" : g.metric).tag(g.metric) }
                }
                Button { styles.toggle() } label: { HStack { Text("Style"); Spacer(); Text(g.style.title).foregroundStyle(.secondary); Image(systemName: "chevron.down").font(.caption).foregroundStyle(.secondary) }.contentShape(Rectangle()) }.buttonStyle(.plain)
                    .popover(isPresented: $styles, arrowEdge: .leading) { StylePicker(gauge: g) { s in m.change("Change style") { $0.style = s }; styles = false } }
            }
            if m.project.sources.count > 1 { Pick(title: "Data from", value: m.bindGauge(\.source, nil), options: [(nil, "First with this data")] + m.project.sources.map { ($0.id, $0.name) }) }
            if !m.environment.sources.isEmpty, !Preset.hasData(g, m.environment) { Label("Your data has nothing for this gauge.", systemImage: "exclamationmark.triangle").foregroundStyle(.orange).font(.callout) }
        }
        if !on.isDisjoint(with: [.content, .clock, .target, .rows, .motion, .alignment]) {
            Block("Contents") {
                if on.contains(.content) || g.form == .image || g.form == .video || g.form == .dynamicText || g.style == .image && g.form == .value { content(g) }
                if on.contains(.alignment) { Picker("Align", selection: o(\.alignment, 1)) { Image(systemName: "text.alignleft").tag(0).accessibilityLabel("Left"); Image(systemName: "text.aligncenter").tag(1).accessibilityLabel("Centre"); Image(systemName: "text.alignright").tag(2).accessibilityLabel("Right") }.pickerStyle(.segmented) }
                if on.contains(.clock) {
                    Pick(title: "Shows", value: o(\.clock, .time), options: [(.dateAndTime, "Date and time"), (.time, "Time"), (.date, "Date"), (.stopwatch, "Stopwatch"), (.countdown, "Countdown")])
                    if ![.stopwatch, .countdown].contains(g.options.clock) {
                        Pick(title: "Clock from", value: o(\.clockSource, .data), options: [(.data, "GPS data"), (.videoFile, "Video file date"), (.custom, "A date you set")])
                        if g.options.clockSource == .custom { DatePicker("At start", selection: o(\.customDate, Date())) }
                        HStack { Text("Format"); TextField("Format", text: o(\.clockFormat, ""), prompt: Text("Automatic, or HH:mm:ss d MMM yyyy")).labelsHidden().textFieldStyle(.roundedBorder) }
                    }
                }
                if g.form == .sprint { Slide(title: "Target speed", value: o(\.target, 100), range: 10...300, places: 0) }
                if g.form == .distanceTimer { Slide(title: "Distance (m)", value: o(\.target, 100), range: 10...5000, places: 1)
                    HStack { ForEach([("60 ft", 18.288), ("1/8 mi", 201.168), ("1/4 mi", 402.336), ("1 km", 1000)], id: \.0) { k in Button(k.0) { o(\.target, 0).wrappedValue = k.1 } } }.controlSize(.small) }
                if on.contains(.rows) { Stepper("Rows: \(g.options.rows)", value: o(\.rows, 5), in: 1...12) }
                if g.form == .value, on.contains(.motion) {
                    Pick(title: "Movement", value: o(\.motion, .rotate), options: [(.rotate, "Turn"), (.scale, "Grow"), (.progress, "Reveal"), (.move, "Slide"), (.fade, "Fade"), (.none, "None")])
                    if on.contains(.motionFrom) { Slide(title: "At lowest", value: o(\.motionFrom, 0), range: g.options.motion == .rotate ? -360...360 : 0...3) }
                    if on.contains(.motionTo) { Slide(title: "At highest", value: o(\.motionTo, 0), range: g.options.motion == .rotate ? -360...720 : 0...3) }
                }
                if g.form == .video { Slide(title: "Starts at", value: o(\.mediaOffset, 0), range: -120...120, places: 2, suffix: "s"); Slide(title: "Shape", value: o(\.aspect, 1), range: 0.4...3) }
            }
        }
        if !on.isDisjoint(with: [.minimum, .maximum, .unit, .smoothing, .relative, .reversed, .warnAbove, .threshold, .seconds]) {
            Block("Values") {
                if on.contains(.unit), q.units.count > 1 || g.form != .value {
                    let units = g.form == .value ? q.units : ["heartZones", "powerZones"].contains(g.form.rawValue) ? [] : Metric.named(g.form == .altimeter ? "alt" : g.form == .vsi ? "vertical speed" : g.form == .gForce ? "accel x" : "speed").quantity.units
                    if !units.isEmpty { Pick(title: "Unit", value: o(\.unit, ""), options: [("", "Project setting")] + units.map { ($0.symbol, $0.symbol) }) }
                }
                if on.contains(.minimum) { Maybe(title: "Lowest", value: o(\.minimum, nil)) }
                if on.contains(.maximum) { Maybe(title: "Highest", value: o(\.maximum, nil)) }
                if on.contains(.warnAbove) { Maybe(title: "Warn above", value: o(\.warnAbove, nil), prompt: "Off") }
                if on.contains(.threshold) { Maybe(title: "On from", value: o(\.threshold, nil)) }
                if on.contains(.onText) { TextField("On text", text: o(\.onText, ""), prompt: Text("Text when on")).textFieldStyle(.roundedBorder).labelsHidden(); TextField("Off text", text: o(\.offText, ""), prompt: Text("Text when off")).textFieldStyle(.roundedBorder).labelsHidden() }
                if on.contains(.seconds) { Slide(title: "Graph length", value: o(\.seconds, 6), range: 1...120, places: 0, suffix: "s") }
                if on.contains(.smoothing) { Slide(title: "Smoothing", value: Binding(get: { Double(g.options.smoothing) }, set: { o(\.smoothing, 0).wrappedValue = Int($0.rounded()) }), range: 0...50, places: 0) }
                if on.contains(.relative) { Toggle("Measure from the lowest value", isOn: o(\.relative, false)) }
                if on.contains(.reversed) { Toggle("Reverse direction", isOn: o(\.reversed, false)) }
            }
        }
        if !on.isDisjoint(with: [.pathWidth, .markerSize, .mapStyle, .zoom, .square, .turn, .margin, .colorBy]) {
            Block(on.contains(.mapStyle) ? "Route and map" : "Shape") {
                if on.contains(.mapStyle) {
                    Pick(title: "Map", value: o(\.mapStyle, .none), options: [(.none, "None"), (.standard, "Standard"), (.satellite, "Satellite"), (.hybrid, "Satellite and labels"), (.custom, "Custom")])
                    if g.options.mapStyle == .custom, m.project.tileAddress.isEmpty { Text("Set the map address in Project.").font(.callout).foregroundStyle(.secondary) }
                    else if g.options.mapStyle != .none { Text(g.options.mapStyle == .custom ? "The area around your route is requested from your map address." : "The area around your route is requested from Apple Maps.").font(.caption).foregroundStyle(.secondary) }
                    if g.options.mapStyle != .none, on.contains(.mapOpacity) { Slide(title: "Map opacity", value: o(\.mapOpacity, 1), range: 0...1) }
                }
                if on.contains(.zoom) { Slide(title: "Distance shown", value: o(\.zoom, 400), range: 50...5000, places: 0, suffix: "m") }
                if on.contains(.tilt) { Slide(title: "Tilt", value: o(\.tilt, 0), range: 0...70, places: 0, suffix: "\u{B0}") }
                if on.contains(.trackUp) { Toggle("Turn with direction of travel", isOn: o(\.trackUp, true)) }
                if on.contains(.pathWidth) { Slide(title: "Line width", value: o(\.pathWidth, 1), range: 0...4) }
                if on.contains(.markerSize) { Slide(title: "Marker size", value: o(\.markerSize, 1), range: 0...4) }
                if on.contains(.colorBy) { Pick(title: "Colour route by", value: o(\.colorBy, ""), options: [("", "One colour")] + ["speed", "alt", "slope", "heart rate", "power", "cadence", "gps accel long", "gps accel lat"].map { ($0, Metric.named($0).title) }) }
                if on.contains(.showAll) { Toggle("Show the route still ahead", isOn: o(\.showAll, true)) }
                if on.contains(.tickFill), g.form == .path || g.form == .pathCompass { Toggle("Colour the part already ridden", isOn: o(\.ticks.fill, true)) }
                if on.contains(.margin) { Slide(title: "Margin", value: o(\.margin, 0.08), range: 0...0.4) }
                if on.contains(.square) { Toggle("Square frame", isOn: o(\.square, false)) }
                if on.contains(.turn) { Slide(title: "Turn", value: o(\.turn, 0), range: -180...180, places: 0, suffix: "\u{B0}") }
            }
        }
        if !on.isDisjoint(with: [.title, .text, .label, .icon, .decimals]) {
            Block("Text and icon") {
                if on.contains(.title) { part("Title", \.title, place: true) }
                if on.contains(.text) { part("Text", \.text, place: on.contains(.textPlace)) }
                if on.contains(.label) { part("Label", \.label, place: true) }
                if on.contains(.labelText) { HStack { Text("Label text"); TextField("Label text", text: o(\.labelText, ""), prompt: Text("Automatic")).labelsHidden().textFieldStyle(.roundedBorder) } }
                if on.contains(.icon) { part("Icon", \.icon, place: true) }
                if on.contains(.symbol) { SymbolField(name: o(\.symbol, "")) }
                if on.contains(.decimals) { Picker("Decimals", selection: o(\.decimals, nil)) { Text("Automatic").tag(Int?.none); ForEach(0..<5) { Text("\($0)").tag(Int?.some($0)) } } }
            }
        }
        if on.contains(.ticks) || on.contains(.tickCount) {
            Block("Ticks", open: false) {
                if on.contains(.ticks) { Toggle("Show ticks", isOn: o(\.ticks.show, true)) }
                if on.contains(.tickNumbers) { Toggle("Numbers", isOn: o(\.ticks.numbers, true)) }
                if on.contains(.tickFill), g.form != .path, g.form != .pathCompass { Toggle("Colour ticks up to the value", isOn: o(\.ticks.fill, true)) }
                if on.contains(.tickLength) { Slide(title: "Length", value: o(\.ticks.length, 1), range: 0.2...3) }
                if on.contains(.tickThickness) { Slide(title: "Thickness", value: o(\.ticks.thickness, 1), range: 0.2...4) }
                if on.contains(.tickCount) { Stepper(g.options.ticks.count == 0 ? "Steps: automatic" : "Steps: \(g.options.ticks.count)", value: o(\.ticks.count, 0), in: 0...20) }
            }
        }
        Block("Look") {
            if on.contains(.thickness) { Slide(title: "Thickness", value: o(\.thickness, 1), range: 0.2...3) }
            if on.contains(.backdrop) { Toggle("Background", isOn: o(\.backdrop, true)) }
            if on.contains(.horizontal) { Toggle("Horizontal", isOn: o(\.horizontal, true)) }
            if on.contains(.needle) { Toggle("Needle", isOn: o(\.needle, true)) }
            if on.contains(.roundCaps) { Toggle("Round ends", isOn: o(\.roundCaps, true)) }
            if on.contains(.adaptive) { Toggle("Colour follows the value", isOn: o(\.adaptive, false)) }
            color("Main colour", .mainColor, \.main, \.main, on); color("Route colour", .pathColor, \.path, \.path, on); color("Text colour", .textColor, \.text, \.text, on)
            color("High colour", .upColor, \.up, \.up, on); color("Low colour", .downColor, \.down, \.down, on); color("Background", .shadeColor, \.shade, \.shade, on)
        }
        Block("Position") {
            Slide(title: "Across", value: m.bindGauge(\.x, 0.5), range: 0...1, places: 3); Slide(title: "Down", value: m.bindGauge(\.y, 0.5), range: 0...1, places: 3)
            Slide(title: "Size", value: m.bindGauge(\.size, 0.2), range: 0.03...2); Slide(title: "Rotation", value: m.bindGauge(\.rotation, 0), range: -180...180, places: 1, suffix: "\u{B0}"); Slide(title: "Opacity", value: m.bindGauge(\.opacity, 1), range: 0...1)
            HStack { ForEach([(0.0, 0.0, "arrow.up.left", "Top left"), (1, 0, "arrow.up.right", "Top right"), (0.5, 0.5, "plus", "Centre"), (0, 1, "arrow.down.left", "Bottom left"), (1, 1, "arrow.down.right", "Bottom right")], id: \.3) { k in
                Button { m.place(k.0, k.1) } label: { Image(systemName: k.2) }.help(k.3).accessibilityLabel(k.3) } ; Spacer(); Toggle("Lock", isOn: m.bindGauge(\.locked, false)).toggleStyle(.button) }.controlSize(.small)
        }
        Block("Timing", open: false) {
            Text("When the gauge is on screen").font(.callout).foregroundStyle(.secondary)
            moment("From", \.visible.start, "Start"); moment("To", \.visible.end, "End"); Slide(title: "Fade", value: m.bindGauge(\.fade, 0), range: 0...5, suffix: "s")
            if on.contains(.dataRange) {
                Text("Part of the data used for routes, graphs, totals and highest values").font(.callout).foregroundStyle(.secondary).padding(.top, 4)
                Toggle("Use the whole file", isOn: m.bindGauge(\.allData, false)); moment("From", \.data.start, "Start"); moment("To", \.data.end, "End")
            }
        }
        HStack { Button("Duplicate") { m.duplicate() }; Button("Reset") { m.reset() }; Spacer(); Button("Delete", role: .destructive) { m.remove() }.disabled(g.locked) }.padding(14)
        let _ = d
    }

    @ViewBuilder private func content(_ g: Gauge) -> some View {
        switch g.form {
        case .text: TextEditor(text: o(\.content, "")).font(.body).frame(height: 60).overlay(RoundedRectangle(cornerRadius: 5).stroke(.separator)).accessibilityLabel("Text")
        case .dynamicText:
            let names = m.environment.sources.flatMap { $0.data.recording.texts.map(\.name) }
            if names.isEmpty { Text("Add a CSV or subtitle file with a text column.").font(.callout).foregroundStyle(.secondary) } else { Pick(title: "Text from", value: o(\.content, ""), options: [("", "First text column")] + names.map { ($0, $0) }) }
        default:
            HStack { Text(g.options.content.isEmpty ? (g.form == .value ? "Built-in picture" : "No file chosen") : (g.options.content as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary); Spacer()
                if g.form == .value, !g.options.content.isEmpty { Button("Built-in") { o(\.content, "").wrappedValue = "" } }
                Button("Choose\u{2026}") { if let u = m.choose(g.form == .video ? ["mp4", "mov", "m4v"] : ["png", "jpg", "heic", "tiff", "svg", "gif"], many: false, title: g.form == .video ? "Choose a video." : "Choose a picture. PNG and SVG can be transparent.").first { o(\.content, "").wrappedValue = u.path } } }
        }
    }
    @ViewBuilder private func part(_ t: String, _ k: WritableKeyPath<GaugeOptions, Part>, place: Bool) -> some View {
        let v = o(k, Part())
        Toggle(t, isOn: v.show)
        if v.wrappedValue.show { DisclosureGroup("\(t) size and place") { VStack(spacing: 8) { Slide(title: "Size", value: v.size, range: 0.3...3); if place { Slide(title: "Across", value: v.x, range: -60...60, places: 1); Slide(title: "Down", value: v.y, range: -60...60, places: 1) } }.padding(.top, 6) }.font(.callout) }
    }
    @ViewBuilder private func color(_ t: String, _ k: GaugeOption, _ c: WritableKeyPath<ColorOverrides, RGBA?>, _ base: KeyPath<Palette, RGBA>, _ on: Set<GaugeOption>) -> some View {
        if on.contains(k) { let v = m.bindGauge((\Gauge.colors).appending(path: c), nil); Paint(title: t, color: Binding(get: { v.wrappedValue ?? m.project.look.palette[keyPath: base] }, set: { v.wrappedValue = $0 }), reset: v.wrappedValue == nil ? nil : { v.wrappedValue = nil }) }
    }
    private func moment(_ t: String, _ k: WritableKeyPath<Gauge, Double?>, _ auto: String) -> some View {
        HStack { Maybe(title: t, value: m.bindGauge(k, nil), prompt: auto, suffix: "s"); Button("Now") { m.bindGauge(k, nil).wrappedValue = m.time }.controlSize(.small).help("Use the playhead") }
    }
}

struct StylePicker: View {
    let gauge: Gauge; let pick: (GaugeStyle) -> Void
    var body: some View {
        ScrollView { LazyVGrid(columns: Array(repeating: GridItem(.fixed(108)), count: 4), spacing: 8) {
            ForEach(GaugeStyle.allCases, id: \.self) { s in
                Button { pick(s) } label: { VStack(spacing: 3) { Image(nsImage: Thumbs.image(sample(s), key: "style \(s) \(gauge.metric)", CGSize(width: 96, height: 58))).resizable().interpolation(.high).scaledToFit().frame(width: 96, height: 58); Text(s.title).font(.caption).lineLimit(1) }.padding(5).background(RoundedRectangle(cornerRadius: 7).fill(gauge.style == s ? Color.accentColor.opacity(0.35) : Color(white: 0.3, opacity: 0.35))) }.buttonStyle(.plain)
            } }.padding(12) }.frame(width: 476, height: 440)
    }
    private func sample(_ s: GaugeStyle) -> Gauge { var g = gauge; g.style = s; g.options = GaugeOptions(); return g }
}

struct SymbolField: View {
    @Binding var name: String; @State private var open = false
    static let common = ["speedometer", "gauge.with.dots.needle.50percent", "mountain.2.fill", "heart.fill", "bolt.fill", "flame.fill", "thermometer.medium", "wind", "drop.fill", "water.waves", "sailboat.fill", "bicycle", "figure.outdoor.cycle", "figure.run", "figure.surfing", "figure.skiing.downhill", "car.fill", "airplane", "drone.fill", "battery.75percent", "clock.fill", "stopwatch.fill", "timer", "flag.checkered", "location.fill", "location.north.fill", "safari.fill", "map.fill", "point.bottomleft.forward.to.point.topright.scurvepath", "arrow.up.right", "arrow.down.right", "arrow.up.arrow.down", "star.fill", "trophy.fill", "camera.fill", "sun.max.fill", "moon.fill", "snowflake", "leaf.fill", "music.note"].filter { NSImage(systemSymbolName: $0, accessibilityDescription: nil) != nil }
    var body: some View {
        HStack { Text("Icon"); Spacer(); if !name.isEmpty { Button("Automatic") { name = "" }.controlSize(.small) }
            Button { open.toggle() } label: { Image(systemName: name.isEmpty ? "square.grid.3x3" : name).frame(width: 22) }.accessibilityLabel("Choose icon").popover(isPresented: $open) {
                VStack { LazyVGrid(columns: Array(repeating: GridItem(.fixed(34)), count: 8)) { ForEach(Self.common, id: \.self) { s in Button { name = s; open = false } label: { Image(systemName: s).font(.title3).frame(width: 30, height: 28) }.buttonStyle(.borderless).accessibilityLabel(s) } }
                    TextField("Name of any SF Symbol", text: $name).textFieldStyle(.roundedBorder) }.padding(12).frame(width: 330) } }
    }
}
