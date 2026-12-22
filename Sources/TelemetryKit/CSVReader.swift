import Foundation

/// Reads CSV and TSV logs. Known column names from common loggers map to app measurements;
/// every other numeric or text column is kept as an extra stream.
enum CSVReader {
    /// Column names, lower case with units removed.
    private static let aliases: [String: String] = {
        let groups: [String: String] = [
            "lat": "latitude,gps latitude,gps lat,osd.latitude,position lat,gps_lat,latitude deg",
            "lon": "longitude,long,lng,gps longitude,gps lon,gps_lon,osd.longitude,position lon",
            "alt": "altitude,elevation,gps altitude,gps height,gps alt,height,altitude_above_sealevel,msl altitude,altitude msl,altmsl,altgps,osd.altitude,ele",
            "relative alt": "height_above_takeoff,relative altitude,osd.height,height above takeoff",
            "speed": "gps speed,velocity,ground speed,groundspeed,gps_speed,sog,speed over ground,gndspd,osd.hspeed,gps speed over ground,vehicle speed,speed gps,speed 2d,2d speed,obd speed,vehicle_speed",
            "speed 3d": "3d speed",
            "bearing": "course,cog,course over ground,gps heading,track,gps bearing,trk,direction,course over ground true",
            "heading": "compass_heading,yaw,osd.yaw,hdg,heading true,hdg_true,true heading,magnetic heading,compass heading",
            "pitch": "pitch angle,osd.pitch,trim", "roll": "bank,lean angle,osd.roll,lean,bank angle,heel,leanangle,roll angle,tilt",
            "heart rate": "hr,heartrate,heart_rate,pulse", "cadence": "cad", "power": "watts,electrical power,motor power,engine power,power output",
            "temperature": "temp,ambient temperature,air temperature,oat,ambient temp,water temperature,water temp",
            "slope": "grade,gradient", "distance": "dist,total distance,trip distance,distance traveled,gps distance,distance on gps speed", "depth": "dive depth",
            "vertical speed": "vspd,vspeed,climb rate,rate of climb,osd.zspeed,zspeed,vertical velocity,vario",
            "accel x": "accelerometer x,acc x,accx,acceleration x,x acceleration", "accel y": "accelerometer y,acc y,accy,acceleration y,y acceleration",
            "accel z": "accelerometer z,acc z,accz,acceleration z,z acceleration",
            "gyro x": "gyroscope x,gyrox,rate of rotation x,rotation x", "gyro y": "gyroscope y,gyroy,rate of rotation y,rotation y", "gyro z": "gyroscope z,gyroz,rate of rotation z,rotation z,yaw rate",
            "gps accel long": "longitudinal acceleration,gps lonacc,lonacc,long g,inline acc,longitudinal g", "gps accel lat": "lateral acceleration,gps latacc,latacc,lat g,lateral acc,lateral g",
            "engine": "rpm,engine rpm,engine speed,engine_rpm,ecu rpm,e1 rpm", "gear": "current gear,gear position,gear_pos,calculated gear", "throttle": "throttle position,tps,throttle_pos,pedal pos,accelerator,throttle pos",
            "brake": "brake position,brake_pos", "brake pressure": "brake press,brake pressure front,front brake", "steering": "steering angle,steer angle,steering wheel angle",
            "battery": "battery_percent,battery percent,battery level,battery_level,remaining battery,osd.batterypercent,soc,state of charge",
            "battery volts": "voltage,battery voltage,volts,batt volts,volt,vfas,rxbt,volt1", "current": "amps,battery current,curr,motor current,amp1",
            "ias": "indicated airspeed,airspeed", "tas": "true airspeed", "baro alt": "barometric altitude,baro altitude,altb,altimeter,pressure altitude",
            "barometer setting": "baroa,baro setting", "turn rate": "rate of turn,rot", "slip": "slip skid,slip/skid,latac", "wind speed": "tws,wndspd,true wind speed,wind velocity", "wind direction": "twd,wnddr,true wind direction,wind dir",
            "vmg": "velocity made good", "cmg": "course made good",
            "gimbal pitch": "gimbal_pitch,gimbal.pitch", "gimbal yaw": "gimbal_heading,gimbal heading,gimbal.yaw", "gimbal roll": "gimbal_roll,gimbal.roll",
            "stick throttle": "rc_throttle,rc throttle,thr", "stick rudder": "rc_rudder,rc rudder,rud", "stick elevator": "rc_elevator,rc elevator,ele stick", "stick aileron": "rc_aileron,rc aileron,ail",
            "oil temperature": "oil temp,e1 oilt,engine oil temperature,engine oil temp", "oil pressure": "oil press,e1 oilp,engine oil pressure",
            "coolant temperature": "coolant temp,engine coolant temperature,water temp engine,ect", "coolant pressure": "coolant press",
            "fuel": "fuel level,fuel_level,fuel remaining", "satellites": "sats,gps satellites,osd.gpsnum,numsv,gps nsat,sat count", "gps dop": "hdop,dop,gps hdop", "gps fix": "fix",
            "iso": "", "shutter": "shutter speed", "white balance": "color temperature", "f-number": "aperture,fnum", "focal length": "",
            "motor temperature": "motor temp,engine temp,motor_temperature,temp_motor", "controller temperature": "esc temp,esc temperature,controller temp,inverter temperature,temp_mos",
            "battery temperature": "battery temp,batt temp,battery_temperature",
        ]
        var out: [String: String] = [:]
        for (k, v) in groups { out[k] = k; for a in v.split(separator: ",") { out[String(a)] = k } }
        return out
    }()

    /// Multiplier and offset to stored units, by unit text.
    private static let units: [String: (Double, Double)] = [
        "km/h": (1 / 3.6, 0), "kmh": (1 / 3.6, 0), "kph": (1 / 3.6, 0), "mph": (0.44704, 0), "kn": (1 / 1.9438444924, 0), "kt": (1 / 1.9438444924, 0), "kts": (1 / 1.9438444924, 0), "knots": (1 / 1.9438444924, 0),
        "ft/s": (0.3048, 0), "fps": (0.3048, 0), "ft/min": (0.00508, 0), "fpm": (0.00508, 0), "km": (1000, 0), "mi": (1609.344, 0), "miles": (1609.344, 0), "nm": (1852, 0), "ft": (0.3048, 0), "feet": (0.3048, 0), "yd": (0.9144, 0), "cm": (0.01, 0), "mm": (0.001, 0),
        "g": (9.80665, 0), "°f": (5 / 9, -160 / 9.0), "f": (5 / 9, -160 / 9.0), "degf": (5 / 9, -160 / 9.0), "deg f": (5 / 9, -160 / 9.0), "k": (1, -273.15),
        "bar": (1e5, 0), "psi": (6894.757293, 0), "kpa": (1000, 0), "hpa": (100, 0), "mbar": (100, 0), "mb": (100, 0), "inhg": (3386.389, 0),
        "kw": (1000, 0), "hp": (745.69987, 0), "mv": (0.001, 0), "ma": (0.001, 0), "rad": (180 / .pi, 0),
        "deg/s": (.pi / 180, 0), "°/s": (.pi / 180, 0), "dps": (.pi / 180, 0), "rpm x1000": (1000, 0),
    ]

    private struct Column { let key: String; let unit: String; let known: Bool }

    static func known(_ raw: String, _ v: Double) -> (String, Double) {
        let c = column(raw); return (c.key, c.known ? convert(v, c) : v)
    }

    private static func column(_ raw: String, unitRow: String = "") -> Column {
        var name = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \t\"\u{FEFF}")).lowercased(), unit = unitRow.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " \"()[]"))
        if let o = name.lastIndex(where: { $0 == "(" || $0 == "[" }), let last = name.last, last == ")" || last == "]" {
            unit = String(name[name.index(after: o)...].dropLast()).trimmingCharacters(in: .whitespaces)
            name = String(name[..<o]).trimmingCharacters(in: .whitespaces)
        }
        if unit.isEmpty {   // "speed_kmh", "altitude_m"
            for s in ["_kmh", "_kph", "_mph", "_kn", "_kts", "_ft", "_km"] where name.hasSuffix(s) { unit = String(s.dropFirst()); name = String(name.dropLast(s.count)) }
        }
        let spaced = name.replacingOccurrences(of: "_", with: " ")
        if let k = aliases[name] ?? aliases[spaced] { return Column(key: k, unit: unit, known: true) }
        return Column(key: "_" + (name.isEmpty ? "column" : name), unit: unit, known: false)
    }

    private static func convert(_ v: Double, _ c: Column) -> Double {
        guard let q = Metric.byID[c.key]?.quantity else { return v }
        switch q {
        case .none, .kelvin: return v
        case .temperature where c.unit != "k" && !c.unit.hasSuffix("f"): return v
        case .current where c.unit != "ma": return v
        case .angle where !c.unit.hasPrefix("rad"): return v
        case .angularRate where c.unit.isEmpty || c.unit.hasPrefix("rad"): return v
        case .altitude where c.unit == "f": return v * 0.3048
        case .acceleration where c.unit.isEmpty && c.key.hasPrefix("gps accel"): return v * 9.80665
        default: break
        }
        guard let (k, o) = units[c.unit] else { return v }
        return v * k + o
    }

    static func split(_ line: Substring, _ sep: Character) -> [String] {
        guard line.contains("\"") else { return line.split(separator: sep, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) } }
        var out: [String] = [], cur = "", quoted = false
        for c in line {
            if c == "\"" { quoted.toggle() } else if c == sep, !quoted { out.append(cur.trimmingCharacters(in: .whitespaces)); cur = "" } else { cur.append(c) }
        }
        out.append(cur.trimmingCharacters(in: .whitespaces)); return out
    }

    private enum Clock { case utcMs, date, seconds, ms, clock, dateAndTime(Int) }

    static func read(_ text: String, name: String) throws -> Recording {
        let lines = text.split(whereSeparator: \.isNewline)
        guard lines.count > 2 else { throw TelemetryError.noTelemetry("\(name) has no data rows.") }

        // Logger files often start with a preamble. Take the row whose names we recognise most.
        var best = (score: 0, row: 0, sep: Character(","))
        for (i, l) in lines.prefix(80).enumerated() {
            for sep in [",", ";", "\t"] as [Character] {
                let f = split(l, sep); guard f.count > 1 else { continue }
                let score = f.reduce(0) { $0 + (column($1).known ? 2 : 0) + (clock($1) != nil ? 3 : 0) } * 100 + min(f.count, 60)
                if f.contains(where: { clock($0) != nil }), score > best.score { best = (score, i, sep) }
            }
        }
        guard best.score > 0 else { throw TelemetryError.noTelemetry("\(name) has no time column. It needs one named time (s), time (ms), utc (ms), date or timecode.") }
        let header = split(lines[best.row], best.sep)
        var first = best.row + 1, unitRow: [String] = []
        // Some loggers put units on the next row or two.
        while first < lines.count, first <= best.row + 3 {
            let f = split(lines[first], best.sep)
            if f.contains(where: { Double($0) != nil || Dates.parse($0) != nil }) { break }
            if unitRow.isEmpty { unitRow = f }
            first += 1
        }
        // Garmin flight decks put units on the row above the names, after a #.
        if unitRow.isEmpty, best.row > 0, lines[best.row - 1].hasPrefix("#") {
            let f = split(lines[best.row - 1].dropFirst(), best.sep)
            if f.count >= header.count - 2 { unitRow = f.map { v in
                if let a = v.lastIndex(of: "("), v.hasSuffix(")") { return String(v[v.index(after: a)...].dropLast()) }      // "Ground Speed (kt)"
                let u = v.lowercased(); return u.hasPrefix("ft ") ? "ft" : u == "hg" || u == "inch" ? "inhg" : v           // "ft msl", "ft Baro"
            } }
        }
        var columns = header.enumerated().map { column($1, unitRow: $0 < unitRow.count ? unitRow[$0] : "") }
        // Two GPS heights: keep the one above sea level, and show the other under its own name.
        if columns.contains(where: { $0.key == "alt" }), let a = header.firstIndex(where: { $0.lowercased() == "altmsl" }), let b = header.firstIndex(where: { $0.lowercased() == "altgps" }), a != b { columns[b] = Column(key: "_altgps", unit: columns[b].unit, known: false) }
        // Local times with their distance from UTC beside them. The first rows are often blank, so use the first one given.
        let offsetColumn = header.firstIndex { ["utcofst", "utc offset", "utc ofst"].contains($0.lowercased()) }
        let offset = offsetColumn.flatMap { c in lines[first...].lazy.compactMap { l -> Double? in let f = split(l, best.sep); return c < f.count ? hours(f[c]) : nil }.first } ?? 0

        // Prefer absolute time.
        var timeColumn: (index: Int, kind: Clock)?, bestRank = 99
        let sample = first < lines.count ? split(lines[first], best.sep) : []
        for (i, h) in header.enumerated() {
            guard var (kind, rank) = clock(h) else { continue }
            let v = i < sample.count ? sample[i] : ""
            if Dates.parse(v) != nil, Double(v) == nil { kind = .date; rank = 1 }
            else if case .date = kind {
                // Separate date and time columns.
                if let t = header.firstIndex(where: { ["time", "utc time", "time utc", "lcl time"].contains(column($0).key.dropFirst().trimmingCharacters(in: .whitespaces)) }), t != i, t < sample.count, sample[t].contains(":") { kind = .dateAndTime(t); rank = 1 }
                else { continue }
            } else if let n = Double(v) {
                if n > 1e11 { kind = .utcMs; rank = 0 } else if n > 1e9 { kind = .seconds; rank = 0 }
                else if unitRow.indices.contains(i), unitRow[i].lowercased().contains("ms") { kind = .ms }
            } else if Dates.clock(v) != nil { kind = .clock; rank = 5 } else { continue }
            if rank < bestRank { timeColumn = (i, kind); bestRank = rank }
        }
        guard let timeColumn else { throw TelemetryError.noTelemetry("\(name) has no readable time column. It needs one named time (s), time (ms), utc (ms), date or timecode.") }

        var table = PointTable(), textual = Set<Int>()
        for l in lines[first...].prefix(40) { for (i, v) in split(l, best.sep).enumerated() where i < columns.count && !v.isEmpty && Double(v) == nil { textual.insert(i) } }
        var skipped = 0, absolute = false
        for l in lines[first...] {
            let f = split(l, best.sep)
            guard f.count > timeColumn.index else { skipped += 1; continue }
            let raw = f[timeColumn.index]; var t: Double?
            switch timeColumn.kind {
            case .utcMs: t = Double(raw).map { $0 / 1000 }; absolute = true
            case .date: t = Dates.parse(raw); absolute = true
            case .dateAndTime(let j): t = j < f.count ? Dates.parse(raw.replacingOccurrences(of: "/", with: "-") + " " + f[j]) ?? Dates.parse(raw + " " + f[j]) : nil; absolute = true
            case .seconds: t = Double(raw); if let t, t > 1e9 { absolute = true }
            case .ms: t = Double(raw).map { $0 / 1000 }
            case .clock: t = Dates.clock(raw)
            }
            guard var t else { skipped += 1; continue }
            if case .dateAndTime = timeColumn.kind { t -= offsetColumn.flatMap { $0 < f.count ? hours(f[$0]) : nil } ?? offset }
            var row: [String: Double] = [:], words: [String: String] = [:]
            for (i, c) in columns.enumerated() where i != timeColumn.index && i != offsetColumn && i < f.count {
                if let v = Double(f[i]), c.unit != "text" { if row[c.key] == nil { row[c.key] = c.known ? convert(v, c) : v } }
                else if c.unit == "text" || (textual.contains(i) && !c.known) { words[String(c.key.drop { $0 == "_" })] = f[i] }
            }
            table.add(t, row, text: words)
            for c in columns where !c.known { table.units[c.key] = c.unit }
        }
        table.relative = !absolute
        var r = try table.recording(device: name)
        if skipped > max(3, lines.count / 50) { r.warnings.append("\(skipped) rows couldn't be read and were skipped.") }
        return r
    }

    /// "-07:00" in seconds.
    private static func hours(_ s: String) -> Double? {
        let p = s.trimmingCharacters(in: CharacterSet(charactersIn: " +-")).split(separator: ":").compactMap { Double($0) }
        return p.count == 2 ? (s.contains("-") ? -1 : 1) * (p[0] * 3600 + p[1] * 60) : nil
    }

    private static func clock(_ h: String) -> (Clock, Int)? {
        let n = h.trimmingCharacters(in: CharacterSet(charactersIn: " \"\u{FEFF}")).lowercased().replacingOccurrences(of: "_", with: " ")
        switch n {
        case "utc (ms)", "unix (ms)", "timestamp (ms)", "utc ms": return (.utcMs, 0)
        case "date", "datetime", "datetime(utc)", "datetime (utc)", "date time", "timestamp (utc)", "gps date", "lcl date", "gps time", "utc time", "iso time", "custom.updatetime", "custom.date [utc]": return (.date, 1)
        case "timestamp", "time": return (.seconds, 3)
        case "time (s)", "elapsed time (s)", "time(s)", "seconds", "elapsed time", "time (sec)", "time [s]", "elapsed (s)", "sec": return (.seconds, 3)
        case "time (ms)", "time(millisecond)", "time(ms)", "millis", "ms", "elapsed (ms)": return (.ms, 4)
        case "timecode", "timecode (hh:mm:ss.sss)": return (.clock, 5)
        default: return nil
        }
    }
}
