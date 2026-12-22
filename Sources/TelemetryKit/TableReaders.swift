import Foundation

/// Collects time-stamped points from any text or activity file into a Recording.
struct PointTable {
    private(set) var dates: [Double] = []           // UTC seconds, or plain seconds when `relative`
    private(set) var columns: [String: [Double]] = [:]
    private(set) var texts: [String: [String]] = [:]
    var units: [String: String] = [:]
    var relative = false

    mutating func add(_ t: Double, _ values: [String: Double], text: [String: String] = [:]) {
        guard t.isFinite else { return }
        for (k, v) in values {
            if columns[k] == nil { columns[k] = Array(repeating: .nan, count: dates.count) }
            columns[k]!.append(v)
        }
        for (k, v) in text {
            if texts[k] == nil { texts[k] = Array(repeating: "", count: dates.count) }
            texts[k]!.append(v)
        }
        dates.append(t)
        for k in columns.keys where columns[k]!.count < dates.count { columns[k]!.append(.nan) }
        for k in texts.keys where texts[k]!.count < dates.count { texts[k]!.append("") }
    }

    var count: Int { dates.count }

    func recording(device: String, maxRowGap: Double = 30) throws -> Recording {
        guard count > 1 else { throw TelemetryError.noTelemetry("No time-stamped data was found in this file.") }
        // Files are normally in order. Sort in case several laps or devices were joined.
        let order = dates.indices.sorted { dates[$0] < dates[$1] }
        let t0 = dates[order[0]], end = dates[order.last!]
        guard end > t0 else { throw TelemetryError.noTelemetry("The times in this file never change, so it can't be matched to video.") }
        var streams: [TelemetryStream] = []
        // Position travels together; every other column stands alone and skips blanks.
        if let lat = columns["lat"], let lon = columns["lon"] {
            var g = TelemetryStream(id: "gps", name: "GPS", channels: [Channel("lat", "deg"), Channel("lon", "deg")])
            for i in order where lat[i].isFinite && lon[i].isFinite {
                g.append(time: dates[i] - t0, row: [lat[i], lon[i]], valid: abs(lat[i]) <= 90 && abs(lon[i]) <= 180 && !(lat[i] == 0 && lon[i] == 0))
            }
            if g.count > 0 { streams.append(g) }
        }
        for name in columns.keys.sorted() where name != "lat" && name != "lon" {
            let v = columns[name]!
            var s = TelemetryStream(id: name, name: Metric.byID[name]?.title ?? name, channels: [Channel(name, units[name] ?? "")])
            for i in order where v[i].isFinite { s.append(time: dates[i] - t0, row: [v[i]]) }
            if s.count > 0 { streams.append(s) }
        }
        guard !streams.isEmpty else { throw TelemetryError.noTelemetry("No measurements were found in this file.") }
        var r = Recording(device: device, duration: end - t0, streams: streams, startDate: relative ? nil : Date(timeIntervalSince1970: t0))
        for (name, v) in texts.sorted(by: { $0.key < $1.key }) {
            var s = TextStream(name: name)
            for i in order where s.values.last != v[i] { s.times.append(dates[i] - t0); s.values.append(v[i]) }
            r.texts.append(s)
        }
        return r
    }
}

enum Dates {
    nonisolated(unsafe) private static let iso: [ISO8601DateFormatter] = ([[.withInternetDateTime, .withFractionalSeconds], [.withInternetDateTime]] as [ISO8601DateFormatter.Options]).map {
        let f = ISO8601DateFormatter(); f.formatOptions = $0; return f
    }
    private static let plain: [DateFormatter] = [
        "yyyy-MM-dd'T'HH:mm:ss.SSS", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss.SSS", "yyyy-MM-dd HH:mm:ss", "yyyy/MM/dd HH:mm:ss.SSS", "yyyy/MM/dd HH:mm:ss",
        "yyyy.MM.dd HH:mm:ss", "MM/dd/yyyy HH:mm:ss.SSS", "MM/dd/yyyy HH:mm:ss", "MM/dd/yyyy hh:mm:ss a", "yyyyMMddHHmmss",
    ].map { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = $0; return f }

    /// Seconds since 1970. Times without a zone are read as UTC.
    static func parse(_ raw: String) -> Double? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        guard s.count >= 10, s.first?.isNumber == true else { return nil }
        for f in iso { if let d = f.date(from: s) { return d.timeIntervalSince1970 } }
        // Trim over-long fractions such as microseconds.
        var t = s
        if let dot = t.lastIndex(of: "."), t.distance(from: dot, to: t.endIndex) > 4 {
            let digits = t[t.index(after: dot)...].prefix { $0.isNumber }
            let tail = t[t.index(dot, offsetBy: digits.count + 1)...]
            t = t[..<dot] + "." + digits.prefix(3) + tail
            for f in iso { if let d = f.date(from: t) { return d.timeIntervalSince1970 } }
        }
        for f in plain { if let d = f.date(from: t) { return d.timeIntervalSince1970 } }
        return nil
    }
    /// "HH:mm:ss.sss", "mm:ss.s" or plain seconds.
    static func clock(_ s: String) -> Double? {
        let p = s.trimmingCharacters(in: .whitespaces).split(separator: ":")
        guard (1...3).contains(p.count) else { return nil }
        var t = 0.0
        for x in p { guard let v = Double(x) else { return nil }; t = t * 60 + v }
        return t
    }
}

// MARK: GPX, TCX and KML

final class ActivityXML: NSObject, XMLParserDelegate {
    private var table = PointTable()
    private var path: [String] = [], text = "", point: [String: Double] = [:], time: Double?, inPoint = false
    private var extras: [String: Double] = [:]
    private var kmlTimes: [Double] = [], kmlPlaces: [[Double]] = []
    private var creator: String?

    static func read(url: URL, kind: String) throws -> Recording {
        guard let p = XMLParser(contentsOf: url) else { throw TelemetryError.noTelemetry("Couldn't open \(url.lastPathComponent).") }
        let d = ActivityXML()
        p.delegate = d; p.shouldResolveExternalEntities = false
        let ok = p.parse()
        for (t, c) in zip(d.kmlTimes, d.kmlPlaces) where c.count >= 2 {
            d.table.add(t, ["lon": c[0], "lat": c[1]].merging(c.count > 2 ? ["alt": c[2]] : [:]) { a, _ in a })
        }
        if !ok, d.table.count < 2 { throw TelemetryError.damaged("this isn't valid \(kind)") }
        if d.table.count < 2 { throw TelemetryError.noTelemetry("This \(kind) file has no points with times. A planned route can't be matched to video.") }
        var r = try d.table.recording(device: d.creator ?? kind)
        if !ok { r.warnings.append("The file is damaged near the end, so only part of it was read.") }
        return r
    }

    private static let names: [String: (String, Double)] = [
        "ele": ("alt", 1), "altitudemeters": ("alt", 1), "speed": ("speed", 1), "course": ("bearing", 1), "hr": ("heart rate", 1), "heartrate": ("heart rate", 1),
        "cad": ("cadence", 1), "cadence": ("cadence", 1), "runcadence": ("cadence", 1), "power": ("power", 1), "powerinwatts": ("power", 1), "watts": ("power", 1),
        "atemp": ("temperature", 1), "temp": ("temperature", 1), "wtemp": ("temperature", 1), "depth": ("depth", 1), "distancemeters": ("distance", 1),
        "hdop": ("gps dop", 1), "sat": ("satellites", 1), "battery": ("battery", 1), "roll": ("roll", 1), "pitch": ("pitch", 1), "heading": ("heading", 1),
    ]

    func parser(_ p: XMLParser, didStartElement e: String, namespaceURI: String?, qualifiedName q: String?, attributes a: [String: String]) {
        let n = local(e); path.append(n); text = ""
        if n == "gpx" { creator = a["creator"].map { "GPX (\($0))" } }
        if n == "trkpt" || n == "trackpoint" || (n == "placemark") {
            inPoint = true; point = [:]; extras = [:]; time = nil
            if let la = a["lat"].flatMap(Double.init), let lo = a["lon"].flatMap(Double.init) { point = ["lat": la, "lon": lo] }
        }
    }
    func parser(_ p: XMLParser, foundCharacters s: String) { if text.utf8.count < 100_000 { text += s } }
    func parser(_ p: XMLParser, didEndElement e: String, namespaceURI: String?, qualifiedName q: String?) {
        let n = local(e), t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        defer { if !path.isEmpty { path.removeLast() }; text = "" }
        switch n {
        case "trkpt", "trackpoint", "placemark":
            if let time, !point.isEmpty { table.add(time, point.merging(extras) { a, _ in a }) }
            inPoint = false
        case "when":
            if let d = Dates.parse(t) { if path.contains("track") { kmlTimes.append(d) } else { time = d } }
        case "coord": kmlPlaces.append(t.split(separator: " ").compactMap { Double($0) })
        case "coordinates":
            let c = t.split(separator: ",").compactMap { Double($0) }
            if inPoint, c.count >= 2, c.count <= 3 { point["lon"] = c[0]; point["lat"] = c[1]; if c.count > 2 { point["alt"] = c[2] } }
        case "time" where inPoint: time = Dates.parse(t)
        case "latitudedegrees": point["lat"] = Double(t)
        case "longitudedegrees": point["lon"] = Double(t)
        case "value" where path.dropLast().last == "heartratebpm": point["heart rate"] = Double(t)
        default:
            guard inPoint, let v = Double(t), v.isFinite else { return }
            if let (key, k) = Self.names[n] { point[key] = v * k } else if n != "trackpointextension" { extras["_" + n] = v }
        }
    }
    private func local(_ e: String) -> String { (e.split(separator: ":").last.map(String.init) ?? e).lowercased() }
}

// MARK: FIT

/// Reads FIT activity files. An independent reader, not Garmin's SDK.
enum FITReader {
    private struct Field { let number: UInt8; let size: Int; let type: UInt8 }
    private struct Definition { let message: UInt16; let big: Bool; let fields: [Field]; let extra: Int }

    static func read(url: URL) throws -> Recording {
        let b = [UInt8](try Data(contentsOf: url, options: .mappedIfSafe))
        guard b.count > 14, b[0] >= 12, b.count > Int(b[0]), Array(b[8..<12]) == Array(".FIT".utf8) else { throw TelemetryError.unsupported("This isn't a valid FIT file.") }
        var table = PointTable(), defs: [UInt8: Definition] = [:], p = Int(b[0]), lastTime: UInt32 = 0, short = false
        let declared = Int(b[4]) | Int(b[5]) << 8 | Int(b[6]) << 16 | Int(b[7]) << 24
        let end = min(b.count, p + declared); if p + declared > b.count { short = true }
        var gears: [String: Double] = [:]

        func int(_ at: Int, _ n: Int, _ big: Bool) -> UInt64 { (0..<n).reduce(0) { $0 | UInt64(b[at + (big ? n - 1 - $1 : $1)]) << (8 * UInt64($1)) } }
        func value(_ at: Int, _ f: Field, _ big: Bool) -> Double? {
            let widths: [UInt8: Int] = [0: 1, 1: 1, 2: 1, 3: 2, 4: 2, 5: 4, 6: 4, 8: 4, 9: 8, 10: 1, 11: 2, 12: 4, 13: 1, 14: 8, 15: 8, 16: 8]
            guard let w = widths[f.type & 0x1F], f.size >= w else { return nil }
            let v = int(at, w, big)
            switch f.type & 0x1F {
            case 1: return v == 0x7F ? nil : Double(Int8(truncatingIfNeeded: v))
            case 3: return v == 0x7FFF ? nil : Double(Int16(truncatingIfNeeded: v))
            case 5: return v == 0x7FFFFFFF ? nil : Double(Int32(truncatingIfNeeded: v))
            case 8: let x = Double(Float(bitPattern: UInt32(v))); return x.isFinite ? x : nil
            case 9: let x = Double(bitPattern: v); return x.isFinite ? x : nil
            case 14: return v == UInt64(Int64.max) ? nil : Double(Int64(bitPattern: v))
            case 10, 11, 12, 16: return v == 0 ? nil : Double(v)
            default: return v == (w == 8 ? .max : (1 << UInt64(8 * w)) - 1) ? nil : Double(v)
            }
        }

        while p < end {
            let head = b[p]; p += 1
            if head & 0x80 == 0, head & 0x40 != 0 {                              // definition
                guard p + 5 <= end else { short = true; break }
                let big = b[p + 1] == 1, message = UInt16(int(p + 2, 2, big)), n = Int(b[p + 4]); p += 5
                guard p + n * 3 <= end else { short = true; break }
                let fields = (0..<n).map { Field(number: b[p + $0 * 3], size: Int(b[p + $0 * 3 + 1]), type: b[p + $0 * 3 + 2]) }; p += n * 3
                var extra = 0
                if head & 0x20 != 0 {
                    guard p < end else { short = true; break }
                    let m = Int(b[p]); p += 1
                    guard p + m * 3 <= end else { short = true; break }
                    extra = (0..<m).reduce(0) { $0 + Int(b[p + $1 * 3 + 1]) }; p += m * 3
                }
                defs[head & 0x0F] = Definition(message: message, big: big, fields: fields, extra: extra)
                continue
            }
            guard let d = defs[head & 0x80 != 0 ? (head >> 5) & 3 : head & 0x0F] else { short = true; break }
            guard p + d.fields.reduce(d.extra, { $0 + $1.size }) <= end else { short = true; break }
            var v: [UInt8: Double] = [:]
            for f in d.fields { if let x = value(p, f, d.big) { v[f.number] = x }; p += f.size }
            p += d.extra
            if head & 0x80 != 0 {                                                // compressed time
                let o = UInt32(head & 0x1F); lastTime = (lastTime & ~31) + o + (o < lastTime & 31 ? 32 : 0)
            } else if let t = v[253] { lastTime = UInt32(min(max(t, 0), Double(UInt32.max))) }
            guard lastTime > 0 else { continue }
            let utc = Double(lastTime) + 631_065_600, degrees = 180 / 2_147_483_648.0

            switch d.message {
            case 20:
                var r: [String: Double] = [:]
                if let a = v[0], let o = v[1] { r["lat"] = a * degrees; r["lon"] = o * degrees }
                if let x = v[78] ?? v[2] { r["alt"] = x / 5 - 500 }
                if let x = v[73] ?? v[6] { r["speed"] = x / 1000 }
                if let x = v[5] { r["distance"] = x / 100 }
                if let x = v[4] { r["cadence"] = x + (v[53] ?? 0) / 128 }
                if let x = v[9] { r["slope"] = x / 100 }
                if let x = v[32] { r["vertical speed"] = x / 1000 }
                if let x = v[92] { r["depth"] = x / 1000 }
                for (n, k) in [(3, "heart rate"), (7, "power"), (13, "temperature"), (81, "battery")] as [(UInt8, String)] { if let x = v[n] { r[k] = x } }
                table.add(utc, r.merging(gears) { a, _ in a })
            case 21 where v[0] == 42 || v[0] == 43:                              // gear change: rear and front, number and teeth
                if let x = v[3].map({ UInt32($0) }) {
                    let rear = (x >> 8) & 0xFF, front = (x >> 24) & 0xFF
                    if rear != 0, rear != 0xFF { gears["rear gear"] = Double(rear) }
                    if front != 0, front != 0xFF { gears["front gear"] = Double(front) }
                }
            case 160:                                                            // camera GPS, many per second
                guard let a = v[1], let o = v[2] else { continue }
                var r = ["lat": a * degrees, "lon": o * degrees]
                if let x = v[3] { r["alt"] = x / 5 - 500 }
                if let x = v[4] { r["speed"] = x / 1000 }
                table.add(utc + (v[0] ?? 0) / 1000, r)
            default: break
            }
        }
        var r = try table.recording(device: "FIT activity")
        if short { r.warnings.append("The file ends early, so only part of it was read.") }
        return r
    }
}

// MARK: NMEA, IGC and VBOX

enum LineReaders {
    static func text(_ url: URL) throws -> String {
        let d = try Data(contentsOf: url)
        guard d.count < 1 << 30 else { throw TelemetryError.unsupported("This file is too large to read as text.") }
        if d.starts(with: [0xFF, 0xFE]) || d.starts(with: [0xFE, 0xFF]) { return String(data: d, encoding: .utf16) ?? "" }
        return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1) ?? ""
    }

    static func nmea(_ s: String) throws -> Recording {
        var t = PointTable(), day: Double?, lastClock = 0.0, last: Double?, row: [String: Double] = [:]
        func angle(_ v: String, _ h: String) -> Double? {
            guard let x = Double(v) else { return nil }
            let d = floor(x / 100); return (d + (x - d * 100) / 60) * (h == "S" || h == "W" ? -1 : 1)
        }
        func hms(_ v: String) -> Double? { guard v.count >= 6, let x = Double(v) else { return nil }; return floor(x / 10000) * 3600 + floor(x.truncatingRemainder(dividingBy: 10000) / 100) * 60 + x.truncatingRemainder(dividingBy: 100) }
        func flush() { if let l = last, !row.isEmpty { t.add(l, row) }; row = [:] }
        for line in s.split(whereSeparator: \.isNewline) {
            guard let start = line.firstIndex(where: { $0 == "$" || $0 == "!" }) else { continue }
            let body = line[line.index(after: start)...].prefix { $0 != "*" }
            if let star = line.lastIndex(of: "*"), let want = UInt8(line[line.index(after: star)...].prefix(2), radix: 16), want != body.utf8.reduce(0, ^) { continue }
            let f = body.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard f[0].count >= 5 else { continue }
            let kind = f[0].suffix(3)
            func at(_ i: Int) -> String { i < f.count ? f[i] : "" }
            func tick(_ c: Double) {
                if c < lastClock - 43200, day != nil, kind != "RMC" { day! += 86400 }
                lastClock = c
                let now = (day ?? 0) + c
                if now != last { flush(); last = now }
            }
            switch kind {
            case "RMC":
                if at(9).count == 6, let d = GoProReader.date(gpsu: String(at(9).suffix(2)) + String(at(9).dropFirst(2).prefix(2)) + String(at(9).prefix(2)) + "000000") {
                    if day == nil { row = [:]; last = nil }
                    day = d.timeIntervalSince1970
                }
                guard let c = hms(at(1)) else { continue }; tick(c)
                guard at(2) != "V" else { continue }
                if let a = angle(at(3), at(4)), let o = angle(at(5), at(6)) { row["lat"] = a; row["lon"] = o }
                if let v = Double(at(7)) { row["speed"] = v / 1.9438444924 }
                if let v = Double(at(8)) { row["bearing"] = v }
            case "GGA":
                guard let c = hms(at(1)) else { continue }; tick(c)
                guard (Int(at(6)) ?? 0) > 0 else { continue }
                if let a = angle(at(2), at(3)), let o = angle(at(4), at(5)) { row["lat"] = a; row["lon"] = o }
                if let v = Double(at(7)) { row["satellites"] = v }; if let v = Double(at(8)) { row["gps dop"] = v }; if let v = Double(at(9)) { row["alt"] = v }
            case "HDT", "HDM": if let v = Double(at(1)) { row["heading"] = v }
            case "MWV" where at(2) == "T" || at(2) == "R":
                let scales: [String: Double] = ["N": 1 / 1.9438444924, "K": 1 / 3.6, "M": 1], k = scales[at(4)] ?? 1
                if let v = Double(at(3)) { row[at(2) == "T" ? "wind speed" : "_apparent wind speed"] = v * k }
                if at(2) == "R", let v = Double(at(1)) { row["_apparent wind angle"] = v }
            case "MWD": if let v = Double(at(1)) { row["wind direction"] = v }; if let v = Double(at(7)) { row["wind speed"] = v }
            case "DPT": if let v = Double(at(1)) { row["depth"] = v }
            default: break
            }
        }
        flush()
        t.relative = day == nil
        return try t.recording(device: "NMEA log")
    }

    static func igc(_ s: String) throws -> Recording {
        var t = PointTable(), day: Double?, last = -1.0
        for line in s.split(whereSeparator: \.isNewline) {
            let c = Array(line)
            if line.hasPrefix("HFDTE") {
                let d = c.dropFirst(5).filter(\.isNumber).prefix(6)
                if d.count == 6 { let x = String(d); day = GoProReader.date(gpsu: String(x.suffix(2)) + String(x.dropFirst(2).prefix(2)) + String(x.prefix(2)) + "000000")?.timeIntervalSince1970 }
            }
            guard c.first == "B", c.count >= 35 else { continue }
            func n(_ r: Range<Int>) -> Double? { Double(String(c[r]).trimmingCharacters(in: .whitespaces)) }
            guard let h = n(1..<3), let m = n(3..<5), let sec = n(5..<7), let la = n(7..<9), let lam = n(9..<14), let lo = n(15..<18), let lom = n(18..<23) else { continue }
            var clock = h * 3600 + m * 60 + sec
            if clock < last - 43200 { day = (day ?? 0) + 86400 }
            last = clock; clock += day ?? 0
            var r = ["lat": (la + lam / 60000) * (c[14] == "S" ? -1 : 1), "lon": (lo + lom / 60000) * (c[23] == "W" ? -1 : 1)]
            if let b = n(25..<30), b != 0 { r["baro alt"] = b }
            if let g = n(30..<35), g != 0 { r["alt"] = g } else if let b = r["baro alt"] { r["alt"] = b }
            t.add(clock, r)
        }
        t.relative = day == nil
        return try t.recording(device: "IGC flight log")
    }

    static func vbox(_ s: String) throws -> Recording {
        var t = PointTable(), section = "", names: [String] = [], day: Double?
        for raw in s.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") { section = line.lowercased(); continue }
            if section.isEmpty, line.lowercased().hasPrefix("file created on") {
                let w = line.split(separator: " "); if w.count > 3 { let d = w[3].split(separator: "/"); if d.count == 3 { day = Dates.parse("\(d[2])-\(d[1])-\(d[0]) 00:00:00") } }
            }
            if section == "[column names]" { names = line.split(separator: " ").map { $0.lowercased() } }
            guard section == "[data]" else { continue }
            let f = line.split(separator: " ").map { Double($0) }
            guard f.count >= names.count else { continue }
            var r: [String: Double] = [:], clock: Double?
            for (i, n) in names.enumerated() {
                guard let v = f[i] else { continue }
                switch n {
                case "time": clock = floor(v / 10000) * 3600 + floor(v.truncatingRemainder(dividingBy: 10000) / 100) * 60 + v.truncatingRemainder(dividingBy: 100)
                case "lat", "latitude": r["lat"] = v / 60
                case "long", "longitude": r["lon"] = -v / 60         // VBOX counts west as positive
                case "velocity", "velocity_kmh": r["speed"] = v / 3.6
                case "heading": r["bearing"] = v
                case "height": r["alt"] = v
                case "sats": r["satellites"] = Double(Int(v) & 63)
                default: let (k, x) = CSVReader.known(n, v); r[k] = x
                }
            }
            if let clock { t.add((day ?? 0) + clock, r) }
        }
        t.relative = day == nil
        return try t.recording(device: "VBOX log")
    }
}
