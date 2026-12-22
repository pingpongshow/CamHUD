import XCTest
@testable import TelemetryKit
@testable import TelemetryFixtures

final class ReaderTests: XCTestCase {
    func clip(_ change: (inout GoProFixture.Options) -> Void = { _ in }) async throws -> URL {
        var o = GoProFixture.Options(); o.width = 320; o.height = 180
        change(&o)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mp4")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        try await GoProFixture.make(url, o)
        return url
    }

    /// Largest difference between the reader and the true speed, over the whole clip.
    func worstSpeedError(_ r: Recording) throws -> Double {
        let g = try XCTUnwrap(r.stream("gps")), c = try XCTUnwrap(g.channelIndex("speed"))
        return try stride(from: 0, to: r.duration - 0.05, by: 0.033).map { t in
            abs(try XCTUnwrap(g.value(c, at: t), "no value at \(t)") - GoProFixture.speed(t))
        }.max()!
    }

    func testBothGPSFormatsStayInSyncToTheEnd() async throws {
        for gps in [GoProFixture.GPS.gps5, .gps9] {
            let r = try GoProReader.read(url: try await clip { $0.gps = gps; $0.seconds = 90 })
            XCTAssertLessThan(try worstSpeedError(r), 0.02, "\(gps)")     // m/s
            XCTAssertEqual(try XCTUnwrap(r.startDate).timeIntervalSince1970, GoProFixture.startUTC, accuracy: 0.01)
            XCTAssertEqual(r.warnings, [])
        }
    }

    func testPrefersNewerGPSWhenBothExist() async throws {
        let r = try GoProReader.read(url: try await clip { $0.gps = .both })
        XCTAssertEqual(r.streams.filter { $0.name == "GPS" }.count, 1)
        XCTAssertEqual(try XCTUnwrap(r.stream("gps")).rate, 10, accuracy: 0.2)
    }

    func testPositionKeepsFullPrecision() async throws {
        let url = try await clip()
        let g = try XCTUnwrap(try GoProReader.read(url: url).stream("gps"))
        XCTAssertEqual(g.rows[50][0], GoProFixture.latitude(g.times[50]), accuracy: 1e-7)
        XCTAssertEqual(g.rows[50][1], 151.2, accuracy: 1e-7)
        XCTAssertEqual(g.rows[50][2], 25, accuracy: 1e-3)
    }

    func testMotionAxesFollowOrientation() async throws {
        let url = try await clip()
        let a = try XCTUnwrap(try GoProReader.read(url: url).stream("accel"))
        XCTAssertEqual(a.rate, 200, accuracy: 2)
        for i in stride(from: 0, to: a.count, by: 97) {
            XCTAssertEqual(a.rows[i][0], sin(a.times[i]), accuracy: 0.01)      // recorded as -x
            XCTAssertEqual(a.rows[i][1], 2, accuracy: 0.01)
            XCTAssertEqual(a.rows[i][2], 9.81, accuracy: 0.01)
        }
    }

    func testNoValueBeforeSatelliteFix() async throws {
        let r = try GoProReader.read(url: try await clip { $0.fixAt = 4 })
        let g = try XCTUnwrap(r.stream("gps"))
        XCTAssertNil(g.value(3, at: 1)); XCTAssertNil(g.value(3, at: 3.9)); XCTAssertNotNil(g.value(3, at: 5))
        XCTAssertTrue(r.warnings.contains { $0.contains("unreliable") })
    }

    func testClipWithoutGPSStillGivesMotion() async throws {
        let r = try GoProReader.read(url: try await clip { $0.gps = .none })
        XCTAssertNil(r.stream("gps")); XCTAssertNotNil(r.stream("accel"))
        XCTAssertTrue(r.warnings.contains { $0.contains("No GPS") })
    }

    func testCutShortAndForeignFilesGiveClearErrors() async throws {
        let good = try Data(contentsOf: try await clip())
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        for bad in [Data(), Data("hello, not a video at all".utf8), good.prefix(good.count / 2), good.prefix(good.count - 50)] {
            try Data(bad).write(to: url)
            XCTAssertThrowsError(try GoProReader.read(url: url)) { XCTAssertTrue($0 is TelemetryError, "\($0)") }
        }
    }

    /// Corrupt bytes must never crash the reader. An error or a partial read are both fine.
    func testRandomDamageNeverCrashes() async throws {
        let good = try Data(contentsOf: try await clip { $0.seconds = 3; $0.gps = .both })
        let index = try XCTUnwrap(good.range(of: Data("moov".utf8), options: .backwards)).lowerBound
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        var rng = SystemRandomNumberGenerator()
        for round in 0..<400 {
            var d = good
            for _ in 0..<Int.random(in: 1...20, using: &rng) {
                let zone = round % 2 == 0 ? index..<d.count : max(0, index - 20_000)..<index    // index, then data blocks
                d[Int.random(in: zone, using: &rng)] = UInt8.random(in: 0...255, using: &rng)
            }
            try d.write(to: url)
            _ = try? GoProReader.read(url: url)
        }
    }

    func testGapsAreNotBridged() {
        var s = TelemetryStream(id: "s", name: "s", channels: [Channel("v", "")])
        s.append(time: 0, row: [0]); s.append(time: 1, row: [10]); s.append(time: 9, row: [90])
        XCTAssertEqual(s.value(0, at: 0.5), 5); XCTAssertEqual(s.value(0, at: 1), 10)
        XCTAssertNil(s.value(0, at: 5)); XCTAssertNil(s.value(0, at: 10)); XCTAssertNil(s.value(0, at: -1))
    }

    func testFieldLayouts() {
        XCTAssertEqual(GPMFItem.expand("f[3]L").map { String(decoding: $0, as: UTF8.self) }, "fffL")
        XCTAssertNil(GPMFItem.expand("[3]")); XCTAssertNil(GPMFItem.expand("f[x]"))
        XCTAssertNil(GoProReader.date(gpsu: "999999999999.000")); XCTAssertNil(GoProReader.date(gpsu: "bad"))
        XCTAssertEqual(GoProReader.date(gpsu: "240229120000.500")?.timeIntervalSince1970, 1_709_208_000.5)
    }
}
