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

    /// Reads the arc back from the picture: how far round does the orange go?
    func measuredFraction(_ f: Frame, _ g: ArcGauge) -> Double {
        let r = g.frame(in: CGSize(width: f.w, height: f.h)), cx = r.midX, cy = Double(f.h) - r.midY, rad = r.width * 0.40
        var last = 0.0
        for i in 0...700 {
            let k = Double(i) / 700, a = .pi / 2 + .pi * 0.7 - .pi * 1.4 * k
            let c = f.rgb(Int(cx + cos(a) * rad), Int(cy - sin(a) * rad))
            if c[0] > 190, c[2] < 110 { last = k }
        }
        return last
    }

    func testGaugeInTheVideoMatchesTrueSpeedFromStartToEnd() async throws {
        var o = GoProFixture.Options(); o.seconds = 40
        let source = temp(), out = temp()
        try await GoProFixture.make(source, o)
        let overlay = try XCTUnwrap(SpeedOverlay(recording: try GoProReader.read(url: source), unit: .kmh))
        let result = try await Exporter.burn(input: source, output: out, overlay: overlay)
        let made = try await frames(out, every: 45), original = try await frames(source, every: 45)
        XCTAssertEqual(made.all, original.all); XCTAssertEqual(result.frames, original.all)
        for (f, s) in zip(made.picked, original.picked) {
            XCTAssertEqual(f.time, s.time, accuracy: 0.0005)
            // The round line cap reaches slightly past the value, hence the small allowance.
            let cap = 0.055 / 2 / 0.40 / (.pi * 1.4)
            XCTAssertEqual(measuredFraction(f, overlay.gauge) - cap, GoProFixture.speed(f.time) * 3.6 / overlay.gauge.maximum, accuracy: 0.008, "at \(f.time) s")
        }
    }

    func testPictureOutsideTheGaugeAndSoundAreKept() async throws {
        var o = GoProFixture.Options(); o.seconds = 4
        let source = temp(), out = temp("mov")
        try await GoProFixture.make(source, o)
        let overlay = try XCTUnwrap(SpeedOverlay(recording: try GoProReader.read(url: source), unit: .mph))
        _ = try await Exporter.burn(input: source, output: out, overlay: overlay)
        let a = try await frames(source, every: 60).picked, b = try await frames(out, every: 60).picked
        for (x, y) in zip(a, b) { for p in [(900, 60), (1100, 300), (700, 650)] {
            for (m, n) in zip(x.rgb(p.0, p.1), y.rgb(p.0, p.1)) { XCTAssertEqual(m, n, accuracy: 4) } } }
        for u in [source, out] {
            let t = try await AVURLAsset(url: u).loadTracks(withMediaType: .audio)
            XCTAssertEqual(t.count, 1)
            let d = try await t[0].load(.timeRange).duration.seconds
            XCTAssertEqual(d, 4, accuracy: 0.1)
        }
    }

    func testUpsideDownClipIsTurnedUpright() async throws {
        var o = GoProFixture.Options(); o.seconds = 2; o.rotation = 180
        let source = temp(), out = temp()
        try await GoProFixture.make(source, o)
        let overlay = try XCTUnwrap(SpeedOverlay(recording: try GoProReader.read(url: source), unit: .kmh))
        _ = try await Exporter.burn(input: source, output: out, overlay: overlay, codec: .h264)
        let f = try await frames(out, every: 30).picked[1]
        XCTAssertGreaterThan(f.rgb(1200, 40)[2], f.rgb(1200, 40)[0] + 40, "sky should be at the top")
        XCTAssertGreaterThan(measuredFraction(f, overlay.gauge), 0.3)
    }

    func testNeverOverwritesByAccident() async throws {
        var o = GoProFixture.Options(); o.seconds = 1
        let source = temp(), out = temp()
        try await GoProFixture.make(source, o)
        let before = try Data(contentsOf: source)
        let overlay = try XCTUnwrap(SpeedOverlay(recording: try GoProReader.read(url: source), unit: .kmh))
        try Data("keep".utf8).write(to: out)
        for (target, force) in [(out, false), (source, true)] {
            do { _ = try await Exporter.burn(input: source, output: target, overlay: overlay, overwrite: force); XCTFail("should refuse") } catch is ExportError {}
        }
        XCTAssertEqual(try Data(contentsOf: source), before)
        XCTAssertEqual(try Data(contentsOf: out), Data("keep".utf8))
    }

    func testScaleAndUnits() {
        XCTAssertEqual(ArcGauge.niceMaximum(72), 80); XCTAssertEqual(ArcGauge.niceMaximum(0), 5); XCTAssertEqual(ArcGauge.niceMaximum(95), 120)
        XCTAssertEqual(10 * SpeedUnit.mph.factor, 22.369, accuracy: 0.001); XCTAssertEqual(10 * SpeedUnit.kn.factor, 19.438, accuracy: 0.001)
    }
}
