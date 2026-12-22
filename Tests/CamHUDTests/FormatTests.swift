import XCTest
@testable import TelemetryKit
@testable import TelemetryFixtures

/// Every format is written here from its published layout, then read back and compared with the known values.
final class FormatTests: XCTestCase {
    @nonobjc func file(_ ext: String, _ d: Data) throws -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).\(ext)")
        addTeardownBlock { try? FileManager.default.removeItem(at: u) }
        try d.write(to: u); return u
    }
    @nonobjc func file(_ ext: String, _ s: String) throws -> URL { try file(ext, Data(s.utf8)) }
    func le<T: FixedWidthInteger>(_ v: T) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
    func f64(_ v: Double) -> Data { le(v.bitPattern) }
    func speed(_ t: Double) -> Double { GoProFixture.speed(t) }

    func check(_ r: Recording, _ id: String, tolerance: Double, from: Double = 1, to: Double = 28, _ truth: (Double) -> Double, line: UInt = #line) throws {
        let s = try XCTUnwrap(DataSet(r).series(id), "no \(id)", line: line)
        for t in stride(from: from, to: to, by: 0.37) { XCTAssertEqual(try XCTUnwrap(s.value(at: t), "no \(id) at \(t)", line: line), truth(t), accuracy: tolerance, "\(id) at \(t)", line: line) }
    }

    func iso(_ t: Double) -> String { Date(timeIntervalSince1970: GoProFixture.startUTC - 0.25 + t).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)) }

    /// Garmin flight decks: a # line, then units, then names. Local time with an offset, and blank cells until the GPS is ready.
    func testGarminFlightDeckLog() throws {
        var s = "#airframe_info, log_version=\"1.00\", airframe_name=\"Test\",\n"
        s += "#yyy-mm-dd, hh:mm:ss,   hh:mm,  ident,      degrees,      degrees, ft Baro,  inch,  ft msl, deg C,     kt,     kt,     fpm,    deg,    deg,      G,      G,   deg,   deg, volts,  amps,   gals,      gph,   deg F,     psi,    rpm,  deg F,  ft wgs,  kt,    kt,   deg,   enum,\n"
        s += "  Lcl Date, Lcl Time, UTCOfst, AtvWpt,     Latitude,    Longitude,    AltB, BaroA,  AltMSL,   OAT,    IAS, GndSpd,    VSpd,  Pitch,   Roll,  LatAc, NormAc,   HDG,   TRK, volt1,  amp1,  FQtyL, E1 FFlow, E1 OilT, E1 OilP, E1 RPM, E1 CHT1,  AltGPS, TAS, WndSpd, WndDr, GPSfix,\n"
        for i in 0..<60 { let clock = String(format: "2026-05-28, 23:59:%02d", i)
            s += i < 5 ? "\(clock),        ,       ,             ,             ,  1000.0, 29.92,        ,  15.0,   0.0,       ,        ,       ,       ,       ,       ,      ,      ,  28.1,   1.0,  20.0,      9.0,  180.0,   55.0, 2300.0,  350.0,        ,    ,       ,      ,   ,\n"
                : "\(clock),  -07:00,   KABC,   10.0000000, \(String(format: "%.7f", 20 + Double(i) * 0.0005)),  1000.0, 29.92,  1010.0,  15.0,  110.0,  100.0,   300.0,   5.0,  10.0,  0.10,  1.02,  90.0,  91.0,  28.1,   1.0,  20.0,      9.0,  180.0,   55.0, 2300.0,  350.0,   910.0, 115.0,  10.0, 270.0, 3D,\n" }
        let r = try TelemetryFile.read(url: file("csv", s)), d = DataSet(r)
        XCTAssertEqual(r.startDate?.timeIntervalSince1970 ?? 0, ISO8601DateFormatter().date(from: "2026-05-29T06:59:00Z")!.timeIntervalSince1970, accuracy: 1, "local time less its offset, for blank rows too")
        let truth: [(String, Double, Double)] = [("speed", 100 * 0.514444, 0.01), ("ias", 110 * 0.514444, 0.01), ("tas", 115 * 0.514444, 0.01), ("alt", 1010 * 0.3048, 0.01), ("baro alt", 1000 * 0.3048, 0.01), ("vertical speed", 300 * 0.00508, 0.001), ("temperature", 15, 0.01), ("oil temperature", 82.222, 0.01), ("oil pressure", 55 * 6894.757, 1), ("engine", 2300, 0.1), ("roll", 10, 0.01), ("pitch", 5, 0.01), ("heading", 90, 0.01), ("bearing", 91, 0.01), ("slip", 0.98, 0.01), ("wind speed", 5.144, 0.01), ("barometer setting", 29.92, 0.001), ("battery volts", 28.1, 0.01), ("_e1 cht1", 350, 0.1), ("_fqtyl", 20, 0.1)]
        for (k, want, slack) in truth { XCTAssertEqual(d.series(k)?.value(at: 30) ?? Double.nan, want, accuracy: slack, k) }
    }

    func testGPXWithHeartRateAndSpeedFromPositions() throws {
        var x = "<?xml version=\"1.0\"?><gpx creator=\"Test\" xmlns:t=\"x\"><trk><trkseg>", lat = 45.0
        for i in 0...300 {
            let t = Double(i) / 10
            if i > 0 { lat += speed(t - 0.05) * 0.1 / (6_371_008.8 * .pi / 180) }
            x += "<trkpt lat=\"\(lat)\" lon=\"7\"><ele>\(100 + t)</ele><time>\(iso(t))</time><extensions><t:TrackPointExtension><t:hr>\(100 + i / 10)</t:hr><t:atemp>21</t:atemp></t:TrackPointExtension></extensions></trkpt>"
        }
        let r = try TelemetryFile.read(url: try file("gpx", x + "</trkseg></trk></gpx>"))
        XCTAssertEqual(r.startDate!.timeIntervalSince1970, GoProFixture.startUTC - 0.25, accuracy: 0.002)
        try check(r, "speed", tolerance: 0.21, speed); try check(r, "heart rate", tolerance: 1) { 100 + $0 }
        try check(r, "vertical speed", tolerance: 0.05, from: 3, to: 27) { _ in 1 }; try check(r, "bearing", tolerance: 0.1) { _ in 0 }
    }

    func testTCXAndKML() throws {
        var x = "<TrainingCenterDatabase><Track>", k = "<kml xmlns:gx=\"g\"><Document><gx:Track>"
        for i in 0...30 {
            x += "<Trackpoint><Time>\(iso(Double(i)))</Time><Position><LatitudeDegrees>45</LatitudeDegrees><LongitudeDegrees>\(7 + Double(i) / 1e4)</LongitudeDegrees></Position><HeartRateBpm><Value>\(90 + i)</Value></HeartRateBpm><Cadence>80</Cadence><Extensions><ns3:TPX><ns3:Watts>200</ns3:Watts></ns3:TPX></Extensions></Trackpoint>"
            k += "<when>\(iso(Double(i)))</when><gx:coord>\(7 + Double(i) / 1e4) 45 \(200 + i)</gx:coord>"
        }
        let r = try TelemetryFile.read(url: try file("tcx", x + "</Track></TrainingCenterDatabase>"))
        try check(r, "heart rate", tolerance: 0.01) { 90 + $0 }; try check(r, "power", tolerance: 0.01) { _ in 200 }; try check(r, "bearing", tolerance: 0.1) { _ in 90 }
        try check(try TelemetryFile.read(url: try file("kml", k + "</gx:Track></Document></kml>")), "alt", tolerance: 0.01) { 200 + $0 }
        XCTAssertThrowsError(try TelemetryFile.read(url: try file("gpx", "<gpx><trk><trkseg><trkpt lat=\"1\" lon=\"2\"/><trkpt lat=\"1\" lon=\"2\"/></trkseg></trk></gpx>")))
    }

    func testFIT() throws {
        let base = UInt32(1_000_000_000)
        func def(_ local: UInt8, _ msg: UInt16, _ f: [(UInt8, UInt8, UInt8)]) -> Data { Data([0x40 | local, 0, 0]) + le(msg) + Data([UInt8(f.count)]) + Data(f.flatMap { [$0.0, $0.1, $0.2] }) }
        var b = def(0, 20, [(253, 4, 0x86), (0, 4, 0x85), (1, 4, 0x85), (2, 2, 0x84), (3, 1, 2), (6, 2, 0x84), (7, 2, 0x84), (13, 1, 1)])
        b += def(1, 21, [(253, 4, 0x86), (0, 1, 0), (3, 4, 0x86)])
        b += Data([1]) + le(base) + Data([42]) + le(UInt32(50 << 24 | 1 << 16 | 17 << 8 | 4))
        for i in 0...30 {
            let t = Double(i)
            b += Data([0]) + le(base + UInt32(i)) + le(Int32((45 + t * 1e-4) * 2_147_483_648 / 180)) + le(Int32(7 * 2_147_483_648 / 180.0))
            b += le(UInt16((300 + 500) * 5)) + Data([i == 10 ? 0xFF : UInt8(100 + i)]) + le(UInt16(speed(t) * 1000)) + le(UInt16(250)) + le(Int8(-3))
        }
        let whole = Data([14, 0x20, 0, 0]) + le(UInt32(b.count)) + Data(".FIT".utf8) + Data([0, 0]) + b + Data([0, 0])
        let r = try TelemetryFile.read(url: try file("fit", whole))
        XCTAssertEqual(r.startDate!.timeIntervalSince1970, Double(base) + 631_065_600)
        try check(r, "speed", tolerance: 0.3, speed); try check(r, "heart rate", tolerance: 0.01) { 100 + $0 }     // the blank at 10 s is bridged
        try check(r, "temperature", tolerance: 0.01) { _ in -3 }; try check(r, "alt", tolerance: 0.01) { _ in 300 }
        try check(r, "front gear", tolerance: 0) { _ in 50 }; try check(r, "rear gear", tolerance: 0) { _ in 17 }
        let cut = try TelemetryFile.read(url: try file("fit", whole.prefix(whole.count - 200)))
        XCTAssertFalse(cut.warnings.isEmpty)
        for i in 0..<300 {      // damage must never crash
            var bad = [UInt8](whole); for k in 0..<5 { bad[14 + (i * 7919 + k * 104_729) % (bad.count - 14)] = UInt8((i * 31 + k * 17) & 255) }
            _ = try? TelemetryFile.read(url: try file("fit", Data(bad)))
        }
    }

    func testCSVVariants() throws {
        var a = "time (s),lat (deg),lon (deg),speed (mph),engine (rpm),oil temp (F),My Sensor,note (text)\n", b = "\u{FEFF}Date;Speed (km/h);Heart Rate (bpm)\n", c = "Logger v2\nVehicle, X\n\n\"utc (ms)\",\"ground speed (kn)\",\"brake pressure (psi)\"\n", d = "Time,GPS Speed,Lap\n(s),(km/h),(#)\n"
        for i in 0...300 {
            let t = Double(i) / 10, v = speed(t)
            a += "\(t),45,7,\(v * 2.2369362921),\(3000 + i),212,\(i * 2),\(t < 15 ? "warm up" : "go")\n"
            b += "\(iso(t));\(v * 3.6);120\n"; c += "\"\(Int((GoProFixture.startUTC + t) * 1000))\",\"\(v * 1.9438444924)\",\"100\"\n"; d += "\(t),\(v * 3.6),1\n"
        }
        let r = try TelemetryFile.read(url: try file("csv", a))
        try check(r, "speed", tolerance: 0.01, speed); try check(r, "oil temperature", tolerance: 0.01) { _ in 100 }; try check(r, "_my sensor", tolerance: 0.01) { $0 * 20 }
        XCTAssertEqual(r.texts.first?.value(at: 3), "warm up"); XCTAssertEqual(r.texts.first?.value(at: 20), "go"); XCTAssertNil(r.startDate)
        XCTAssertTrue(DataSet(r).available.contains("_my sensor"))
        for s in [b, c] { let r = try TelemetryFile.read(url: try file("csv", s)); try check(r, "speed", tolerance: 0.01, speed); XCTAssertEqual(r.startDate!.timeIntervalSince1970, GoProFixture.startUTC, accuracy: 0.3) }
        try check(try TelemetryFile.read(url: try file("csv", c)), "brake pressure", tolerance: 1) { _ in 689_475.7 }
        try check(try TelemetryFile.read(url: try file("csv", d)), "speed", tolerance: 0.01, speed)
        XCTAssertThrowsError(try TelemetryFile.read(url: try file("csv", "a,b\n1,2\n3,4\n")))
    }

    func testNMEAIGCAndVBOX() throws {
        func sum(_ s: String) -> String { "$\(s)*" + String(format: "%02X", s.utf8.reduce(0, ^)) }
        var n = "", g = "AXXX\nHFDTE150626\n", v = "File created on 15/06/2026 at 10:00:00\n\n[header]\nsatellites\n\n[column names]\nsats time lat long velocity heading height\n\n[data]\n"
        for i in 0...30 {
            let t = Double(i), hms = String(format: "1000%02d", i), kn = speed(t) * 1.9438444924
            n += sum(String(format: "GPRMC,%@.00,A,4530.0000,N,00700.0000,W,%.3f,90.0,150626,,", hms, kn)) + "\r\n" + sum("GPGGA,\(hms).00,4530.0000,N,00700.0000,W,1,09,0.9,123.0,M,,M,,") + "\r\n"
            g += "B\(hms)4530000N00700000WA0050000\(510 + i)\n"
            v += "009 \(hms).00 +2730.0000 +0420.0000 \(String(format: "%.3f", speed(t) * 3.6)) 90.0 +123.0\n"
        }
        for (ext, s) in [("nmea", n), ("vbo", v)] {
            let r = try TelemetryFile.read(url: try file(ext, s))
            try check(r, "speed", tolerance: 0.3, speed); try check(r, "alt", tolerance: 0.01) { _ in 123 }
            let p = try XCTUnwrap(DataSet(r).place(at: 5)); XCTAssertEqual(p.lat, 45.5, accuracy: 1e-6); XCTAssertEqual(p.lon, -7, accuracy: 1e-6)
            XCTAssertEqual(r.startDate, ISO8601DateFormatter().date(from: "2026-06-15T10:00:00Z"))
        }
        try check(try TelemetryFile.read(url: try file("igc", g)), "alt", tolerance: 0.01) { 510 + $0 }
    }

    func testInsta360() async throws {
        func video(_ d: Data) -> Data { let n = d.count; return d + le(UInt32(n)) }
        func pb(_ n: Int, _ v: UInt64) -> Data { var k = UInt64(n << 3), x = v, d = Data(); while k > 127 { d.append(UInt8(k & 127) | 128); k >>= 7 }; d.append(UInt8(k)); while x > 127 { d.append(UInt8(x & 127) | 128); x >>= 7 }; d.append(UInt8(x)); return d }
        var o = GoProFixture.Options(); o.seconds = 10; o.width = 320; o.height = 180; o.gps = .none
        let u = try file("insv", Data()); try FileManager.default.removeItem(at: u); try await GoProFixture.video(u, o)
        for raw in [false, true] {
            let start = 1_780_000_000.0, clock = 5_000_000.0     // ms on the camera's own clock
            var gps = Data(), gyro = Data(), exposure = Data()
            for i in 0...100 {
                let t = Double(i) / 10, s = start + t
                let ms = UInt16(((s - floor(s)) * 1000).rounded())
                let parts: [Data] = [le(UInt64(s)), le(ms), Data("A".utf8), f64(33.5), Data("S".utf8), f64(151), Data("E".utf8), f64(speed(t)), f64(90), f64(12)]
                parts.forEach { gps += $0 }
            }
            for i in 0..<2000 {
                let t = Double(i) / 200, a = [0, 0, 1.0], w = [sin(t), 0, 0]
                if raw { gyro += le(UInt64((clock + t * 1000) * 1000)); for x in a { gyro += le(UInt16(32768 + x / 16 * 32768)) }; for x in w { gyro += le(UInt16((32768 + x * 180 / .pi / 2000 * 32768).rounded())) } }
                else { gyro += le(UInt64(clock + t * 1000)) + (a + w).reduce(Data()) { $0 + f64($1) } }
            }
            for i in 0..<300 { let ms = clock + Double(i) * 1000 / 30; exposure += le(UInt64(ms)); exposure += f64(1 / 240) }
            let first: Double = clock * (raw ? 1000 : 1)
            var meta = Data([0x12, 2]); meta += Data("X4".utf8); meta += pb(7, UInt64(start * 1000)); meta += pb(24, UInt64(first))
            if raw { meta += pb(62, 1) }
            var body = Data()
            for (id, d) in [(1, meta), (3, gyro), (4, exposure), (7, gps)] as [(UInt8, Data)] { body += d + Data([id == 1 ? 1 : 0, id]) + le(UInt32(d.count)) }
            let foot: [Data] = [Data(count: 32), le(UInt32(body.count + 72)), le(UInt32(3)), Data(Insta360Reader.magic)]
            var trailer = body; foot.forEach { trailer += $0 }
            let f = try file("insv", try Data(contentsOf: u) + trailer)
            let r = try TelemetryFile.read(url: f)
            XCTAssertEqual(r.device, "Insta360 X4"); XCTAssertEqual(r.duration, 10, accuracy: 0.1); XCTAssertEqual(r.startDate!.timeIntervalSince1970, start)
            try check(r, "speed", tolerance: 0.02, to: 9, speed); try check(r, "gyro x", tolerance: 0.01, to: 9) { sin($0) }; try check(r, "accel z", tolerance: 0.01, to: 9) { _ in 9.80665 }
            XCTAssertEqual(try XCTUnwrap(DataSet(r).place(at: 3)).lat, -33.5)
            var bad = [UInt8](try Data(contentsOf: f)); let n = bad.count
            for i in 0..<120 { bad[n - 1 - 33 - (i * 7919) % (trailer.count - 40)] = UInt8(i); _ = try? TelemetryFile.read(url: try file("insv", Data(bad))) }
        }
    }

    func testDJIFrameDataAndSubtitles() async throws {
        func key(_ n: Int, _ w: Int) -> Data { let k = n << 3 | w; return k > 127 ? Data([UInt8(k & 127) | 128, UInt8(k >> 7)]) : Data([UInt8(k)]) }
        func v(_ n: Int, _ x: Int) -> Data { var u = UInt64(bitPattern: Int64(x)), d = key(n, 0); while u > 127 { d.append(UInt8(u & 127) | 128); u >>= 7 }; d.append(UInt8(u)); return d }
        func m(_ n: Int, _ b: Data) -> Data { var c = b.count, d = key(n, 2); while c > 127 { d.append(UInt8(c & 127) | 128); c >>= 7 }; d.append(UInt8(c)); return d + b }
        func d(_ n: Int, _ x: Double) -> Data { key(n, 1) + f64(x) }
        func f(_ n: Int, _ x: Double) -> Data { key(n, 5) + le(Float(x).bitPattern) }
        var o = GoProFixture.Options(); o.seconds = 12; o.width = 320; o.height = 180
        let u = try file("mp4", Data()); try FileManager.default.removeItem(at: u); try await GoProFixture.video(u, o)
        let frames = (0..<12).map { i -> Data in
            let t = Double(i) * 1.001
            func all(_ x: Data...) -> Data { x.reduce(into: Data()) { $0 += $1 } }
            let stamp = "2026-06-15 10:00:" + String(format: "%02d", i)
            let gps = all(m(1, all(v(1, 0), d(2, 0.5), d(3, -1))), v(2, 120_000), v(3, 0), m(6, m(1, Data(stamp.utf8))))
            let drone = all(m(2, all(f(1, speed(t)), f(2, 0), f(3, -1))), m(3, all(v(1, -50), v(2, 100), v(3, 900))), m(4, gps), m(5, f(1, 42_000)))
            let camera = all(m(3, f(1, 200)), m(4, m(1, Data([1, 0xF0, 1]))))
            return m(1, m(1, Data("dvtm_ac203.proto".utf8))) + m(3, m(2, camera) + m(3, drone))
        }
        try GoProFixture.addTrack(u, frames, format: "djmd")
        let r = try TelemetryFile.read(url: u)
        XCTAssertEqual(r.device, "DJI ac203")
        try check(r, "relative alt", tolerance: 0.01, to: 10) { _ in 42 }; try check(r, "iso", tolerance: 0, to: 10) { _ in 200 }; try check(r, "shutter", tolerance: 1e-6, to: 10) { _ in 1 / 240 }
        try check(r, "speed", tolerance: 0.4, to: 10, speed)
        XCTAssertEqual(try XCTUnwrap(DataSet(r).place(at: 3)).lat, 0.5 * 180 / .pi, accuracy: 1e-9)

        var a = "", b = ""
        for i in 0..<30 {
            let stamp = String(format: "00:00:%02d,000 --> 00:00:%02d,900", i, i)
            a += "\(i + 1)\n\(stamp)\n<font size=\"28\">FrameCnt: \(i)\n2026-06-15 10:00:\(String(format: "%02d", i)).000\n[iso: 100] [shutter: 1/500.0] [fnum: 1.7] [latitude: 45.5] [longitude: 7.25] [rel_alt: \(i).0 abs_alt: 300.0] [ct: 5600] </font>\n\n"
            b += "\(i + 1)\r\n\(stamp)\r\nF/2.8, SS 500, ISO 100, EV 0, GPS (7.2500, 45.5000, 15), D 20.0m, H \(i).0m, H.S 5.00m/s, V.S 1.0m/s \r\n\r\n"
        }
        for s in [a, b] {
            let r = try TelemetryFile.read(url: try file("srt", s))
            try check(r, "relative alt", tolerance: 0.01) { $0 }; try check(r, "shutter", tolerance: 1e-6) { _ in 1 / 500 }; try check(r, "iso", tolerance: 0) { _ in 100 }
            XCTAssertEqual(try XCTUnwrap(DataSet(r).place(at: 3)).lat, 45.5); XCTAssertEqual(try XCTUnwrap(DataSet(r).place(at: 3)).lon, 7.25)
        }
    }

    func testFliteJSONShapesAndLinks() throws {
        let points = (0...30).map { "{\"timestamp\":\(1_780_000_000_000 + $0 * 1000),\"location\":{\"latitude\":45,\"longitude\":7},\"speed\":\($0),\"batteryLevel\":\(100 - $0),\"motorTemp\":40}" }.joined(separator: ",")
        let r = try TelemetryFile.read(url: try file("json", "{\"session\":{\"name\":\"x\",\"points\":[\(points)]}}"))
        try check(r, "battery", tolerance: 0.01) { 100 - $0 }; try check(r, "motor temperature", tolerance: 0.01) { _ in 40 }; try check(r, "speed", tolerance: 0.01) { $0 }
        let list = { (f: (Int) -> Int) in (0...30).map { "\(f($0))" }.joined(separator: ",") }
        try check(try TelemetryFile.read(url: try file("json", "{\"data\":{\"time\":[\(list { $0 })],\"power\":[\(list { $0 * 10 })]}}")), "power", tolerance: 0.01) { $0 * 10 }
        XCTAssertNotNil(FliteReader.check("https://app-api.fliteboard.com/share/abc?x=1"))
        for bad in ["http://app-api.fliteboard.com/a", "https://app-api.fliteboard.com.evil.com/a", "https://a@evil.com/app-api.fliteboard.com", "file:///etc/passwd", "https://x:y@app-api.fliteboard.com/a"] { XCTAssertNil(FliteReader.check(bad), bad) }
    }

    // MARK: Worked-out values

    /// Rides a circle of known size at a steady pace.
    func circuit(radius: Double = 50, speed v: Double = 12, seconds: Double = 130, hz: Double = 10) -> DataSet {
        var g = TelemetryStream(id: "gps", name: "GPS", channels: ["lat", "lon", "alt", "speed"].map { Channel($0, "") })
        let k = 6_371_008.8 * Double.pi / 180
        for i in 0...Int(seconds * hz) {
            let t = Double(i) / hz, a = v * t / radius
            g.append(time: t, row: [45 + radius * cos(a) / k, 7 + radius * sin(a) / k / cos(45 * .pi / 180), 100 + 5 * (1 - cos(a)), v])
        }
        return DataSet(Recording(device: "t", duration: seconds, streams: [g]))
    }

    func testDerivedValuesOnAKnownCircle() throws {
        let d = circuit(), v = 12.0, R = 50.0
        func at(_ id: String, _ t: Double) throws -> Double { try XCTUnwrap(d.series(id)?.value(at: t), id) }
        for t in [10.0, 33, 71] {
            XCTAssertEqual(try at("distance", t), v * t, accuracy: 0.1)
            XCTAssertEqual(try at("gps accel lat", t), v * v / R, accuracy: 0.05)
            XCTAssertEqual(try at("gps lean", t), atan(v * v / R / 9.80665) * 180 / .pi, accuracy: 0.4)
            XCTAssertEqual(angleDifference(try at("bearing", t), 90 + v * t / R * 180 / .pi), 0, accuracy: 0.5)
            XCTAssertEqual(try at("gps accel long", t), 0, accuracy: 0.01); XCTAssertEqual(try at("pace", t), 1 / v, accuracy: 1e-6)
            XCTAssertEqual(try at("slope", t), 5 * sin(v * t / R) / R * 100, accuracy: 1)
            XCTAssertEqual(try at("distance home", t), 2 * R * abs(sin(v * t / R / 2)), accuracy: 0.2)
        }
        let turns = v * 130 / (2 * .pi * R)
        XCTAssertEqual(try at("elevation gain", 129), 10 * turns, accuracy: 12)
    }

    func testLapsUseExactCrossingTimes() throws {
        let d = circuit(), lap = 2 * Double.pi * 50 / 12
        for s in [LapSettings(), { var s = LapSettings(); s.finish = GateLine(across: d, at: 7.3); s.sectors = [GateLine(across: d, at: 15)!]; return s }()] {
            let l = Laps(d, s, within: 0...130)
            XCTAssertGreaterThanOrEqual(l.laps.count, 3)
            for x in l.laps { XCTAssertEqual(x.time, lap, accuracy: 0.02) }
            let m = l.at(l.crossings[2] + 3); XCTAssertEqual(m.number, 3); XCTAssertEqual(m.current!, 3, accuracy: 1e-6); XCTAssertEqual(m.best!, lap, accuracy: 0.02)
            if s.finish != nil { XCTAssertEqual(l.laps[0].sectors[0], 7.7, accuracy: 0.05) }
        }
    }

    func testSprintAndDistanceRun() throws {
        var s = TelemetryStream(id: "speed", name: "", channels: [Channel("speed", "")])
        for i in 0...600 { let t = Double(i) / 10; s.append(time: t, row: [t < 5 ? 0 : min((t - 5) * 4, 40)]) }      // 4 m/s² from 5 s
        let d = DataSet(Recording(device: "", duration: 60, streams: [s]))
        let r = try XCTUnwrap(d.sprints(to: 27.7778).first); XCTAssertEqual(r.end! - r.start, 27.7778 / 4, accuracy: 0.12)
        let q = try XCTUnwrap(d.distanceRuns(402.336).first); XCTAssertEqual(q.end! - q.start, 10 + (402.336 - 200) / 40, accuracy: 0.25)
    }

    func testFindsSyncFromSpeed() throws {
        func ride(_ shift: Double, _ hz: Double, _ n: Double) -> DataSet {
            var s = TelemetryStream(id: "speed", name: "", channels: [Channel("speed", "")])
            for i in 0...Int(n * hz) { let t = Double(i) / hz, u = t + shift; s.append(time: t, row: [12 + 4 * sin(u / 3.1) + 3 * sin(u / 7.7) + 2 * sin(u / 1.9 + 1)]) }
            return DataSet(Recording(device: "", duration: n, streams: [s]))
        }
        let camera = ride(500, 10, 120), watch = ride(0, 1, 1500)
        let found = try XCTUnwrap(SyncLink.bySpeed(watch, against: camera, cameraLink: SyncLink(), duration: 120))
        XCTAssertEqual(found.link.data(0), 500, accuracy: 0.15)
        let flat = DataSet(Recording(device: "", duration: 100, streams: [{ var s = TelemetryStream(id: "speed", name: "", channels: [Channel("speed", "")]); for i in 0...100 { s.append(time: Double(i), row: [10]) }; return s }()]))
        XCTAssertNil(SyncLink.bySpeed(flat, against: camera, cameraLink: SyncLink(), duration: 120), "steady speed can't be matched")
    }
}
