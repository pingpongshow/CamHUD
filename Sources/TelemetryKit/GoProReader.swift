import Foundation

/// Reads GPS, motion and exposure data recorded inside GoPro clips.
public enum GoProReader {
    /// GoPro calls precision under 5 good. Above this the position is too vague to show.
    static let maxDOP = 10.0

    public static func read(url: URL) throws -> Recording {
        let file = try MP4File(url: url)
        guard let track = file.tracks.first(where: { $0.format == "gpmd" }) else {
            throw TelemetryError.noTelemetry("No GoPro data in \(url.lastPathComponent). Edited or re-exported clips usually lose it, so try the original from the camera.")
        }
        var b = Builder()
        for s in track.samples where s.size > 0 {
            b.add(payload: [UInt8](try file.data(for: s)), start: s.time, duration: s.duration)
        }
        return b.finish(duration: file.duration, firmware: file.firmware)
    }

    struct Builder {
        private var streams: [String: TelemetryStream] = [:]
        private var order: [String] = []
        private var device: String?
        private var clock: [Double] = []            // UTC seconds minus video seconds
        private var damaged = 0
        private var unorientedMotion = false

        mutating func add(payload: [UInt8], start: Double, duration: Double) {
            var bad = false
            let items = GPMFItem.parse(payload[...], damaged: &bad)
            if bad { damaged += 1 }
            for dev in items where dev.key == "DEVC" {
                let name = dev.children.first { $0.key == "DVNM" }?.text
                let isCamera = device == nil || name == device
                if device == nil { device = name }
                for s in dev.children where s.key == "STRM" {
                    add(stream: s.children, prefix: isCamera ? "" : (name ?? "other") + " ", start: start, duration: duration)
                }
            }
        }

        private mutating func add(stream: [GPMFItem], prefix: String, start: Double, duration: Double) {
            // The measurements are the last record. Everything before it describes them.
            guard let data = stream.last, data.count > 0, data.type != 0, !GoProReader.descriptors.contains(data.key),
                  let raw = data.rows(layout: stream.last { $0.key == "TYPE" }?.text), let width = raw.first?.count else { return }
            func meta(_ key: String) -> GPMFItem? { stream.dropLast().last { $0.key == key } }

            let scaleRows: [[Double]] = meta("SCAL")?.rows() ?? [[1]]
            let scale: [Double] = Array(scaleRows.joined())
            guard scale.count == 1 || scale.count == width else { return }
            let rows = raw.map { row in row.indices.map { i -> Double in
                let s = scale.count == 1 ? scale[0] : scale[i]
                return s == 0 ? .nan : row[i] / s
            } }
            let step = duration / Double(rows.count)
            func time(_ i: Int) -> Double { start + Double(i) * step }

            switch data.key {
            case "GPS5" where width >= 5:
                let fix = meta("GPSF")?.rows()?.first?.first ?? 0
                let dop = (meta("GPSP")?.rows()?.first?.first ?? 9999) / 100
                let ok = fix >= 2 && dop <= GoProReader.maxDOP
                if ok, let d = meta("GPSU").flatMap({ GoProReader.date(gpsu: $0.text) }) {
                    clock.append(d.timeIntervalSince1970 - start)
                }
                for (i, r) in rows.enumerated() {
                    append(prefix + "GPS5", "GPS", GoProReader.gpsChannels, time(i), Array(r[0..<5]) + [fix, dop], ok)
                }
            case "GPS9" where width >= 9:
                for (i, r) in rows.enumerated() {
                    let ok = r[8] >= 2 && r[7] <= GoProReader.maxDOP
                    if ok { clock.append(GoProReader.epoch2000 + r[5] * 86400 + r[6] - time(i)) }
                    append(prefix + "GPS9", "GPS", GoProReader.gpsChannels, time(i), Array(r[0..<5]) + [r[8], r[7]], ok)
                }
            case "ACCL" where width == 3, "GYRO" where width == 3:
                let accel = data.key == "ACCL"
                let orientation = meta("ORIN")?.text ?? "ZXY"     // HERO5 order, used before ORIN existed
                guard let map = GoProReader.axes(orientation) else { return }
                if meta("ORIN") == nil { unorientedMotion = true }
                let label = accel ? "accel" : "gyro"
                let ch = ["x", "y", "z"].map { Channel("\(label) \($0)", accel ? "m/s²" : "rad/s") }
                for (i, r) in rows.enumerated() {
                    append(prefix + label, accel ? "Accelerometer" : "Gyroscope", ch, time(i), map.map { r[$0.index] * $0.sign }, true)
                }
            default:
                // Keep anything numeric so nothing the camera recorded is hidden.
                let name = meta("STNM")?.text ?? data.key
                let unit = (meta("SIUN") ?? meta("UNIT"))?.text ?? ""
                let known: [String: [Channel]] = [
                    "ISOE": [Channel("iso", "")], "ISOG": [Channel("iso", "")], "WBAL": [Channel("white balance", "K")],
                    "SHUT": [Channel("shutter", "s")], "GRAV": ["x", "y", "z"].map { Channel("gravity \($0)", "") },
                ]
                let ch = known[data.key].flatMap { $0.count == width ? $0 : nil }
                    ?? (0..<width).map { Channel(width == 1 ? data.key : "\(data.key) \($0 + 1)", unit) }
                for (i, r) in rows.enumerated() { append(prefix + data.key, name, ch, time(i), r, true) }
            }
        }

        private mutating func append(_ id: String, _ name: String, _ ch: [Channel], _ t: Double, _ row: [Double], _ ok: Bool) {
            if streams[id] == nil { streams[id] = TelemetryStream(id: id, name: name, channels: ch); order.append(id) }
            guard streams[id]!.channels.count == row.count else { return }   // e.g. varying face counts
            streams[id]!.append(time: t, row: row, valid: ok)
        }

        func finish(duration: Double, firmware: String?) -> Recording {
            var warnings: [String] = []
            if damaged > 0 { warnings.append("\(damaged) data block(s) were damaged and only partly read.") }
            if unorientedMotion { warnings.append("This clip doesn't state its sensor orientation, so motion axes are a best guess.") }

            var out = order.compactMap { streams[$0] }
            // HERO11 records both formats. GPS9 has better time and fix data.
            let gps = streams["GPS9"] ?? streams["GPS5"]
            out.removeAll { $0.id == "GPS5" || $0.id == "GPS9" }
            if let gps {
                var g = TelemetryStream(id: "gps", name: "GPS", channels: gps.channels)
                for i in 0..<gps.count { g.append(time: gps.times[i], row: gps.rows[i], valid: gps.valid[i]) }
                out.insert(g, at: 0)
                let good = g.valid.filter { $0 }.count
                if good == 0 { warnings.append("GPS was on but never got a usable signal.") }
                else if good < g.count { warnings.append("GPS was unreliable for \(Int((Double(g.count - good) / Double(g.count) * 100).rounded(.up)))% of the clip. Those moments show no value.") }
            } else {
                warnings.append("No GPS data. It may have been switched off, or this model has none (HERO12, for example).")
            }
            let sorted = clock.sorted()
            var r = Recording(device: device ?? "GoPro" + (firmware.map { " (\($0))" } ?? ""), duration: duration, streams: out,
                             startDate: sorted.isEmpty ? nil : Date(timeIntervalSince1970: sorted[sorted.count / 2]),
                             warnings: warnings)
            r.isEmbedded = true
            return r
        }
    }

    static let gpsChannels = [Channel("lat", "deg"), Channel("lon", "deg"), Channel("alt", "m"),
                              Channel("speed", "m/s"), Channel("speed 3d", "m/s"),
                              Channel("gps fix", ""), Channel("gps dop", "")]
    /// Records that describe a stream rather than hold measurements.
    static let descriptors: Set<String> = ["STNM", "SCAL", "SIUN", "UNIT", "TYPE", "TSMP", "STMP", "TIMO", "EMPT", "TICK", "TOCK",
                                           "ORIN", "ORIO", "MTRX", "GPSF", "GPSU", "GPSP", "GPSA", "TMPC"]
    static let epoch2000 = 946_684_800.0

    /// "ZxY" says which axis each recorded column holds; lower case means reversed.
    /// Returns, for x, y and z, the column to read and its sign.
    static func axes(_ s: String) -> [(index: Int, sign: Double)]? {
        let c = Array(s)
        guard c.count == 3 else { return nil }
        let map = ["X", "Y", "Z"].compactMap { axis -> (index: Int, sign: Double)? in
            guard let i = c.firstIndex(where: { $0.uppercased() == axis }) else { return nil }
            return (i, c[i].isUppercase ? 1 : -1)
        }
        return map.count == 3 ? map : nil
    }

    /// "yymmddhhmmss.sss"
    static func date(gpsu s: String) -> Date? {
        let d = s.utf8.filter { $0 != UInt8(ascii: ".") }.map { Int($0) - 48 }
        guard d.count >= 12, d.allSatisfy({ (0...9).contains($0) }) else { return nil }
        func two(_ i: Int) -> Int { d[i] * 10 + d[i + 1] }
        guard (1...12).contains(two(2)), (1...31).contains(two(4)), two(6) < 24, two(8) < 60, two(10) < 61 else { return nil }
        var c = DateComponents()
        c.year = 2000 + two(0); c.month = two(2); c.day = two(4); c.hour = two(6); c.minute = two(8); c.second = two(10)
        var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "UTC")!
        let ms = d.dropFirst(12).prefix(3).reduce(0) { $0 * 10 + $1 }
        return cal.date(from: c)?.addingTimeInterval(d.count == 15 ? Double(ms) / 1000 : 0)
    }
}
