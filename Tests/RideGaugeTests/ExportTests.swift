import AVFoundation
import XCTest
@testable import GaugeKit
@testable import RenderKit
@testable import TelemetryFixtures
@testable import TelemetryKit

final class ExportTests: XCTestCase {
    func temp(_ ext: String = "mp4") -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).\(ext)")
        addTeardownBlock { try? FileManager.default.removeItem(at: u) }
        return u
    }

    struct Frame { let time: Double; let w: Int; let h: Int; let px: [UInt8]
        func rgb(_ x: Int, _ y: Int) -> [Int] { let i = (y * w + x) * 4; return [Int(px[i + 2]), Int(px[i + 1]), Int(px[i])] } }

    func frames(_ url: URL, every n: Int) async throws -> (all: Int, picked: [Frame]) {
        let a = AVURLAsset(url: url), t = try await a.loadTracks(withMediaType: .video)[0], r = try AVAssetReader(asset: a)
        let o = AVAssetReaderTrackOutput(track: t, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA])
        r.add(o); r.startReading()
        var i = 0, out: [Frame] = []
        while let s = o.copyNextSampleBuffer() {
            guard let b = CMSampleBufferGetImageBuffer(s) else { continue }
            if i % n == 0 {
                CVPixelBufferLockBaseAddress(b, .readOnly)
                let w = CVPixelBufferGetWidth(b), h = CVPixelBufferGetHeight(b), row = CVPixelBufferGetBytesPerRow(b), p = CVPixelBufferGetBaseAddress(b)!
                var px = [UInt8](); for y in 0..<h { px += UnsafeRawBufferPointer(start: p + y * row, count: w * 4) }
                CVPixelBufferUnlockBaseAddress(b, .readOnly)
                out.append(Frame(time: CMSampleBufferGetPresentationTimeStamp(s).seconds, w: w, h: h, px: px))
            }
            i += 1
        }
        return (i, out)
    }

    /// A single plain arc whose fill can be measured in the exported picture.
    func dial() -> Gauge { var g = Gauge(); g.x = 0.12; g.y = 0.8; g.size = 0.26; g.options.maximum = 80; g.options.minimum = 0; g.options.ticks.show = false; g.options.roundCaps = false; return g }
    func measuredFraction(_ f: Frame, _ g: Gauge) -> Double {
        let k = g.size * Double(f.h), cx = g.x * Double(f.w), cy = g.y * Double(f.h); var last = 0.0
        for i in 0...900 { let q = Double(i) / 900, a = (-135 + 270 * q) * .pi / 180, c = f.rgb(Int(cx + sin(a) * k * 0.4), Int(cy - cos(a) * k * 0.4)); if c[0] > 190, c[2] < 120 { last = q } }
        return last
    }
    func project(_ clips: [URL], _ gauges: [Gauge]) async -> LoadedProject { var l = await LoadedProject.adding(clips: clips, to: Project()); l.project.gauges = gauges; return l }
    func clip(_ change: (inout GoProFixture.Options) -> Void) async throws -> URL { var o = GoProFixture.Options(); change(&o); let u = temp(); try await GoProFixture.make(u, o); return u }

    func testGaugeInTheVideoMatchesTrueSpeedFromStartToEnd() async throws {
        let source = try await clip { $0.seconds = 40 }, out = temp(), l = await project([source], [dial()])
        let result = try await Exporter.export(l, l.project, to: out)
        let made = try await frames(out, every: 45), original = try await frames(source, every: 45)
        XCTAssertEqual(made.all, original.all); XCTAssertEqual(result.frames, original.all)
        for (f, s) in zip(made.picked, original.picked) { XCTAssertEqual(f.time, s.time, accuracy: 0.0005); XCTAssertEqual(measuredFraction(f, dial()), GoProFixture.speed(f.time) * 3.6 / 80, accuracy: 0.008, "at \(f.time) s") }
    }

    func testPictureOutsideTheGaugeAndSoundAreKept() async throws {
        let source = try await clip { $0.seconds = 4 }, out = temp("mov"), l = await project([source], [dial()])
        _ = try await Exporter.export(l, l.project, to: out)
        let a = try await frames(source, every: 60).picked, b = try await frames(out, every: 60).picked
        for (x, y) in zip(a, b) { for p in [(900, 60), (1100, 300), (700, 650)] { for (m, n) in zip(x.rgb(p.0, p.1), y.rgb(p.0, p.1)) { XCTAssertEqual(m, n, accuracy: 4) } } }
        let t = try await AVURLAsset(url: out).loadTracks(withMediaType: .audio); XCTAssertEqual(t.count, 1)
        let d = try await t[0].load(.timeRange).duration.seconds; XCTAssertEqual(d, 4, accuracy: 0.1)
    }

    /// Two clips joined, cut to a part in the middle, at another size and frame rate: gauges must still be right.
    func testJoinedTrimmedResizedAndResampled() async throws {
        let one = try await clip { $0.seconds = 8.008 }, two = try await clip { $0.seconds = 8.008 }, out = temp()
        var l = await project([one, two], [dial()]); XCTAssertEqual(l.timeline.parts.count, 2)
        l.project.inPoint = 5; l.project.outPoint = 12; l.project.width = 960; l.project.height = 540; l.project.fps = 25; l.project.export.format = .h264
        l.project.sound.clipVolume = 0.5
        let result = try await Exporter.export(l, l.project, to: out), f = try await frames(out, every: 20)
        XCTAssertEqual(result.frames, 175); XCTAssertEqual(f.all, 175); XCTAssertEqual(f.picked[0].w, 960)
        let first = l.timeline.parts[1].start
        for (i, p) in f.picked.enumerated() { let t = 5 + Double(i * 20) / 25; if abs(t - first) < 0.2 { continue }
            XCTAssertEqual(measuredFraction(p, dial()), GoProFixture.speed(t < first ? t : t - first) * 3.6 / 80, accuracy: 0.012, "at \(t)") }
        let a = try await AVURLAsset(url: out).loadTracks(withMediaType: .audio)[0].load(.timeRange).duration.seconds; XCTAssertEqual(a, 7, accuracy: 0.15)
    }

    func testTransparentGreenAndPictures() async throws {
        var p = Project(); p.blankSeconds = 1; p.width = 640; p.height = 360; p.sources = [SourceRef(kind: .demo, name: "Demo")]; var g = dial(); g.options.backdrop = false; p.gauges = [g]
        let l = await LoadedProject.load(p)
        for f in [ExportSettings.Format.prores4444, .hevcAlpha] {
            p.export.format = f; p.export.timecode = true; let out = temp("mov"); _ = try await Exporter.export(l, p, to: out)
            let q = try await frames(out, every: 10).picked[0]; func alpha(_ x: Int, _ y: Int) -> Int { Int(q.px[(y * q.w + x) * 4 + 3]) }
            XCTAssertEqual(alpha(500, 100), 0, "\(f)"); let k = 0.26 * 360 * 0.4; XCTAssertGreaterThan(alpha(77, Int(288 - k)), 40, "\(f)")
            let tc = try await AVURLAsset(url: out).loadTracks(withMediaType: .timecode); XCTAssertEqual(tc.count, 1)
        }
        p.export.format = .h264; p.export.background = .green; let out = temp(); _ = try await Exporter.export(l, p, to: out)
        let c = try await frames(out, every: 10).picked[0].rgb(500, 100); XCTAssertGreaterThan(c[1], 230); XCTAssertLessThan(c[0], 40)
        p.export.format = .png; let folder = temp("frames"); _ = try await Exporter.export(l, p, to: folder)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, 30)
    }

    /// Short music repeats to the end over a silenced clip, and another video plays inside a gauge.
    func testMusicAndVideoInPicture() async throws {
        let source = try await clip { $0.seconds = 6 }, wav = temp("wav"), out = temp(), rate = 48000.0
        do { let f = try AVAudioFile(forWriting: wav, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16])
            let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 96000)!; b.frameLength = 96000; for i in 0..<96000 { b.floatChannelData![0][i] = Float(sin(Double(i) / rate * 880 * .pi) * 0.5) }; try f.write(from: b) }
        var g = GaugeType.all.first { $0.name == "Video in picture" }!.make(); g.options.content = source.path; g.x = 0.75; g.y = 0.3
        var l = await project([source], [g]); l.project.sound.path = wav.path; l.project.sound.clipVolume = 0; l.project.sound.volume = 1
        _ = try await Exporter.export(l, l.project, to: out)
        let asset = AVURLAsset(url: out), t = try await asset.loadTracks(withMediaType: .audio)[0], r = try AVAssetReader(asset: asset), o = AVAssetReaderTrackOutput(track: t, outputSettings: [AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false]); r.add(o); r.startReading()
        var all: [Int16] = []; while let b = o.copyNextSampleBuffer(), let d = CMSampleBufferGetDataBuffer(b) { var x = [Int16](repeating: 0, count: CMBlockBufferGetDataLength(d) / 2); CMBlockBufferCopyDataBytes(d, atOffset: 0, dataLength: x.count * 2, destination: &x); all += x }
        func level(_ a: Double, _ b: Double) -> Int { let n = Double(all.count) / 6; return all[Int(a * n)..<Int(b * n)].map { abs(Int($0)) }.max() ?? 0 }
        XCTAssertGreaterThan(level(0.5, 1), 9000); XCTAssertGreaterThan(level(3, 3.5), 9000, "music should repeat"); XCTAssertLessThan(level(5.8, 5.95), 4000, "music should fade out")
        let f = try await frames(out, every: 60).picked[1], sky = f.rgb(Int(0.75 * Double(f.w)), Int(0.2 * Double(f.h))), road = f.rgb(Int(0.75 * Double(f.w)), Int(0.42 * Double(f.h)))
        XCTAssertGreaterThan(sky[2], road[2] + 30, "the small video shows its own ground above the main one's")
    }

    func testUpsideDownClipIsTurnedUpright() async throws {
        let source = try await clip { $0.seconds = 2; $0.rotation = 180 }, out = temp(); var l = await project([source], [dial()]); l.project.export.format = .h264
        _ = try await Exporter.export(l, l.project, to: out)
        let f = try await frames(out, every: 30).picked[1]
        XCTAssertGreaterThan(f.rgb(1200, 40)[2], f.rgb(1200, 40)[0] + 40, "sky should be at the top"); XCTAssertGreaterThan(measuredFraction(f, dial()), 0.3)
    }

    func testNeverOverwritesByAccidentAndCancels() async throws {
        let source = try await clip { $0.seconds = 1 }, out = temp(), before = try Data(contentsOf: source), l = await project([source], [dial()])
        try Data("keep".utf8).write(to: out)
        for (target, force) in [(out, false), (source, true)] { do { _ = try await Exporter.export(l, l.project, to: target, overwrite: force); XCTFail("should refuse") } catch is ExportError {} }
        let stop = CancelFlag(); stop.cancel(); do { _ = try await Exporter.export(l, l.project, to: out, overwrite: true, cancel: stop); XCTFail("should stop") } catch is ExportError {}
        XCTAssertEqual(try Data(contentsOf: source), before); XCTAssertEqual(try Data(contentsOf: out), Data("keep".utf8))
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: out.deletingLastPathComponent().path).contains { $0.hasPrefix(".ridegauge") }, "leftover file")
    }

    func testPresetsFitTheirDataAndThePicture() throws {
        let e = GaugeTests.environment(), size = CGSize(width: 1920, height: 1080)
        for p in Preset.all {
            XCTAssertGreaterThan(p.gauges.count, 2)
            for g in p.gauges {
                XCTAssertTrue(Preset.hasData(g, e), "\(p.name): \(g.name) has no data"); let r = GaugeRenderer.frame(g, e, at: 60, canvas: size)
                if g.options.square && g.size > 1 { continue }
                XCTAssertTrue(CGRect(origin: .zero, size: size).insetBy(dx: -2, dy: -2).contains(r), "\(p.name): \(g.name) leaves the picture \(r)")
            }
            for (i, a) in p.gauges.enumerated() { for b in p.gauges.dropFirst(i + 1) where a.size < 1 && b.size < 1 { let o = GaugeRenderer.frame(a, e, at: 60, canvas: size).intersection(GaugeRenderer.frame(b, e, at: 60, canvas: size)); XCTAssertLessThan(o.isNull ? 0 : o.width * o.height, 700, "\(p.name): \(a.name) covers \(b.name)") } }
        }
        if let folder = ProcessInfo.processInfo.environment["RIDEGAUGE_SHEET"] {
            for p in Preset.all {
                var q = Project(); p.apply(to: &q); q.export.background = .black
                let env = GaugeEnvironment(sources: e.sources, look: q.look, laps: e.laps, range: 0...180, media: GaugeTests.TestMedia()), c = Painter(q, env, size: CGSize(width: 1280, height: 720), line: nil).picture(nil, at: 60)
                try Exporter.png(c, to: URL(fileURLWithPath: folder).appendingPathComponent("preset-\(p.name).png"))
            }
        }
    }

    func testProjectsAndPatternsSurviveSaving() throws {
        let folder = temp("folder"); try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var p = Project(); Preset.all[2].apply(to: &p); p.gauges[0].data.start = 3; p.sources = [SourceRef(kind: .demo, name: "Demo")]; p.inPoint = 4
        let u = folder.appendingPathComponent("a.ridegauge"); try p.save(to: u); XCTAssertEqual(try Project.open(u), p)
        try SavedPatterns.save(p, name: "My/one", folder); XCTAssertEqual(SavedPatterns.names(folder), ["My-one"])
        var q = Project(); SavedPatterns.apply(try SavedPatterns.load("My-one", folder), to: &q); XCTAssertEqual(q.gauges.count, p.gauges.count); XCTAssertNil(q.gauges[0].data.start); XCTAssertNil(q.inPoint); XCTAssertEqual(q.look, p.look)
        try Data(#"{"gauges":[{"name":"a"},{"name":"b"}],"sources":[{},{}]}"#.utf8).write(to: u); let bare = try Project.open(u); XCTAssertEqual(Set(bare.gauges.map(\.id)).count, 2); XCTAssertEqual(Set(bare.sources.map(\.id)).count, 2)
        try Data("junk".utf8).write(to: u); XCTAssertThrowsError(try Project.open(u))
    }

    func testDataFilesLineUpByThemselves() async throws {
        let source = try await clip { $0.seconds = 40; $0.width = 320; $0.height = 180 }, l = await project([source], [])
        var x = "time (s),speed (m/s)\n"; for i in 0...3000 { let t = Double(i) / 10; x += "\(t),\(GoProFixture.speed(t - 100) * (abs(t - 120) < 25 ? 1 : 0.3 + 0.1 * sin(t)))\n" }   // the clip starts 100 s into this log
        let f = temp("csv"); try Data(x.utf8).write(to: f)
        let m = try l.adding(data: f); XCTAssertEqual(m.project.sources.last!.link.data(0), 100, accuracy: 0.15, m.project.sources.last!.syncNote)
        let g = temp("gpx"), start = GoProFixture.startUTC - 60; var s = "<gpx><trk><trkseg>"; for i in 0...200 { s += "<trkpt lat=\"45\" lon=\"7\"><time>\(Date(timeIntervalSince1970: start + Double(i)).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)))</time></trkpt>" }
        try Data((s + "</trkseg></trk></gpx>").utf8).write(to: g); XCTAssertEqual(try l.adding(data: g).project.sources.last!.link.data(0), 60, accuracy: 0.05)
    }

    /// In 360 video a gauge in the middle of the screen lands where the viewer looks.
    func testPanoramaPlacesGauges() {
        var p = Project(); p.export.background = .black; p.panorama.enabled = true; p.panorama.yaw = 90; p.panorama.pitch = 0; var g = Gauge(); g.style = .color; g.options.warnAbove = -1; g.size = 0.5; p.gauges = [g]
        let e = GaugeTests.environment(), i = Painter(p, e, size: CGSize(width: 1600, height: 800), line: nil).picture(nil, at: 60), d = CFDataGetBytePtr(i.dataProvider!.data!)!
        func red(_ x: Int, _ y: Int) -> Int { Int(d[y * i.bytesPerRow + x * 4 + 2]) }
        let lit = (0..<1600).filter { x in (0..<800).contains { red(x, $0) > 120 } }; XCTAssertFalse(lit.isEmpty)
        XCTAssertEqual(Double(lit.first! + lit.last!) / 2, 1200, accuracy: 6)      // 90 degrees right of centre
        let rows = (0..<800).filter { y in (0..<1600).contains { red($0, y) > 120 } }; XCTAssertEqual(Double(rows.first! + rows.last!) / 2, 400, accuracy: 6)
    }
}
