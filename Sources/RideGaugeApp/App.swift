import AppKit
import GaugeKit
import RenderKit
import SwiftUI
import TelemetryKit
import UniformTypeIdentifiers

@MainActor let model = AppModel()

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ n: Notification) { if CommandLine.arguments.contains("--pictures") { PreviewView.usesTimer = true; NSApp.appearance = NSAppearance(named: .darkAqua) } }
    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.regular); NSApp.activate(); NSWindow.allowsAutomaticWindowTabbing = false
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in MainActor.assumeIsolated { keys(e) } ? nil : e }
        let a = CommandLine.arguments; if let i = a.firstIndex(of: "--pictures"), i + 1 < a.count { Pictures.run(URL(fileURLWithPath: a[i + 1])) }
    }
    func application(_ a: NSApplication, open urls: [URL]) { model.open(urls) }
    func applicationShouldTerminate(_ s: NSApplication) -> NSApplication.TerminateReply {
        if model.jobs.contains(where: { if case .running = $0.state { true } else { false } }) { let a = NSAlert(); a.messageText = "An export is still running."; a.informativeText = "Quitting stops it. The unfinished file is removed."; a.addButton(withTitle: "Keep Exporting"); a.addButton(withTitle: "Quit"); if a.runModal() == .alertFirstButtonReturn { return .terminateCancel }; model.jobs.forEach { $0.cancel.cancel() } }
        return model.confirmDiscard() ? .terminateNow : .terminateCancel
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}

/// Single-key shortcuts, ignored while typing.
@MainActor func keys(_ e: NSEvent) -> Bool {
    guard let w = e.window, w.sheets.isEmpty, !(w is NSPanel), !(w.firstResponder is NSText), !e.modifierFlags.contains(.command), !e.modifierFlags.contains(.control) else { return false }
    let shift = e.modifierFlags.contains(.shift), option = e.modifierFlags.contains(.option), k = shift ? 10.0 : 1
    switch e.keyCode {
    case 49: model.toggle()
    case 123: option ? model.nudge(-k, 0) : model.step(shift ? -Int(model.fps.rounded()) : -1)
    case 124: option ? model.nudge(k, 0) : model.step(shift ? Int(model.fps.rounded()) : 1)
    case 126: option ? model.nudge(0, -k) : model.jump(model.range.lowerBound)
    case 125: option ? model.nudge(0, k) : model.jump(model.range.upperBound)
    case 51, 117: model.remove()
    case 53: model.selection = nil
    default:
        switch e.charactersIgnoringModifiers?.lowercased() {
        case "i": model.markIn(); case "o": model.markOut(); case "j": model.shuttle(-1); case "k": model.shuttle(0); case "l": model.shuttle(1)
        case "h": model.change("Hide gauge") { $0.hidden.toggle() }
        case "g": model.showGuides.toggle(); default: return false
        }
    }
    return true
}

@main struct RideGaugeApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var m = model
    var body: some Scene {
        Window("RideGauge", id: "main") { MainView().environmentObject(model).frame(minWidth: 1060, minHeight: 640) }
            .defaultSize(width: 1480, height: 900)
            .commands {
                CommandGroup(replacing: .newItem) {
                    Button("New Project") { model.new() }.keyboardShortcut("n"); Button("Open\u{2026}") { openAny() }.keyboardShortcut("o")
                    Menu("Open Recent") { ForEach(NSDocumentController.shared.recentDocumentURLs, id: \.self) { u in Button(u.lastPathComponent) { model.open([u]) } } }
                    Button("Demo Ride") { model.demo() }
                }
                CommandGroup(replacing: .saveItem) {
                    Button("Save") { model.save() }.keyboardShortcut("s"); Button("Save As\u{2026}") { model.save(as: true) }.keyboardShortcut("s", modifiers: [.command, .shift]); Divider()
                    Button("Export\u{2026}") { model.export() }.keyboardShortcut("e"); Button("Export Many Clips\u{2026}") { model.batch() }.keyboardShortcut("e", modifiers: [.command, .shift]); Button("Save Picture\u{2026}") { model.screenshot() }.keyboardShortcut("p", modifiers: [.command, .shift])
                }
                CommandGroup(replacing: .undoRedo) {
                    Button(m.canUndo.map { "Undo \($0)" } ?? "Undo") { model.undo() }.keyboardShortcut("z").disabled(m.canUndo == nil); Button(m.canRedo.map { "Redo \($0)" } ?? "Redo") { model.redo() }.keyboardShortcut("z", modifiers: [.command, .shift]).disabled(m.canRedo == nil)
                }
                CommandMenu("Gauge") {
                    Group {
                        Button("Duplicate") { model.duplicate() }.keyboardShortcut("d"); Button("Bring Forward") { model.reorder(1) }.keyboardShortcut("]"); Button("Send Backward") { model.reorder(-1) }.keyboardShortcut("[")
                        Button("Bring to Front") { model.reorder(.max) }.keyboardShortcut("]", modifiers: [.command, .shift]); Button("Send to Back") { model.reorder(.min) }.keyboardShortcut("[", modifiers: [.command, .shift])
                        Button("Reset") { model.reset() }; Button("Lock or Unlock") { model.change("Lock gauge") { $0.locked.toggle() } }
                    }.disabled(m.selection == nil)
                }
                CommandGroup(before: .toolbar) { Toggle("Guides and Safe Areas", isOn: $m.showGuides); Toggle("Snap to Guides", isOn: $m.snaps); Button("Second Preview Window") { openWindow(id: "preview") }.keyboardShortcut("2"); Divider() }
                CommandGroup(replacing: .help) { Button("RideGauge Guide") { if let u = Bundle.main.url(forResource: "Guide", withExtension: "html") { NSWorkspace.shared.open(u) } }.disabled(Bundle.main.url(forResource: "Guide", withExtension: "html") == nil) }
            }
        Window("Preview", id: "preview") { Preview(model: model, editable: false).frame(minWidth: 320, minHeight: 180).background(.black) }.defaultSize(width: 1280, height: 720).defaultLaunchBehavior(.suppressed)
    }
    private func openAny() { let p = NSOpenPanel(); p.allowsMultipleSelection = true; p.message = "Choose video clips, data files, pictures or a project."; if p.runModal() == .OK { model.open(p.urls) } }
}

struct MainView: View {
    @EnvironmentObject var m: AppModel
    @State private var adding = false; @State private var layouts = false
    var body: some View {
        HSplitView {
            Sidebar(adding: $adding, layouts: $layouts).frame(minWidth: 210, idealWidth: 240, maxWidth: 340)
            VStack(spacing: 0) {
                ZStack { Preview(model: m); if m.project.clips.isEmpty && m.project.sources.isEmpty { Welcome() } }
                    .overlay(alignment: .top) { if let b = m.busy { HStack { ProgressView().controlSize(.small); Text(b) }.padding(10).background(.regularMaterial, in: Capsule()).padding(12) } }
                TimelineBar(clock: m.playhead)
            }.frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity).layoutPriority(1)
            Inspector().frame(minWidth: 330, idealWidth: 350, maxWidth: 460)
        }
        .navigationTitle(m.project.name + (m.isEdited ? " (edited)" : ""))
        .toolbar {
            ToolbarItemGroup { Button { adding = true } label: { Label("Add gauge", systemImage: "plus") }.help("Add a gauge"); Button { layouts = true } label: { Label("Layouts", systemImage: "square.grid.2x2") }.help("Ready-made and saved layouts"); Button { m.panel = .export; m.export() } label: { Label("Export", systemImage: "square.and.arrow.up") }.help("Export the video") }
        }
        .sheet(isPresented: $adding) { AddGauge() }.sheet(isPresented: $layouts) { Layouts() }
        .dropDestination(for: URL.self) { u, _ in m.open(u); return true }
        .alert("RideGauge", isPresented: Binding(get: { m.message != nil }, set: { if !$0 { m.message = nil } })) { Button("OK") {} } message: { Text(m.message ?? "") }
    }
}
struct Welcome: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        VStack(spacing: 14) { Image(systemName: "gauge.with.dots.needle.67percent").font(.system(size: 46)).foregroundStyle(.orange); Text("Drop your clips here").font(.title2.bold()); Text("GoPro, Insta360 and DJI videos bring their own data.\nYou can add GPX, FIT, CSV and other logs too.").multilineTextAlignment(.center).foregroundStyle(.secondary)
            HStack { Button("Open\u{2026}") { let p = NSOpenPanel(); p.allowsMultipleSelection = true; if p.runModal() == .OK { m.open(p.urls) } }.buttonStyle(.borderedProminent); Button("Try the demo ride") { m.demo() } } }.padding(32).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}
struct Sidebar: View {
    @EnvironmentObject var m: AppModel; @Binding var adding: Bool; @Binding var layouts: Bool
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("Gauges").font(.headline); Spacer(); Button { layouts = true } label: { Image(systemName: "square.grid.2x2") }.help("Layouts").accessibilityLabel("Layouts"); Button { adding = true } label: { Image(systemName: "plus") }.help("Add gauge").accessibilityLabel("Add gauge") }.buttonStyle(.borderless).padding(12)
            List(selection: Binding(get: { m.selection }, set: { m.selection = $0; if $0 != nil { m.panel = .gauge } })) {
                ForEach(m.project.gauges.reversed()) { g in       // front-most first
                    HStack(spacing: 6) {
                        Text(g.name).lineLimit(1).foregroundStyle(g.hidden ? .secondary : .primary); Spacer()
                        if !m.environment.sources.isEmpty, !Preset.hasData(g, m.environment) { Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).help("No data for this gauge").accessibilityLabel("No data") }
                        if g.locked { Image(systemName: "lock.fill").foregroundStyle(.secondary).accessibilityLabel("Locked") }
                        Button { m.change(g.hidden ? "Show gauge" : "Hide gauge", id: g.id) { $0.hidden.toggle() } } label: { Image(systemName: g.hidden ? "eye.slash" : "eye").foregroundStyle(.secondary) }.buttonStyle(.borderless).accessibilityLabel(g.hidden ? "Show" : "Hide")
                    }.tag(g.id)
                }.onMove { a, b in m.edit("Change order") { var r = Array($0.gauges.reversed()); r.move(fromOffsets: a, toOffset: b); $0.gauges = r.reversed() } }
            }.listStyle(.sidebar).scrollContentBackground(.hidden)
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text("Files").font(.headline); Spacer(); Button { m.open(m.choose(Array(TelemetryFile.videoExtensions) + Array(TelemetryFile.dataExtensions), title: "Choose clips or data files.")) } label: { Image(systemName: "plus") }.buttonStyle(.borderless).accessibilityLabel("Add files") }
                ScrollView { VStack(alignment: .leading, spacing: 5) {
                    ForEach(m.project.clips, id: \.self) { c in row((c as NSString).lastPathComponent, "film") { m.removeClip(c) } }
                    ForEach(m.project.sources.filter { $0.kind != .clips }) { s in row(s.name, "waveform.path.ecg") { m.removeSource(s.id) } }
                } }.frame(maxHeight: 130)
            }.padding(12)
        }
    }
    private func row(_ t: String, _ i: String, _ drop: @escaping () -> Void) -> some View { HStack { Image(systemName: i).foregroundStyle(.secondary).frame(width: 16); Text(t).lineLimit(1).truncationMode(.middle).help(t); Spacer(); Button(action: drop) { Image(systemName: "xmark") }.buttonStyle(.borderless).foregroundStyle(.secondary).help("Take out of the project. The file stays where it is.").accessibilityLabel("Take out \(t)") } }
}
struct Inspector: View {
    @EnvironmentObject var m: AppModel
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) { ForEach(AppModel.Panel.allCases, id: \.self) { p in Button { m.panel = p } label: { VStack(spacing: 3) { Image(systemName: p.symbol).frame(height: 16); Text(p.rawValue).font(.caption2) }.frame(maxWidth: .infinity).padding(.vertical, 6).background(RoundedRectangle(cornerRadius: 6).fill(m.panel == p ? Color.accentColor.opacity(0.25) : .clear)).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(m.panel == p ? .isSelected : []) } }.padding(8)
            Divider()
            ScrollView { VStack(alignment: .leading, spacing: 0) {
                switch m.panel { case .gauge: GaugePanel(); case .data: DataPanel(); case .sync: SyncPanel(); case .laps: LapsPanel(); case .project: ProjectPanel(); case .export: ExportPanel() }
            } }
        }
    }
}

struct TimelineBar: View {
    @EnvironmentObject var m: AppModel; @ObservedObject var clock: Playhead
    @State private var drag: Int?
    var body: some View {
        VStack(spacing: 8) {
            GeometryReader { z in
                let L = m.duration, w = z.size.width - 12
                ZStack(alignment: .topLeading) {
                    SpeedStrip(project: m.project.sources.map(\.link), env: ObjectIdentifier(m.environment), e: m.environment, length: L).equatable().clipShape(RoundedRectangle(cornerRadius: 5)).padding(.horizontal, 6)
                    let a = 6 + m.range.lowerBound / L * w, b = 6 + m.range.upperBound / L * w
                    Rectangle().fill(.black.opacity(0.55)).frame(width: max(0, a - 6)).offset(x: 6); Rectangle().fill(.black.opacity(0.55)).frame(width: max(0, 6 + w - b)).offset(x: b)
                    ForEach([a, b], id: \.self) { x in RoundedRectangle(cornerRadius: 2).fill(.orange).frame(width: 5).offset(x: x - 2.5) }
                    Rectangle().fill(.white).frame(width: 2).shadow(radius: 1).offset(x: 6 + clock.time / L * w - 1)
                }.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    let t = min(max((g.location.x - 6) / w, 0), 1) * L, x0 = g.startLocation.x, a = 6 + m.range.lowerBound / L * w, b = 6 + m.range.upperBound / L * w
                    if drag == nil { drag = abs(x0 - a) < 6 && (m.project.inPoint != nil || x0 < 8) ? 1 : abs(x0 - b) < 6 ? 2 : 0 }
                    switch drag { case 1: m.edit("Set start", key: "in") { $0.inPoint = t < 0.02 ? nil : min(t, m.range.upperBound - 0.1) }; case 2: m.edit("Set end", key: "out") { $0.outPoint = t > L - 0.02 ? nil : max(t, m.range.lowerBound + 0.1) }; default: m.jump(t) }
                }.onEnded { _ in drag = nil })
            }.frame(height: 46).accessibilityLabel("Timeline")
            HStack(spacing: 12) {
                Text(clockText(clock.time) + " / " + clockText(m.duration)).monospacedDigit().font(.callout).frame(width: 150, alignment: .leading)
                Button("In") { m.markIn() }.help("Start the export here (I)"); Button("Out") { m.markOut() }.help("End the export here (O)")
                if m.project.inPoint != nil || m.project.outPoint != nil { Button("Clear") { m.edit("Clear In and Out") { $0.inPoint = nil; $0.outPoint = nil } } }
                Spacer()
                Button { m.jump(m.range.lowerBound) } label: { Image(systemName: "backward.end.fill") }.accessibilityLabel("Go to start"); Button { m.step(-1) } label: { Image(systemName: "backward.frame.fill") }.accessibilityLabel("Back one frame")
                Button { m.toggle() } label: { Image(systemName: m.isPlaying ? "pause.fill" : "play.fill").font(.title2).frame(width: 26) }.accessibilityLabel(m.isPlaying ? "Pause" : "Play")
                Button { m.step(1) } label: { Image(systemName: "forward.frame.fill") }.accessibilityLabel("Forward one frame"); Button { m.jump(m.range.upperBound) } label: { Image(systemName: "forward.end.fill") }.accessibilityLabel("Go to end")
                Spacer()
                Toggle(isOn: $m.showGuides) { Image(systemName: "grid") }.toggleStyle(.button).help("Guides and safe areas (G)").accessibilityLabel("Guides"); Toggle(isOn: $m.snaps) { Image(systemName: "dot.squareshape.split.2x2") }.toggleStyle(.button).help("Snap to guides").accessibilityLabel("Snap")
            }.buttonStyle(.borderless)
        }.padding(.horizontal, 10).padding(.vertical, 8).background(.bar)
    }
}
struct SpeedStrip: View, Equatable {
    let project: [SyncLink], env: ObjectIdentifier, e: GaugeEnvironment, length: Double
    nonisolated static func == (a: Self, b: Self) -> Bool { a.project == b.project && a.env == b.env && a.length == b.length }
    var body: some View { Canvas { c, z in
        c.fill(Path(CGRect(origin: .zero, size: z)), with: .color(Color(white: 0.16)))
        guard let s = e.sources.first(where: { $0.data.has("speed") }), let q = s.data.series("speed"), let top = q.extent()?.upperBound, top > 0 else { return }
        var p = Path(); p.move(to: CGPoint(x: 0, y: z.height)); let n = Int(z.width)
        for i in 0...n { p.addLine(to: CGPoint(x: Double(i), y: z.height - 3 - (q.value(at: s.link.data(Double(i) / Double(n) * length)) ?? 0) / top * (z.height - 8))) }
        p.addLine(to: CGPoint(x: z.width, y: z.height)); p.closeSubpath(); c.fill(p, with: .color(.cyan.opacity(0.4)))
    } }
}

struct AddGauge: View {
    @EnvironmentObject var m: AppModel; @Environment(\.dismiss) var dismiss; @State private var search = ""; @State private var group: String?
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("Add a gauge").font(.title2.bold()); Spacer(); TextField("Search", text: $search).textFieldStyle(.roundedBorder).frame(width: 200); Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }.padding(16)
            HStack(spacing: 6) { ForEach([nil] + GaugeType.groups.map(Optional.some), id: \.self) { g in Button(g ?? "All") { group = g }.buttonStyle(.bordered).tint(group == g ? .accentColor : nil) } }.controlSize(.small).padding(.horizontal, 16).padding(.bottom, 10)
            Divider()
            ScrollView { VStack(alignment: .leading, spacing: 14) { ForEach(GaugeType.groups.filter { group == nil || $0 == group }, id: \.self) { g in
                let list = GaugeType.all.filter { $0.group == g && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }
                if !list.isEmpty { Text(g).font(.headline)
                    LazyVGrid(columns: Array(repeating: GridItem(.fixed(132)), count: 6), spacing: 10) { ForEach(list) { t in
                        let q = t.make(), ok = m.environment.sources.isEmpty || t.name == "Custom data" || Preset.hasData(q, m.environment) || q.form == .image || q.form == .video
                        Button { m.add(t); dismiss() } label: { VStack(spacing: 4) { Image(nsImage: Thumbs.image(q, key: "add \(t.name)", CGSize(width: 116, height: 66))).resizable().interpolation(.high).scaledToFit().frame(width: 116, height: 66); Text(t.name).font(.caption).lineLimit(2, reservesSpace: true).multilineTextAlignment(.center) }.padding(7).frame(width: 132).background(RoundedRectangle(cornerRadius: 8).fill(Color(white: 0.3, opacity: 0.35))).opacity(ok ? 1 : 0.4) }.buttonStyle(.plain).help(ok ? t.name : "Your data has nothing for this gauge") } } }
            } }.padding(16) }
        }.frame(width: 880, height: 640)
    }
}
struct Layouts: View {
    @EnvironmentObject var m: AppModel; @Environment(\.dismiss) var dismiss; @State private var name = ""
    var body: some View {
        VStack(spacing: 0) {
            HStack { Text("Layouts").font(.title2.bold()); Spacer(); TextField("Name", text: $name, prompt: Text("Name for this layout")).labelsHidden().textFieldStyle(.roundedBorder).frame(width: 180); Button("Save current") { m.savePattern(name); name = "" }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || m.project.gauges.isEmpty); Button("Done") { dismiss() }.keyboardShortcut(.cancelAction) }.padding(16)
            Divider()
            ScrollView { VStack(alignment: .leading, spacing: 12) {
                if !m.patterns.isEmpty { Text("Saved").font(.headline); ForEach(m.patterns, id: \.self) { p in HStack { Button(p) { m.usePattern(p); dismiss() }; Spacer(); Button("Delete", role: .destructive) { m.deletePattern(p) }.controlSize(.small) } } }
                Text("Ready-made").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(196)), count: 4), spacing: 12) { ForEach(Preset.all) { p in Button { m.apply(p); dismiss() } label: { VStack(alignment: .leading, spacing: 3) { Image(nsImage: Thumbs.layout(p)).resizable().interpolation(.high).aspectRatio(16 / 9, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 6)); Label(p.name, systemImage: p.symbol).font(.callout.bold()); Text(p.about).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: true) }.frame(width: 196) }.buttonStyle(.plain) } }
                Text("Using a layout replaces the gauges you have now. You can undo it.").font(.caption).foregroundStyle(.secondary)
            }.padding(16) }
        }.frame(width: 880, height: 640)
    }
}

/// Makes the guide's pictures from the demo ride: RideGaugeApp --pictures <folder>
@MainActor enum Pictures {
    static func run(_ folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        Task {
            func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
            @MainActor func shoot(_ name: String) { for w in NSApp.windows where w.isVisible && w.title != "Preview" && w.contentView != nil && !(w is NSPanel) { if let i = capture(w) { try? Exporter.png(i, to: folder.appendingPathComponent(name + ".png")) } } }
            await wait(1); NSApp.windows.first { $0.isVisible }?.setContentSize(NSSize(width: 1480, height: 860)); await wait(0.5); shoot("start")
            if let i = CommandLine.arguments.firstIndex(of: "--open"), i + 1 < CommandLine.arguments.count { model.open([URL(fileURLWithPath: CommandLine.arguments[i + 1])]); await wait(4); model.time = 20; var bare = model.project; bare.gauges = []; PreviewView.still = try? await Exporter.still(model.loaded, bare, at: 20) } else { model.demo(); await wait(3) }
            await wait(1); model.selection = model.project.gauges.first?.id; await wait(1); shoot("editor")
            for p in AppModel.Panel.allCases { model.panel = p; await wait(0.8); shoot("panel-" + p.rawValue.lowercased()) }
            @MainActor func sheet(_ name: String, _ v: some View, _ z: CGSize) async {
                let w = NSWindow(contentRect: CGRect(origin: .zero, size: z), styleMask: [.titled], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.contentView = NSHostingView(rootView: v.environmentObject(model).background(Color(nsColor: .windowBackgroundColor))); w.orderBack(nil); await wait(3)
                if let c = w.contentView, let r = c.bitmapImageRepForCachingDisplay(in: c.bounds) { c.cacheDisplay(in: c.bounds, to: r); if let i = r.cgImage { try? Exporter.png(i, to: folder.appendingPathComponent(name + ".png")) } }; w.orderOut(nil)
            }
            await sheet("add-gauge", AddGauge(), CGSize(width: 880, height: 640)); await sheet("layouts", Layouts(), CGSize(width: 880, height: 640)); if let g = model.project.gauges.first { await sheet("styles", StylePicker(gauge: g) { _ in }, CGSize(width: 476, height: 640)) }
            model.play(); let a = model.time; await wait(2); print("played \(model.time - a) s in 2 s"); model.pause()
            NSApp.terminate(nil); exit(0)
        }
    }
    /// Draws the window without needing it on screen.
    static func capture(_ w: NSWindow) -> CGImage? {
        guard let v = w.contentView?.superview, let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * 2), pixelsHigh: Int(v.bounds.height * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        r.size = v.bounds.size; w.displayIfNeeded(); v.cacheDisplay(in: v.bounds, to: r); return r.cgImage
    }
}
