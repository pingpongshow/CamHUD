import AppKit
import XCTest
@testable import GaugeKit
@testable import RenderKit
@testable import RideGaugeApp
import TelemetryFixtures
@testable import TelemetryKit

@MainActor final class AppTests: XCTestCase {
    typealias Gauge = GaugeKit.Gauge
    var files: [URL] = []
    override func tearDown() async throws { files.forEach { try? FileManager.default.removeItem(at: $0) } }
    func temp(_ e: String) -> URL { let u = FileManager.default.temporaryDirectory.appendingPathComponent("app-\(UUID().uuidString).\(e)"); files.append(u); return u }
    func clip(_ s: Double) async throws -> URL { var o = GoProFixture.Options(); o.seconds = s; o.width = 640; o.height = 360; let u = temp("mp4"); try await GoProFixture.make(u, o); return u }
    func until(_ what: String, _ t: Double = 20, _ f: @escaping () -> Bool) async { let end = Date().addingTimeInterval(t); while !f(), Date() < end { try? await Task.sleep(for: .milliseconds(20)) }; XCTAssertTrue(f(), what) }
    func demo() async -> AppModel { let m = AppModel(); m.demo(); await until("demo") { m.environment.sources.count == 1 && m.busy == nil && m.time == 45 }; return m }

    func testEditingUndoRedoAndLimits() async {
        let m = await demo(), start = m.project
        m.selection = m.project.gauges[0].id
        for i in 1...5 { m.change("Resize", key: "size") { $0.size = 0.2 + Double(i) / 100 } }        // one drag, one undo
        XCTAssertEqual(m.selected!.size, 0.25, accuracy: 1e-9); m.undo(); XCTAssertEqual(m.project, start); m.redo(); XCTAssertEqual(m.selected!.size, 0.25, accuracy: 1e-9); m.undo()
        m.duplicate(); XCTAssertEqual(m.project.gauges.count, start.gauges.count + 1); XCTAssertNotEqual(m.selection, start.gauges[0].id); m.remove(); XCTAssertEqual(m.project.gauges, start.gauges); XCTAssertNil(m.selection)
        m.selection = start.gauges[0].id; m.reorder(.max); XCTAssertEqual(m.project.gauges.last!.id, start.gauges[0].id); m.reorder(.min); XCTAssertEqual(m.project.gauges, start.gauges)
        m.change("Lock") { $0.locked = true }; m.remove(); XCTAssertEqual(m.project.gauges.count, start.gauges.count, "a locked gauge can't be deleted"); m.nudge(9, 9); XCTAssertEqual(m.selected!.x, start.gauges[0].x)
        while m.canUndo != nil { m.undo() }; XCTAssertEqual(m.project, start)
    }

    func testEveryGaugeCanBeAddedInsideThePictureAndReset() async {
        let m = await demo()
        for t in GaugeType.all {
            m.add(t); let g = m.selected!, f = GaugeRenderer.frame(g, m.environment, at: m.time, canvas: m.canvas)
            XCTAssertTrue(CGRect(origin: .zero, size: m.canvas).insetBy(dx: -1, dy: -1).contains(f), "\(t.name) \(f)")
            m.change("x") { $0.options.thickness = 2.5; $0.rotation = 20 }; m.reset(); XCTAssertEqual(m.selected!.rotation, 0, t.name); XCTAssertEqual(m.selected!.form, g.form, t.name); XCTAssertEqual(m.selected!.style, g.style, t.name)
        }
    }

    func testEveryLayoutApplies() async {
        let m = await demo()
        for p in Preset.all { m.apply(p); XCTAssertEqual(m.project.gauges.count, p.gauges.count); XCTAssertFalse(m.project.gauges.contains(where: \.hidden), "\(p.name) has gauges the demo can't fill: \(m.project.gauges.filter(\.hidden).map(\.name))") }
        m.message = nil; m.undo(); XCTAssertEqual(m.project.gauges.count, Preset.all[Preset.all.count - 2].gauges.count)
    }

    func testMouse() async throws {
        let m = await demo(); m.edit("one") { var g = Gauge(); g.x = 0.3; g.y = 0.4; g.size = 0.3; $0.gauges = [g] }; m.snaps = false
        let v = PreviewView(m, editable: true), w = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 980, height: 560), styleMask: .borderless, backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.contentView = v; v.layoutSubtreeIfNeeded()
        let r = v.canvasRect; XCTAssertEqual(r.width, 960, accuracy: 1)
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: 560 - (r.minY + y * r.height)) }
        func send(_ t: NSEvent.EventType, _ p: CGPoint, _ f: NSEvent.ModifierFlags = []) { let e = NSEvent.mouseEvent(with: t, location: p, modifierFlags: f, timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!; switch t { case .leftMouseDown: v.mouseDown(with: e); case .leftMouseDragged: v.mouseDragged(with: e); default: v.mouseUp(with: e) } }
        send(.leftMouseDown, at(0.8, 0.8)); XCTAssertNil(m.selection); send(.leftMouseUp, at(0.8, 0.8))
        send(.leftMouseDown, at(0.31, 0.41)); XCTAssertNotNil(m.selection); send(.leftMouseDragged, at(0.41, 0.51)); send(.leftMouseDragged, at(0.51, 0.61)); send(.leftMouseUp, at(0.51, 0.61))
        XCTAssertEqual(m.selected!.x, 0.5, accuracy: 0.002); XCTAssertEqual(m.selected!.y, 0.6, accuracy: 0.002)
        m.undo(); XCTAssertEqual(m.selected!.x, 0.3, accuracy: 1e-9, "one drag is one undo"); m.redo()
        let half = 0.15, kx = half * 1080 / 1920; send(.leftMouseDown, at(0.5 + kx, 0.6 + half)); send(.leftMouseDragged, at(0.5 + kx * 0.5, 0.6 + half * 0.5)); send(.leftMouseUp, at(0, 0)); XCTAssertEqual(m.selected!.size, 0.15, accuracy: 0.003)
        m.snaps = true; send(.leftMouseDown, at(0.5, 0.6)); send(.leftMouseDragged, at(0.503, 0.503)); send(.leftMouseUp, at(0, 0)); XCTAssertEqual(m.selected!.x, 0.5); XCTAssertEqual(m.selected!.y, 0.5)
        m.change("rot") { $0.rotation = 45 }; m.change("hide") { $0.hidden = true }; m.selection = nil; send(.leftMouseDown, at(0.5, 0.5)); XCTAssertNil(m.selection, "hidden gauges can't be clicked")
        w.contentView = nil
    }

    /// Open clips, add a log, trim, save, reopen, export: the whole way through.
    func testWholeJob() async throws {
        let a = try await clip(6), b = try await clip(6), m = AppModel()
        await m.addClips([a, b]); XCTAssertEqual(m.duration, 12, accuracy: 0.1); XCTAssertEqual(m.environment.sources.count, 1); XCTAssertGreaterThan(m.project.gauges.count, 2); XCTAssertEqual(m.canvas, CGSize(width: 640, height: 360))
        var x = "time (s),speed (m/s),heart rate (bpm)\n"; for i in 0...120 { x += "\(Double(i) / 10),\(GoProFixture.speed(Double(i) / 10)),\(100 + i / 10)\n" }
        let log = temp("csv"); try Data(x.utf8).write(to: log); await m.addData(log); XCTAssertEqual(m.environment.sources.count, 2); m.message = nil
        let id = m.project.sources[1].id; m.link(id) { $0.offset = 2 }; XCTAssertEqual(m.environment.sources[1].link.data(5), 3, accuracy: 1e-9)
        m.add(GaugeType.all.first { $0.name == "Heart rate" }!); XCTAssertEqual(m.environment.reading("heart rate", m.selected!, at: 5).value!, 103, accuracy: 0.2)
        m.time = 2; m.markIn(); m.time = 5; m.markOut(); XCTAssertEqual(m.range, 2...5)
        let u = temp("ridegauge"); try m.project.save(to: u); let saved = m.project, n = AppModel(); await n.openProject(u); XCTAssertEqual(n.project, saved); XCTAssertEqual(n.environment.sources.count, 2); XCTAssertFalse(n.isEdited)
        let out = temp("mp4"); n.jobs = [ExportJob(name: "x", url: out, loaded: n.loaded, project: n.project), ExportJob(name: "missing", url: temp("mp4"), loaded: nil, project: { var p = Project(); p.clips = ["/nowhere.mp4"]; return p }())]; n.run()
        await until("exports finish", 60) { n.jobs.allSatisfy { switch $0.state { case .done, .failed: true; default: false } } }
        guard case .done = n.jobs[0].state else { return XCTFail("\(n.jobs[0].state)") }; guard case .failed(let why) = n.jobs[1].state else { return XCTFail("should fail") }; XCTAssertTrue(why.contains("can't be found"), why)
        let made = await LoadedProject.adding(clips: [out], to: Project()); XCTAssertEqual(made.timeline.duration, 3, accuracy: 0.06)
        n.removeClip(b.path); await until("clip removed") { n.busy == nil && abs(n.duration - 6) < 0.1 }; n.undo(); await until("clip back") { n.busy == nil && abs(n.duration - 12) < 0.1 }
    }

    /// One layout on many clips: each keeps its own data, and gauges it can't fill are left out.
    func testManyClips() async throws {
        let a = try await clip(3), b = try await clip(5), m = AppModel(); m.edit("layout") { Preset.all.first { $0.name == "Cycling" }!.apply(to: &$0) }
        for c in [a, b] { var p = m.project; p.clips = [c.path]; p.sources = [SourceRef(kind: .clips, name: "Camera")]; m.jobs.append(ExportJob(name: c.lastPathComponent, url: temp("mp4"), loaded: nil, project: p)) }
        m.run(); await until("both finish", 60) { m.jobs.allSatisfy { if case .done = $0.state { true } else { false } } }
        for (j, s) in zip(m.jobs, [3.0, 5]) { let l = await LoadedProject.adding(clips: [j.url], to: Project()); XCTAssertEqual(l.timeline.duration, s, accuracy: 0.06) }
    }

    func testBadFilesAreExplained() async throws {
        let m = AppModel(), j = temp("gpx"); try Data("nonsense".utf8).write(to: j); await m.addData(j); XCTAssertNotNil(m.message); XCTAssertTrue(m.project.sources.isEmpty)
        m.message = nil; let v = temp("mp4"); try Data("nonsense".utf8).write(to: v); await m.addClips([v]); XCTAssertNotNil(m.message); XCTAssertNil(m.busy)
    }
}
