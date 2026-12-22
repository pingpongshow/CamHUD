import AppKit
import AVFoundation
import GaugeKit
import RenderKit
import SwiftUI
import TelemetryKit
import UniformTypeIdentifiers

typealias GaugeStyle = GaugeKit.GaugeStyle
typealias Gauge = GaugeKit.Gauge        // SwiftUI has a Gauge too

/// Kept apart from the model so playing doesn't redraw every panel.
@MainActor final class Playhead: ObservableObject { @Published var time = 0.0 }

struct ExportJob: Identifiable {
    enum State: Equatable { case waiting, running(Double), done(String), failed(String) }
    let id = UUID()
    let name: String, url: URL, loaded: LoadedProject?, project: Project
    var state = State.waiting
    let cancel = CancelFlag()
}

@MainActor final class AppModel: ObservableObject {
    enum Panel: String, CaseIterable { case gauge = "Gauge", data = "Data", sync = "Sync", laps = "Laps", project = "Project", export = "Export"
        var symbol: String { ["Gauge": "gauge.with.dots.needle.50percent", "Data": "waveform.path.ecg", "Sync": "arrow.left.arrow.right", "Laps": "flag.checkered", "Project": "slider.horizontal.3", "Export": "square.and.arrow.up"][rawValue]! } }

    @Published private(set) var project = Project()
    @Published private(set) var environment: GaugeEnvironment
    @Published var selection: UUID?
    @Published var panel = Panel.gauge
    let playhead = Playhead()
    var time: Double { get { playhead.time } set { guard newValue != playhead.time else { return }; playhead.time = newValue; if !ticking { seek() } } }
    @Published private(set) var isPlaying = false
    @Published var busy: String?
    @Published var message: String?
    @Published var jobs: [ExportJob] = []
    @Published private(set) var file: URL?
    @Published private(set) var isEdited = false
    @Published var showGuides = UserDefaults.standard.bool(forKey: "guides") { didSet { UserDefaults.standard.set(showGuides, forKey: "guides") } }
    @Published var snaps = UserDefaults.standard.object(forKey: "snaps") as? Bool ?? true { didSet { UserDefaults.standard.set(snaps, forKey: "snaps") } }
    @Published var patterns = SavedPatterns.names()
    @Published private(set) var redraw = 0
    private(set) var loaded = LoadedProject(project: Project(), timeline: Timeline())
    let player = AVPlayer(), maps = MapStore(), media = MediaStore()
    var rate: Float = 1
    private var ticking = false, undoStack: [(String, Project)] = [], redoStack: [(String, Project)] = [], lastKey = "", lastEdit = Date.distantPast
    private var sets: [UUID: (SourceRef, RiderSettings, DataSource)] = [:]

    init() {
        environment = GaugeEnvironment(sources: [], range: 0...60)
        player.actionAtItemEnd = .pause
        maps.onChange = { [weak self] in MainActor.assumeIsolated { self?.redraw += 1 } }
        rebuild()
    }

    // MARK: Editing with undo

    var selected: Gauge? { project.gauges.first { $0.id == selection } }
    var duration: Double { loaded.duration(project) }
    var range: ClosedRange<Double> { loaded.range(project) }
    var canvas: CGSize { loaded.size(project) }
    var fps: Double { loaded.rate(project) }
    var canUndo: String? { undoStack.last?.0 }
    var canRedo: String? { redoStack.last?.0 }

    /// Changes in quick succession to the same thing undo together.
    func edit(_ name: String, key: String = "", _ change: (inout Project) -> Void) {
        var next = project; change(&next); guard next != project else { return }
        if key.isEmpty || key != lastKey || Date().timeIntervalSince(lastEdit) > 1.2 { undoStack.append((name, project)); if undoStack.count > 200 { undoStack.removeFirst() } }
        lastKey = key; lastEdit = Date(); redoStack = []; isEdited = true; set(next)
    }
    func undo() { guard let (n, p) = undoStack.popLast() else { return }; redoStack.append((n, project)); lastKey = ""; isEdited = true; restore(p) }
    func redo() { guard let (n, p) = redoStack.popLast() else { return }; undoStack.append((n, project)); lastKey = ""; isEdited = true; restore(p) }
    private func restore(_ p: Project) {
        let files = p.clips != project.clips || p.sources.map(\.id) != project.sources.map(\.id); set(p)
        if files { Task { await reload(p) } }
    }
    private func set(_ p: Project) {
        let old = project; project = p; loaded.project = p
        if old.sources != p.sources || old.rider != p.rider || old.look != p.look || old.laps != p.laps || old.inPoint != p.inPoint || old.outPoint != p.outPoint || old.fps != p.fps || old.zoneMinutes != p.zoneMinutes || old.blankSeconds != p.blankSeconds || old.tileAddress != p.tileAddress || old.tileCredit != p.tileCredit { rebuild() }
        if old.grade != p.grade { applyGrade() }
        if old.sound != p.sound { player.volume = Float(p.sound.clipVolume) }
        if let s = selection, !p.gauges.contains(where: { $0.id == s }) { selection = nil }
        redraw += 1
    }
    private func rebuild() {
        let p = project
        maps.configure(address: p.tileAddress, credit: p.tileCredit)
        let list: [DataSource] = p.sources.compactMap { s in
            guard let r = loaded.data[s.id] else { return nil }
            if let k = sets[s.id], k.0.filter == s.filter, k.1 == p.rider {      // keep worked-out data when only the sync moved
                let d = DataSource(id: s.id, name: s.name, data: k.2.data, link: s.link); sets[s.id] = (s, p.rider, d); return d }
            let d = DataSource(id: s.id, name: s.name, data: DataSet(r, filter: s.filter, rider: p.rider), link: s.link); sets[s.id] = (s, p.rider, d); return d
        }
        environment = loaded.environment(p, sources: list, map: maps, media: media); redraw += 1
    }
    func bind<T: Equatable>(_ path: WritableKeyPath<Project, T>, _ name: String = "Change setting") -> Binding<T> {
        Binding(get: { self.project[keyPath: path] }, set: { v in self.edit(name, key: "\(path)") { $0[keyPath: path] = v } })
    }
    func bindGauge<T: Equatable>(_ path: WritableKeyPath<Gauge, T>, _ fallback: T) -> Binding<T> {
        Binding(get: { self.selected?[keyPath: path] ?? fallback }, set: { v in self.change("Change gauge", key: "\(path)") { $0[keyPath: path] = v } })
    }
    func change(_ name: String, key: String = "", id: UUID? = nil, _ f: (inout Gauge) -> Void) {
        guard let id = id ?? selection else { return }
        edit(name, key: key.isEmpty ? "" : key + id.uuidString) { p in if let i = p.gauges.firstIndex(where: { $0.id == id }) { f(&p.gauges[i]) } }
    }

    // MARK: Gauges

    func add(_ t: GaugeType) {
        var g = t.make()
        if t.name == "Custom data" { g.metric = environment.sources.flatMap(\.data.available).last ?? "speed"; g.name = Metric.named(g.metric).title }
        if g.x == 0.5, g.y == 0.5 {     // first free spot along the edges
            let spots: [(Double, Double)] = [(0.1, 0.83), (0.9, 0.83), (0.1, 0.15), (0.9, 0.15), (0.28, 0.85), (0.5, 0.85), (0.72, 0.85), (0.5, 0.15), (0.3, 0.15), (0.7, 0.15), (0.1, 0.5), (0.9, 0.5), (0.5, 0.5)]
            let used = project.gauges.map { GaugeRenderer.frame($0, environment, at: time, canvas: canvas) }
            for s in spots { var q = g; q.x = s.0; q.y = s.1; let f = GaugeRenderer.frame(q, environment, at: time, canvas: canvas)
                // Keep it inside the picture.
                q.x = min(max(q.x, f.width / 2 / canvas.width + 0.01), 1 - f.width / 2 / canvas.width - 0.01); q.y = min(max(q.y, f.height / 2 / canvas.height + 0.015), 1 - f.height / 2 / canvas.height - 0.015)
                let r = GaugeRenderer.frame(q, environment, at: time, canvas: canvas); if !used.contains(where: { $0.intersects(r) }) || s == spots.last! { g = q; break } }
        }
        edit("Add \(g.name)") { $0.gauges.append(g) }; selection = g.id; panel = .gauge
    }
    func remove() { guard let g = selected, !g.locked else { return }; edit("Delete \(g.name)") { $0.gauges.removeAll { $0.id == g.id } } }
    func duplicate() { guard var g = selected else { return }; g.id = UUID(); g.x = min(g.x + 0.03, 0.97); g.y = min(g.y + 0.03, 0.97); edit("Duplicate \(g.name)") { $0.gauges.append(g) }; selection = g.id }
    func reorder(_ step: Int) { guard let s = selection else { return }; edit("Change order") { p in guard let i = p.gauges.firstIndex(where: { $0.id == s }) else { return }; let g = p.gauges.remove(at: i); p.gauges.insert(g, at: min(max(step == .max ? p.gauges.count : step == .min ? 0 : i + step, 0), p.gauges.count)) } }
    /// Back to how it was when added, in the same place and showing the same thing.
    func reset() {
        change("Reset gauge") { g in
            let old = g, same = GaugeType.all.map { $0.make() }.filter { $0.form == old.form }
            guard let t = same.first(where: { $0.name == old.name && $0.metric == old.metric && $0.style == old.style }) ?? same.first(where: { $0.metric == old.metric && $0.style == old.style }) ?? same.first else { return }
            g = t; g.id = old.id; g.name = old.name; g.metric = old.metric; g.style = old.style; g.x = old.x; g.y = old.y; g.source = old.source; g.options.content = old.options.content
        }
    }
    func nudge(_ dx: Double, _ dy: Double) { change("Move gauge", key: "nudge") { if !$0.locked { $0.x = min(max($0.x + dx / self.canvas.width, 0), 1); $0.y = min(max($0.y + dy / self.canvas.height, 0), 1) } } }
    /// Moves the gauge into a corner or the middle, keeping a small margin.
    func place(_ h: Double, _ v: Double) {
        guard let g = selected else { return }; let f = GaugeRenderer.frame(g, environment, at: time, canvas: canvas), w = f.width / canvas.width / 2 + 0.02, t = f.height / canvas.height / 2 + 0.03
        change("Move gauge") { $0.x = h == 0.5 ? 0.5 : h == 0 ? w : 1 - w; $0.y = v == 0.5 ? 0.5 : v == 0 ? t : 1 - t }
    }
    func apply(_ p: Preset) { edit("Use \(p.name)") { p.apply(to: &$0) }; hideEmpty(); selection = nil }
    /// Gauges the data can't fill are hidden, not lost.
    private func hideEmpty() {
        guard !environment.sources.isEmpty else { return }
        let e = environment, missing = project.gauges.filter { !Preset.hasData($0, e) }
        if !missing.isEmpty { edit("Hide empty gauges", key: "") { p in for i in p.gauges.indices where missing.contains(where: { $0.id == p.gauges[i].id }) { p.gauges[i].hidden = true } }; undoStack.removeLast()
            message = "This layout has \(missing.count) gauge\(missing.count == 1 ? "" : "s") your data can't fill: \(missing.map(\.name).joined(separator: ", ")). They're hidden, and still in the list." }
    }
    func savePattern(_ name: String) { do { try SavedPatterns.save(project, name: name); patterns = SavedPatterns.names() } catch { message = error.localizedDescription } }
    func usePattern(_ name: String) { do { let q = try SavedPatterns.load(name); edit("Use \(name)") { SavedPatterns.apply(q, to: &$0) }; hideEmpty() } catch { message = "\(name) couldn't be opened." } }
    func deletePattern(_ name: String) { try? SavedPatterns.delete(name); patterns = SavedPatterns.names() }

    // MARK: Files

    private func install(_ l: LoadedProject, name: String?, undoable: Bool = true) {
        loaded = l; sets = [:]
        if let name, undoable { undoStack.append((name, project)); redoStack = []; isEdited = true }
        project = l.project; lastKey = ""
        rebuild(); setPlayer(); if !l.problems.isEmpty { message = l.problems.joined(separator: "\n") }
        if time > duration { time = 0 }
    }
    private func reload(_ p: Project) async { busy = "Opening files"; let l = await LoadedProject.load(p); install(l, name: nil); busy = nil }
    private func setPlayer() {
        guard let a = loaded.timeline.asset else { player.replaceCurrentItem(with: nil); return }
        let i = AVPlayerItem(asset: a); player.replaceCurrentItem(with: i); player.volume = Float(project.sound.clipVolume); applyGrade(); seek()
    }
    private func applyGrade() {
        guard let i = player.currentItem, let a = loaded.timeline.asset else { return }
        let g = project.grade
        if g.isNeutral { i.videoComposition = nil } else {
            Task { let c = try? await AVMutableVideoComposition.videoComposition(with: a, applyingCIFiltersWithHandler: { r in r.finish(with: Painter.graded(r.sourceImage, g), context: nil) }); if self.project.grade == g { i.videoComposition = c } }
        }
    }

    func open(_ urls: [URL]) {
        let projects = urls.filter { $0.pathExtension == "ridegauge" }, rest = urls.filter { $0.pathExtension != "ridegauge" }
        Task {
            if let p = projects.first { guard confirmDiscard() else { return }; await openProject(p) }
            var clips: [URL] = [], logs: [URL] = []
            for u in rest {
                let e = u.pathExtension.lowercased()
                if ["png", "jpg", "jpeg", "heic", "svg", "tiff"].contains(e) { add(GaugeType.all.first { $0.name == "Picture" }!); change("Add picture") { $0.options.content = u.path; $0.name = u.deletingPathExtension().lastPathComponent } }
                else if e == "pattern" { if let q = try? SavedPatterns.open(u) { edit("Use pattern") { SavedPatterns.apply(q, to: &$0) } } }
                else if TelemetryFile.videoExtensions.contains(e) { clips.append(u) } else { logs.append(u) }
            }
            if !clips.isEmpty { await addClips(clips) }
            for l in logs { await addData(l) }
        }
    }
    func addClips(_ urls: [URL]) async {
        busy = "Reading \(urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) clips")"; defer { busy = nil }
        let fresh = project.clips.isEmpty && project.gauges.isEmpty, demo = project.sources.contains { $0.kind == .demo }
        var base = project; if demo { base.sources.removeAll { $0.kind == .demo } }
        let l = await LoadedProject.adding(clips: urls, to: base); install(l, name: "Add clips")
        if fresh, !l.data.isEmpty { edit("Add gauges") { Preset.all[0].apply(to: &$0) }; hideEmpty() }
        let notes = l.data.values.flatMap(\.warnings); if !notes.isEmpty, message == nil { message = notes.joined(separator: "\n") }
        if l.data.isEmpty, !l.timeline.isBlank { message = "No telemetry was found in this video. Add a GPX, FIT, CSV or other log with Add data."; panel = .data }
    }
    func addData(_ u: URL) async {
        busy = "Reading \(u.lastPathComponent)"; defer { busy = nil }
        let l = loaded
        do {
            var n = try await Task.detached { try l.adding(data: u) }.value
            if let d = n.project.sources.firstIndex(where: { $0.kind == .demo }) { n.project.sources.remove(at: d) }
            if n.timeline.isBlank, l.data.isEmpty, let r = n.data.values.first { n.project.blankSeconds = r.duration }
            let first = l.data.isEmpty || project.gauges.isEmpty; install(n, name: "Add \(u.lastPathComponent)")
            if first, project.gauges.isEmpty { edit("Add gauges") { Preset.all[0].apply(to: &$0) }; hideEmpty() }
            panel = .sync; if let r = n.data[n.project.sources.last!.id], !r.warnings.isEmpty { message = r.warnings.joined(separator: "\n") }
        } catch { message = error.localizedDescription }
    }
    func addFlite(_ link: String) {
        Task { busy = "Getting the ride from Flite"; defer { busy = nil }
            do { let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("RideGauge"); await addData(try await FliteReader.download(link, to: folder)) } catch { message = error.localizedDescription } }
    }
    func removeSource(_ id: UUID) { edit("Remove data") { $0.sources.removeAll { $0.id == id } } }
    func removeClip(_ path: String) { var p = project; p.clips.removeAll { $0 == path }; if p.clips.isEmpty { p.sources.removeAll { $0.kind == .clips } }; undoStack.append(("Remove clip", project)); isEdited = true; Task { await reload(p) } }
    func demo() { guard confirmDiscard() else { return }; var p = Project(); p.name = "Demo"; p.blankSeconds = 180; p.sources = [SourceRef(kind: .demo, name: "Demo ride")]; Preset.all[0].apply(to: &p); undoStack = []; redoStack = []; file = nil; isEdited = false; time = 0; Task { await reload(p); time = 45 } }

    func confirmDiscard() -> Bool {
        guard isEdited else { return true }
        let a = NSAlert(); a.messageText = "Save changes to \(project.name)?"; a.informativeText = "Your changes will be lost if you don't save them."; a.addButton(withTitle: "Save"); a.addButton(withTitle: "Cancel"); a.addButton(withTitle: "Don't Save")
        switch a.runModal() { case .alertFirstButtonReturn: return save(); case .alertThirdButtonReturn: return true; default: return false }
    }
    func new() { guard confirmDiscard() else { return }; pause(); undoStack = []; redoStack = []; file = nil; selection = nil; install(LoadedProject(project: Project(), timeline: Timeline()), name: nil); isEdited = false; time = 0 }
    func openProject(_ u: URL) async {
        do { let p = try Project.open(u); pause(); undoStack = []; redoStack = []; selection = nil; await reload(p); file = u; isEdited = false; time = range.lowerBound; NSDocumentController.shared.noteNewRecentDocumentURL(u) } catch { message = error.localizedDescription }
    }
    @discardableResult func save(as new: Bool = false) -> Bool {
        var u = file
        if u == nil || new {
            let p = NSSavePanel(); p.allowedContentTypes = [UTType(filenameExtension: "ridegauge")!]; p.nameFieldStringValue = project.name + ".ridegauge"
            guard p.runModal() == .OK, let c = p.url else { return false }; u = c
            if project.name == "Untitled" { edit("Name project") { $0.name = c.deletingPathExtension().lastPathComponent } }
        }
        do { try project.save(to: u!); file = u; isEdited = false; NSDocumentController.shared.noteNewRecentDocumentURL(u!); return true } catch { message = "The project couldn't be saved. \(error.localizedDescription)"; return false }
    }
    func choose(_ kinds: [String], many: Bool = true, title: String) -> [URL] {
        let p = NSOpenPanel(); p.allowsMultipleSelection = many; p.message = title; p.allowedContentTypes = kinds.compactMap { UTType(filenameExtension: $0) }; p.allowsOtherFileTypes = true
        return p.runModal() == .OK ? p.urls : []
    }

    // MARK: Playback

    func play() { guard !isPlaying else { return }; if time >= range.upperBound - 0.05 || time < range.lowerBound { time = range.lowerBound }; isPlaying = true; if player.currentItem != nil { player.playImmediately(atRate: rate) } }
    func pause() { isPlaying = false; player.pause() }
    func toggle() { rate = 1; isPlaying ? pause() : play() }
    func shuttle(_ d: Int) { if d == 0 { pause(); return }; rate = d > 0 ? (isPlaying && rate > 0 ? min(rate * 2, 8) : 1) : (isPlaying && rate < 0 ? max(rate * 2, -8) : -1); isPlaying = true; if player.currentItem != nil { player.rate = rate } }
    func step(_ n: Int) { pause(); time = min(max((time * fps).rounded() / fps + Double(n) / fps, 0), duration) }
    func jump(_ t: Double) { time = min(max(t, 0), duration) }
    private func seek() { guard player.currentItem != nil else { return }; player.seek(to: CMTime(seconds: time, preferredTimescale: 90_000), toleranceBefore: .zero, toleranceAfter: .zero) }
    /// Called by the screen's refresh.
    func tick(_ dt: Double) {
        guard isPlaying else { return }
        ticking = true; defer { ticking = false }
        if player.currentItem != nil { let t = player.currentTime().seconds; if t.isFinite { time = t } } else { time += dt * Double(rate) }
        if rate > 0, time >= range.upperBound || time < 0 { pause(); time = range.upperBound } else if rate < 0, time <= 0 { pause(); time = 0 }
    }
    func markIn() { edit("Set start") { $0.inPoint = self.time; if let o = $0.outPoint, o <= self.time { $0.outPoint = nil } } }
    func markOut() { edit("Set end") { $0.outPoint = self.time; if let i = $0.inPoint, i >= self.time { $0.inPoint = nil } } }

    // MARK: Sync

    func link(_ id: UUID, _ name: String = "Change sync", note: String = "Set by hand", _ f: (inout SyncLink) -> Void) {
        edit(name, key: "sync\(id)") { p in if let i = p.sources.firstIndex(where: { $0.id == id }) { f(&p.sources[i].link); p.sources[i].syncNote = note } }
    }
    func autoSync(_ id: UUID) {
        guard let r = loaded.data[id] else { return }; busy = "Comparing speeds"; var l = loaded; l.project.sources.removeAll { $0.id == id }
        Task { let (k, note) = await Task.detached { l.sync(r) }.value; busy = nil; if note.hasPrefix("Not lined") { message = "No clear match was found. Line it up by hand by dragging the graph." } else { link(id, note: note) { $0 = k } } }
    }

    // MARK: Export

    func suggestedName(_ p: Project) -> String { (p.clips.first.map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension } ?? p.name) + " gauges" + (p.export.format.ext.isEmpty ? "" : "." + p.export.format.ext) }
    func export() {
        let s = NSSavePanel(), e = project.export.format.ext; s.nameFieldStringValue = suggestedName(project); s.message = e.isEmpty ? "Choose a name for the folder of pictures." : "Choose where to save the video."
        if !e.isEmpty, let t = UTType(filenameExtension: e) { s.allowedContentTypes = e == "mp4" ? [t, .quickTimeMovie] : [t] }
        guard s.runModal() == .OK, let u = s.url else { return }
        jobs.append(ExportJob(name: u.lastPathComponent, url: u, loaded: loaded, project: project)); panel = .export; run()
    }
    /// The current layout on each of many clips, using their own data.
    func batch() {
        let clips = choose(Array(TelemetryFile.videoExtensions), title: "Choose clips to export with this layout."); guard !clips.isEmpty else { return }
        let f = NSOpenPanel(); f.canChooseDirectories = true; f.canChooseFiles = false; f.canCreateDirectories = true; f.message = "Choose a folder for the finished videos."; guard f.runModal() == .OK, let folder = f.url else { return }
        for c in clips {
            var p = project; p.clips = [c.path]; p.sources = [SourceRef(kind: .clips, name: "Camera")]; p.inPoint = nil; p.outPoint = nil; for i in p.gauges.indices { p.gauges[i].source = nil; p.gauges[i].data = TrimRange(); p.gauges[i].visible = TrimRange() }
            var u = folder.appendingPathComponent(suggestedName(p)), n = 2; while FileManager.default.fileExists(atPath: u.path) || jobs.contains(where: { $0.url == u }) { u = folder.appendingPathComponent("\((suggestedName(p) as NSString).deletingPathExtension) \(n)" + (p.export.format.ext.isEmpty ? "" : "." + p.export.format.ext)); n += 1 }
            jobs.append(ExportJob(name: u.lastPathComponent, url: u, loaded: nil, project: p))
        }
        panel = .export; run()
    }
    func run() {
        guard !jobs.contains(where: { if case .running = $0.state { return true }; return false }), let i = jobs.firstIndex(where: { $0.state == .waiting }) else { return }
        let j = jobs[i]; jobs[i].state = .running(0); pause()
        Task {
            @MainActor func update(_ s: ExportJob.State) { if let k = jobs.firstIndex(where: { $0.id == j.id }) { jobs[k].state = s } }
            do {
                let l: LoadedProject; var p = j.project
                if let q = j.loaded { l = q } else { l = await LoadedProject.load(p); p.gauges = Preset.trimmed(p.gauges, for: l.environment(p)); if l.timeline.isBlank { throw ExportError.failed(l.problems.first ?? "the clip couldn't be opened") } }
                let final = p
                let r = try await Task.detached(priority: .userInitiated) { try await Exporter.export(l, final, to: j.url, overwrite: true, cancel: j.cancel) { v in Task { @MainActor in if !j.cancel.isCancelled { if let k = self.jobs.firstIndex(where: { $0.id == j.id }), case .running = self.jobs[k].state { self.jobs[k].state = .running(v) } } } } }.value
                update(.done(([String(format: "%d frames in %.0f s", r.frames, r.seconds)] + l.problems + r.warnings).joined(separator: "\n")))
            } catch { update(.failed(error.localizedDescription)) }
            run()
        }
    }
    func screenshot(transparent: Bool = false) {
        let s = NSSavePanel(); s.allowedContentTypes = [.png]; s.nameFieldStringValue = "\(project.name) \(Int(time)) s.png"; guard s.runModal() == .OK, let u = s.url else { return }
        let l = loaded, p = project, t = time, m = maps
        Task { do { try Exporter.png(try await Exporter.still(l, p, at: t, maps: m, transparent: transparent), to: u) } catch { message = error.localizedDescription } }
    }
    func exportData(_ id: UUID, gpx: Bool) {
        guard let d = environment.sources.first(where: { $0.id == id }) else { return }
        do {
            if gpx {
                guard d.data.track.times.count > 1 else { message = "This data has no route to save."; return }
                let s = NSSavePanel(); s.nameFieldStringValue = (d.name as NSString).deletingPathExtension + ".gpx"; guard s.runModal() == .OK, let u = s.url else { return }
                let a = d.link.data(range.lowerBound), b = d.link.data(range.upperBound)
                try GPXExport.text(d.data, name: project.name, within: min(a, b)...max(a, b)).write(to: u, atomically: true, encoding: .utf8)
            } else {
                let f = NSOpenPanel(); f.canChooseDirectories = true; f.canChooseFiles = false; f.canCreateDirectories = true; f.message = "Choose a folder for the CSV files."; guard f.runModal() == .OK, let u = f.url else { return }
                for s in d.data.recording.streams { try CSVExport.text(s).write(to: u.appendingPathComponent(s.id.map { $0.isLetter || $0.isNumber ? String($0) : "_" }.joined() + ".csv"), atomically: true, encoding: .utf8) }
            }
        } catch { message = error.localizedDescription }
    }
}
