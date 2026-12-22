import Foundation

// MARK: Insta360

/// Reads the data block Insta360 cameras append after the video in .insv, .lrv and some .mp4 files.
/// Layout learned from the openly licensed telemetry-parser project.
enum Insta360Reader {
    static let magic = Array("8db42d694ccc418790edff439fe026bf".utf8)

    static func hasTrailer(_ url: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: url), let n = try? h.seekToEnd(), n > 72 else { return false }
        try? h.seek(toOffset: n - 32)
        return (try? h.read(upToCount: 32)).map { Array($0) == magic } ?? false
    }

    static func read(url: URL) throws -> Recording {
        let h = try FileHandle(forReadingFrom: url), fileSize = try h.seekToEnd()
        func bytes(_ at: UInt64, _ n: Int) throws -> [UInt8] {
            try h.seek(toOffset: at)
            guard let d = try h.read(upToCount: n), d.count == n else { throw TelemetryError.damaged("Insta360 data ended unexpectedly") }
            return [UInt8](d)
        }
        guard fileSize > 72 else { throw TelemetryError.damaged("file too small") }
        let foot = try bytes(fileSize - 72, 72)
        guard Array(foot[40...]) == magic else { throw TelemetryError.noTelemetry("No Insta360 data in \(url.lastPathComponent).") }
        let size = UInt64(LE.uint(foot, 32, 4))
        guard size >= 72, size <= fileSize else { throw TelemetryError.damaged("bad Insta360 data size") }
        let base = fileSize - size

        var records: [Int: (at: UInt64, size: Int, format: UInt8)] = [:]
        var p = fileSize - 72
        for _ in 0..<256 {
            guard p >= base + 6 else { break }
            let d = try bytes(p - 6, 6), n = UInt64(LE.uint(d, 2, 4))
            guard n + 6 <= p - base, n > 0 || d[1] != 0 else { break }
            records[Int(d[1])] = (p - 6 - n, Int(n), d[0]); p -= n + 6
        }
        // Newer models also carry an index, which is safer when present.
        if let o = records[0], o.size % 10 == 0, o.size < 10_000 {
            let d = try bytes(o.at, o.size)
            for i in stride(from: 0, to: d.count, by: 10) where d[i] != 0 {
                let n = LE.uint(d, i + 2, 4), at = UInt64(LE.uint(d, i + 6, 4))
                if at + UInt64(n) <= size { records[Int(d[i])] = (base + at, Int(n), d[i + 1]) }
            }
        }
        func record(_ id: Int) throws -> [UInt8]? { try records[id].map { try bytes($0.at, $0.size) } }

        var model = "Insta360", created = 0.0, firstFrame = 0.0, gyroClock = 0.0, raw = false, accRange = 16.0, gyroRange = 2000.0, warnings: [String] = []
        if let m = try record(1) {
            let f = Protobuf.fields(m[...])
            if let s = f.first(where: { $0.number == 2 })?.text, !s.isEmpty { model = s.hasPrefix("Insta360") ? s : "Insta360 " + s }
            func int(_ n: Int) -> Double? { f.first { $0.number == n }.map { Double(Int64(bitPattern: $0.varint)) } }
            created = Self.seconds(int(7) ?? 0); firstFrame = int(24) ?? 0; raw = int(62) == 1
            if int(29) == 1, let g = f.first(where: { $0.number == 28 }) { gyroClock = Double(bitPattern: g.varint) }
            if let cfg = f.first(where: { $0.number == 65 }) {
                let c = Protobuf.fields(cfg.bytes)
                if let a = c.first(where: { $0.number == 1 })?.varint, a > 0, a < 1000 { accRange = Double(a) }
                if let g = c.first(where: { $0.number == 2 })?.varint, g > 0, g < 100_000 { gyroRange = Double(g) }
            }
        }
        let duration = (try? MP4File(url: url).duration) ?? 0
        var streams: [TelemetryStream] = [], start: Date?

        if let g = try record(7), g.count >= 53 {
            var s = TelemetryStream(id: "gps", name: "GPS", channels: ["lat", "lon", "speed", "bearing", "alt"].map { Channel($0, "") })
            var rows: [(Double, [Double], Bool)] = []
            for i in stride(from: 0, through: g.count - 53, by: 53) {
                let t = Double(LE.uint64(g, i)) + Double(LE.uint(g, i + 8, 2)) / 1000
                let v = [11, 20, 29, 37, 45].map { Double(bitPattern: LE.uint64(g, i + $0)) }
                let ok = g[i + 10] == UInt8(ascii: "A") && v.allSatisfy(\.isFinite)
                rows.append((t, [v[0] * (g[i + 19] == UInt8(ascii: "S") ? -1 : 1), v[1] * (g[i + 28] == UInt8(ascii: "W") ? -1 : 1), v[2], v[3], v[4]], ok))
            }
            rows = rows.filter { $0.0 > 1e9 }.sorted { $0.0 < $1.0 }
            if let first = rows.first {
                var zero = created
                if zero < first.0 - 120 || zero > first.0 + max(duration, 1) + 120 {
                    zero = first.0
                    warnings.append("This clip doesn't say exactly when it started, so GPS is lined up with the first frame. Check the sync.")
                }
                start = Date(timeIntervalSince1970: zero)
                for r in rows { s.append(time: r.0 - zero, row: r.1, valid: r.2) }
                streams.append(s)
            }
        }
        if streams.isEmpty { warnings.append("No GPS data. Insta360 cameras need the GPS remote, phone app or watch app to record it.") }

        if let g = try record(3) {
            let step = raw ? 20 : 56
            var a = TelemetryStream(id: "accel", name: "Accelerometer", channels: ["x", "y", "z"].map { Channel("accel \($0)", "m/s²") })
            var r = TelemetryStream(id: "gyro", name: "Gyroscope", channels: ["x", "y", "z"].map { Channel("gyro \($0)", "rad/s") })
            var last = -Double.infinity
            for i in stride(from: 0, through: g.count - step, by: step) {
                let t = (Double(LE.uint64(g, i)) - firstFrame) / 1000 - gyroClock / 1000, sec = raw ? t / 1000 : t
                guard sec > last, sec.isFinite, abs(sec) < 1e6 else { continue }
                last = sec
                let v: [Double] = raw ? (0..<6).map { (Double(LE.uint(g, i + 8 + $0 * 2, 2)) - 32768) / 32768 * ($0 < 3 ? accRange : gyroRange) }
                    : (0..<6).map { Double(bitPattern: LE.uint64(g, i + 8 + $0 * 8)) }
                a.append(time: sec, row: v[0..<3].map { $0 * 9.80665 }); r.append(time: sec, row: v[3..<6].map { raw ? $0 * .pi / 180 : $0 })
            }
            if a.count > 0 { streams += [a, r] }
        }
        for id in [4, 12] {
            guard let e = try record(id), !streams.contains(where: { $0.id == "shutter" }) else { continue }
            var s = TelemetryStream(id: "shutter", name: "Shutter speed", channels: [Channel("shutter", "s")]), last = -Double.infinity
            for i in stride(from: 0, through: e.count - 16, by: 16) {
                let t = (Double(LE.uint64(e, i)) - firstFrame) / 1000, v = Double(bitPattern: LE.uint64(e, i + 8))
                if t > last, v > 0, v < 60 { s.append(time: t, row: [v]); last = t }
            }
            if s.count > 0 { streams.append(s) }
        }
        guard !streams.isEmpty else { throw TelemetryError.noTelemetry("\(url.lastPathComponent) has an Insta360 data block, but no GPS or motion data.") }
        var out = Recording(device: model, duration: duration > 0 ? duration : streams.compactMap(\.times.last).max() ?? 0, streams: streams, startDate: start, warnings: warnings)
        out.isEmbedded = true
        return out
    }

    /// Accepts seconds, milliseconds or microseconds since 1970.
    static func seconds(_ v: Double) -> Double { v > 1e14 ? v / 1e6 : v > 1e11 ? v / 1e3 : v }
}

enum LE {
    static func uint(_ b: [UInt8], _ at: Int, _ n: Int) -> UInt32 { (0..<n).reduce(0) { $0 | UInt32(b[at + $1]) << (8 * UInt32($1)) } }
    static func uint64(_ b: [UInt8], _ at: Int) -> UInt64 { (0..<8).reduce(0) { $0 | UInt64(b[at + $1]) << (8 * UInt64($1)) } }
}

// MARK: Protocol buffers

struct Protobuf {
    let number: Int, varint: UInt64, bytes: ArraySlice<UInt8>, wire: Int
    var text: String { String(decoding: bytes, as: UTF8.self) }
    var float: Double { wire == 5 ? Double(Float(bitPattern: UInt32(varint))) : wire == 1 ? Double(bitPattern: varint) : Double(Int64(bitPattern: varint)) }

    static func fields(_ d: ArraySlice<UInt8>) -> [Protobuf] {
        var out: [Protobuf] = [], p = d.startIndex
        func varint() -> UInt64? {
            var v: UInt64 = 0, shift: UInt64 = 0
            while p < d.endIndex, shift < 64 { let b = d[p]; p += 1; v |= UInt64(b & 0x7F) << shift; if b < 128 { return v }; shift += 7 }
            return nil
        }
        while p < d.endIndex {
            guard let key = varint(), key >> 3 > 0, key >> 3 < 1 << 29 else { break }
            let n = Int(key >> 3), w = Int(key & 7)
            switch w {
            case 0: guard let v = varint() else { return out }; out.append(.init(number: n, varint: v, bytes: [], wire: 0))
            case 1, 5:
                let size = w == 1 ? 8 : 4; guard d.endIndex - p >= size else { return out }
                out.append(.init(number: n, varint: (0..<size).reduce(0) { $0 | UInt64(d[p + $1]) << (8 * UInt64($1)) }, bytes: [], wire: w)); p += size
            case 2:
                guard let l = varint(), l <= UInt64(d.endIndex - p) else { return out }
                out.append(.init(number: n, varint: 0, bytes: d[p..<p + Int(l)], wire: 2)); p += Int(l)
            default: return out
            }
        }
        return out
    }
    static func at(_ d: ArraySlice<UInt8>, _ path: [Int]) -> Protobuf? {
        guard let f = fields(d).last(where: { $0.number == path[0] }) else { return nil }
        return path.count == 1 ? f : at(f.bytes, Array(path.dropFirst()))
    }
    /// A repeated pair such as [1, 50], packed or not.
    static func ratio(_ d: ArraySlice<UInt8>) -> Double? {
        var v: [Double] = []
        for f in fields(d) where f.number == 1 {
            if f.wire == 2 { var x: UInt64 = 0, s: UInt64 = 0; for b in f.bytes { x |= UInt64(b & 0x7F) << s; s += 7; if b < 128 { v.append(Double(x)); x = 0; s = 0 } else if s > 63 { return nil } } }
            else { v.append(Double(f.varint)) }
        }
        return v.count == 2 && v[1] > 0 ? v[0] / v[1] : nil
    }
}

// MARK: DJI

enum DJIReader {
    /// Osmo Action, Osmo 360 and recent drones: a protocol buffer message per frame.
    /// Field positions are those documented by ExifTool and telemetry-parser.
    static func read(track: MP4File.Track, file: MP4File) throws -> Recording {
        var gps = TelemetryStream(id: "gps", name: "GPS", channels: [Channel("lat", "deg"), Channel("lon", "deg"), Channel("alt", "m")])
        var single: [String: TelemetryStream] = [:]
        func put(_ k: String, _ t: Double, _ v: Double?) {
            guard let v, v.isFinite else { return }
            single[k, default: TelemetryStream(id: k, name: Metric.named(k).title, channels: [Channel(k, "")])].append(time: t, row: [v])
        }
        var model = "DJI", clock: [Double] = [], cameraFields = (iso: 0, shutter: 0, f: 0, wb: 0)
        for (n, s) in track.samples.enumerated() where s.size > 0 {
            let d = [UInt8](try file.data(for: s))[...], t = s.time
            if n == 0 {
                let all = String(decoding: d, as: UTF8.self)
                if let r = all.range(of: #"dvtm_[A-Za-z0-9_\-]+"#, options: .regularExpression) { model = "DJI " + all[r].dropFirst(5) }
                let m = model.lowercased()
                cameraFields = m.contains("ac20") || m.contains("oq101") ? (3, 4, 15, 6) : m.contains("neo") || m.contains("avata") ? (2, 4, 10, 6)
                    : m.contains("wm26") && !m.contains("265") ? (9, 10, 11, 0) : m.contains("mavic4") || m.contains("pp-101") ? (9, 10, 0, 24)
                    : m.contains("265") || m.contains("pm320") ? (2, 3, 4, 0) : m.contains("air3") || m.contains("mini4") || m.contains("lito") ? (7, 10, 11, 32) : (0, 0, 0, 0)
            }
            guard let frame = Protobuf.at(d, [3]) else { continue }
            let parts = Protobuf.fields(frame.bytes)
            for dev in parts where dev.number == 3 || dev.number == 4 {
                let f = Protobuf.fields(dev.bytes)
                // Drones keep position in field 4 beside attitude; action cameras use field 2 from the remote.
                for n in [4, 2] {
                    guard let g = f.last(where: { $0.number == n && $0.wire == 2 }), let c = Protobuf.at(g.bytes, [1]), c.wire == 2 else { continue }
                    let q = Protobuf.fields(c.bytes)
                    guard let la = q.last(where: { $0.number == 2 && $0.wire == 1 })?.float, let lo = q.last(where: { $0.number == 3 && $0.wire == 1 })?.float else { continue }
                    let k = (q.last { $0.number == 1 }?.varint ?? 0) == 1 ? 1 : 180 / Double.pi
                    let alt = Protobuf.at(g.bytes, [2]).map { Double(Int32(truncatingIfNeeded: $0.varint)) / 1000 } ?? .nan
                    let bad = Protobuf.at(g.bytes, [3])?.varint == 1
                    if gps.times.last != t { gps.append(time: t, row: [la * k, lo * k, alt.isFinite ? alt : 0], valid: !bad && abs(la * k) <= 90 && abs(lo * k) <= 180 && !(la == 0 && lo == 0)) }
                    if let s = Protobuf.at(g.bytes, [6, 1])?.text, let u = Dates.parse(s.replacingOccurrences(of: #" (\d\d)-(\d\d)-(\d\d)$"#, with: " $1:$2:$3", options: .regularExpression)) { clock.append(u - t) }
                    if n == 4 {
                        if let e = f.last(where: { $0.number == 3 && $0.wire == 2 }) {
                            for (i, k) in [(1, "roll"), (2, "pitch"), (3, "heading")] { put(k, t, Double(Int32(truncatingIfNeeded: Protobuf.at(e.bytes, [i])?.varint ?? 0)) / 10) }
                        }
                        if let v = f.last(where: { $0.number == 2 && $0.wire == 2 }) {
                            let x = (1...3).map { Protobuf.at(v.bytes, [$0])?.float ?? 0 }
                            put("speed", t, hypot(x[0], x[1])); put("vertical speed", t, -x[2])
                        }
                        if let r = f.last(where: { $0.number == 5 && $0.wire == 2 }) { put("relative alt", t, (Protobuf.at(r.bytes, [1])?.float).map { $0 / 1000 }) }
                    } else if let v = f.last(where: { $0.number == 3 && $0.wire == 2 }) {
                        let x = (1...2).map { Protobuf.at(v.bytes, [$0])?.float ?? 0 }; put("speed", t, hypot(x[0], x[1]))
                    }
                    break
                }
                // A gimbal block has attitude but no position.
                if dev.number == 4, f.first(where: { $0.number == 4 }) == nil, f.first(where: { $0.number == 2 && $0.wire == 2 }) == nil, let e = f.last(where: { $0.number == 3 && $0.wire == 2 }) {
                    for (i, k) in [(1, "gimbal pitch"), (2, "gimbal roll"), (3, "gimbal yaw")] { put(k, t, Double(Int32(truncatingIfNeeded: Protobuf.at(e.bytes, [i])?.varint ?? 0)) / 10) }
                }
            }
            if let bike = parts.last(where: { $0.number == 5 }) {
                for (n, k) in [(6, "power"), (7, "cadence"), (13, "heart rate")] { put(k, t, Protobuf.at(bike.bytes, [n, 1])?.float) }
            }
            if let cam = parts.last(where: { $0.number == 2 }) {
                if cameraFields.iso > 0 { put("iso", t, Protobuf.at(cam.bytes, [cameraFields.iso, 1])?.float) }
                if cameraFields.shutter > 0 { put("shutter", t, Protobuf.at(cam.bytes, [cameraFields.shutter]).flatMap { Protobuf.ratio($0.bytes) }) }
                if cameraFields.f > 0 { put("f-number", t, Protobuf.at(cam.bytes, [cameraFields.f]).flatMap { Protobuf.ratio($0.bytes) }) }
                if cameraFields.wb > 0 { put("white balance", t, Protobuf.at(cam.bytes, [cameraFields.wb, 1])?.float) }
                if model.contains("ac20") || model.contains("oq101"), let a = Protobuf.at(cam.bytes, [10]) {
                    for (i, k) in [(2, "accel x"), (3, "accel y"), (4, "accel z")] { put(k, t, (Protobuf.at(a.bytes, [i])?.float).map { $0 * 9.80665 }) }
                }
            }
        }
        var streams = gps.count > 0 ? [gps] : []
        streams += single.keys.sorted().map { single[$0]! }
        guard !streams.isEmpty else { throw TelemetryError.noTelemetry("This DJI clip has a data track, but nothing in it could be read. It may be a newer model.") }
        clock.sort()
        var r = Recording(device: model, duration: file.duration, streams: streams, startDate: clock.isEmpty ? nil : Date(timeIntervalSince1970: clock[clock.count / 2]),
                          warnings: gps.count == 0 ? ["No GPS data. DJI action cameras need the GPS remote to record it."] : [])
        r.isEmbedded = true
        return r
    }

    /// Drone flight data written as subtitles, in a separate .srt file.
    static func srt(_ text: String) throws -> Recording {
        var cues: [(Double, String)] = []
        for block in text.replacingOccurrences(of: "\r", with: "").components(separatedBy: "\n\n") {
            guard let arrow = block.range(of: "-->") else { continue }
            let before = block[..<arrow.lowerBound].split(separator: "\n").last ?? "", after = block[arrow.upperBound...]
            guard let t = Dates.clock(before.replacingOccurrences(of: ",", with: ".")) else { continue }
            cues.append((t, String(after.drop { $0 != "\n" })))
        }
        return try subtitles(cues)
    }

    static func subtitles(track: MP4File.Track, file: MP4File) throws -> Recording {
        try subtitles(track.samples.compactMap { s in
            let d = try file.data(for: s); guard d.count > 2 else { return nil }
            return (s.time, String(decoding: d.dropFirst(2), as: UTF8.self))
        })
    }

    static func subtitles(_ cues: [(Double, String)]) throws -> Recording {
        var t = PointTable(); t.relative = true
        var clock: [Double] = []
        let pair = try! NSRegularExpression(pattern: #"([A-Za-z_\.]+)\s*[:=]\s*(-?\d+(?:/\d+)?(?:\.\d+)?)"#)
        let place = try! NSRegularExpression(pattern: #"GPS\s*\(\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)\s*(?:,\s*(-?[\d.]+)\s*M?)?\s*\)"#, options: .caseInsensitive)
        let words = try! NSRegularExpression(pattern: #"(?:^|[\s,])(H\.S|V\.S|SS|ISO|H|D|F)[ /]?\s*(-?[\d.]+)"#)
        let date = try! NSRegularExpression(pattern: #"\d{4}[-.]\d\d[-.]\d\d \d\d:\d\d:\d\d(?:[.,]\d{3})?"#)
        for (time, raw) in cues {
            let s = raw.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression), all = NSRange(s.startIndex..., in: s)
            func g(_ m: NSTextCheckingResult, _ i: Int) -> String? { Range(m.range(at: i), in: s).map { String(s[$0]) } }
            var r: [String: Double] = [:]
            for m in pair.matches(in: s, range: all) {
                guard let k = g(m, 1)?.lowercased(), let v = g(m, 2) else { continue }
                let n: Double? = v.contains("/") ? { let p = v.split(separator: "/").compactMap { Double($0) }; return p.count == 2 && p[1] > 0 ? p[0] / p[1] : nil }() : Double(v)
                guard let n else { continue }
                switch k {
                case "latitude": r["lat"] = n
                case "longitude", "longtitude": r["lon"] = n
                case "rel_alt": r["relative alt"] = n
                case "abs_alt": r["alt"] = n
                case "altitude", "barometer": if r["alt"] == nil { r[k == "barometer" ? "relative alt" : "alt"] = n }
                case "iso": r["iso"] = n
                case "shutter": r["shutter"] = n > 1 ? 1 / n : n
                case "fnum": r["f-number"] = n > 50 ? n / 100 : n
                case "ct": r["white balance"] = n
                case "focal_len": r["focal length"] = n > 200 ? n / 10 : n
                case "gb_yaw": r["gimbal yaw"] = (n + 360).truncatingRemainder(dividingBy: 360)
                case "gb_pitch": r["gimbal pitch"] = n
                case "gb_roll": r["gimbal roll"] = n
                default: break
                }
            }
            if let m = place.firstMatch(in: s, range: all), let a = g(m, 1).flatMap(Double.init), let b = g(m, 2).flatMap(Double.init) {
                r["lon"] = a; r["lat"] = b                                      // older drones write longitude first
                for w in words.matches(in: s, range: all) {
                    guard let k = g(w, 1), let v = g(w, 2).flatMap(Double.init) else { continue }
                    switch k {
                    case "H.S": r["speed"] = v; case "V.S": r["vertical speed"] = v; case "H": r["relative alt"] = v; case "D": r["distance home"] = v
                    case "SS": r["shutter"] = v > 0 ? 1 / v : nil; case "ISO": r["iso"] = v; case "F": r["f-number"] = v; default: break
                    }
                }
            }
            if let m = date.firstMatch(in: s, range: all), let d = g(m, 0) {
                let c = Array(d); let fixed = String(c[0..<4]) + "-" + String(c[5..<7]) + "-" + String(c[8..<10]) + String(c[10...]).replacingOccurrences(of: ",", with: ".")
                if let u = Dates.parse(fixed) { clock.append(u - time) }
            }
            if !r.isEmpty { t.add(time, r) }
        }
        guard t.count > 1 else { throw TelemetryError.noTelemetry("These subtitles don't contain flight data.") }
        let first = t.dates[0]
        var out = try t.recording(device: "DJI drone")
        if first != 0 { out = out.shifted(by: first) }
        clock.sort()
        // DJI writes local time here without saying which zone, so it isn't used as UTC.
        out.startDate = nil; out.isEmbedded = true
        if !clock.isEmpty { out.localStart = Date(timeIntervalSince1970: clock[clock.count / 2]) }
        return out
    }
}

// MARK: CAMM

/// Google's camera motion format, used by Insta360 Pro and some phones.
enum CAMMReader {
    static func read(track: MP4File.Track, file: MP4File) throws -> Recording {
        var gps = TelemetryStream(id: "gps", name: "GPS", channels: ["lat", "lon", "alt"].map { Channel($0, "") })
        var speed = TelemetryStream(id: "speed", name: "Speed", channels: [Channel("speed", "m/s")])
        var gyro = TelemetryStream(id: "gyro", name: "Gyroscope", channels: ["x", "y", "z"].map { Channel("gyro \($0)", "rad/s") })
        var accel = TelemetryStream(id: "accel", name: "Accelerometer", channels: ["x", "y", "z"].map { Channel("accel \($0)", "m/s²") })
        var clock: [Double] = []
        for s in track.samples {
            let b = [UInt8](try file.data(for: s)); guard b.count >= 4 else { continue }
            func f(_ o: Int) -> Double { Double(Float(bitPattern: LE.uint(b, o, 4))) }
            func d(_ o: Int) -> Double { Double(bitPattern: LE.uint64(b, o)) }
            switch LE.uint(b, 2, 2) {
            case 2 where b.count >= 16: gyro.append(time: s.time, row: [f(4), f(8), f(12)])
            case 3 where b.count >= 16: accel.append(time: s.time, row: [f(4), f(8), f(12)])
            case 5 where b.count >= 28: gps.append(time: s.time, row: [d(4), d(12), d(20)])
            case 6 where b.count >= 60:
                let ok = LE.uint(b, 12, 4) >= 2
                gps.append(time: s.time, row: [d(16), d(24), f(32)], valid: ok)
                speed.append(time: s.time, row: [hypot(f(44), f(48))], valid: ok)
                if ok { clock.append(d(4) + 315_964_800 - 18 - s.time) }        // GPS time to UTC
            default: break
            }
        }
        let streams = [gps, speed, gyro, accel].filter { $0.count > 0 }
        guard !streams.isEmpty else { throw TelemetryError.noTelemetry("The motion track in this clip is empty.") }
        clock.sort()
        var r = Recording(device: "Camera motion track", duration: file.duration, streams: streams, startDate: clock.isEmpty ? nil : Date(timeIntervalSince1970: clock[clock.count / 2]))
        r.isEmbedded = true
        return r
    }
}
