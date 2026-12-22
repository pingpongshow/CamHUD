import Foundation

/// Flite eFoil rides, from the link made by the Flite app's Share menu.
/// Flite doesn't publish the format, so this accepts GPX, CSV, or JSON holding time-stamped values, and keeps the original for reference.
public enum FliteReader {
    static let host = "app-api.fliteboard.com"

    /// Only links to Flite's own service are fetched.
    public static func check(_ link: String) -> URL? {
        guard let u = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)), u.scheme == "https", u.host?.lowercased() == host, u.user == nil, u.port == nil || u.port == 443 else { return nil }
        return u
    }

    /// Downloads a ride and saves it in `folder`. Returns the saved file.
    public static func download(_ link: String, to folder: URL) async throws -> URL {
        guard let url = check(link) else { throw TelemetryError.unsupported("That isn't a Flite share link. It should start with https://\(host)/.") }
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false; config.timeoutIntervalForRequest = 30
        let (data, response) = try await URLSession(configuration: config, delegate: StayOnFlite(), delegateQueue: nil).data(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw TelemetryError.unsupported(status == 403 || status == 404 ? "Flite says this ride isn't available. In the Flite app, unhide the session and set Share data to Visible." : "Flite's service answered with error \(status). Try again later.")
        }
        guard data.count < 200 << 20 else { throw TelemetryError.unsupported("The ride is unexpectedly large.") }
        let start = String(decoding: data.prefix(2048), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let ext = start.hasPrefix("{") || start.hasPrefix("[") ? "json" : start.contains("<gpx") ? "gpx" : start.contains("<html") ? "html" : "csv"
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = Date().formatted(.iso8601.year().month().day()) + "-" + UUID().uuidString.prefix(6)
        let file = folder.appendingPathComponent("Flite ride \(stamp).\(ext)")
        try data.write(to: file, options: .atomic)
        if ext == "html" {          // a web page may carry the ride data inside it
            guard let json = embedded(data) else { throw TelemetryError.unsupported("The link opened a web page without readable ride data. Export the ride as GPX from the Flite app instead. The page was saved as \(file.lastPathComponent).") }
            let inner = file.deletingPathExtension().appendingPathExtension("json")
            try json.write(to: inner, options: .atomic); return inner
        }
        return file
    }

    private final class StayOnFlite: NSObject, URLSessionTaskDelegate {
        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest q: URLRequest) async -> URLRequest? {
            guard q.url?.scheme == "https", let h = q.url?.host?.lowercased(), h == "fliteboard.com" || h.hasSuffix(".fliteboard.com") else { return nil }
            return q
        }
    }

    static func embedded(_ html: Data) -> Data? {
        let s = String(decoding: html, as: UTF8.self)
        guard let r = try? NSRegularExpression(pattern: #"<script[^>]*application/json[^>]*>(.*?)</script>"#, options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return nil }
        return r.matches(in: s, range: NSRange(s.startIndex..., in: s)).compactMap { Range($0.range(at: 1), in: s).map { Data(s[$0].utf8) } }
            .filter { (try? json($0, name: "")) != nil }.max { $0.count < $1.count }
    }

    /// Finds time-stamped measurements anywhere in a JSON file: a list of points, or parallel lists.
    static func json(_ data: Data, name: String) throws -> Recording {
        let root: Any
        do { root = try JSONSerialization.jsonObject(with: data) } catch { throw TelemetryError.damaged("\(name) isn't valid JSON") }
        var lists: [[[String: Any]]] = [], parallel: [[String: [Any]]] = []
        func walk(_ x: Any, _ depth: Int) {
            guard depth < 12 else { return }
            if let a = x as? [Any] {
                let rows = a.compactMap { $0 as? [String: Any] }
                if rows.count > 1, rows.count == a.count { lists.append(rows) } else { a.prefix(50).forEach { walk($0, depth + 1) } }
                if let f = rows.first { f.values.forEach { walk($0, depth + 1) } }
            } else if let d = x as? [String: Any] {
                let arrays = d.compactMapValues { $0 as? [Any] }.filter { $0.value.count > 1 && $0.value.first is NSNumber }
                if arrays.count > 1 { parallel.append(arrays) }
                d.values.forEach { walk($0, depth + 1) }
            }
        }
        walk(root, 0)
        for p in parallel {
            let n = p.values.map(\.count).max()!, same = p.filter { $0.value.count == n }
            if same.count > 1 { lists.append((0..<n).map { i in same.mapValues { $0[i] } }) }
        }
        var best: PointTable?
        for rows in lists {
            var t = PointTable(); var absolute = true
            for r in rows {
                let flat = flatten(r)
                guard let (time, abs) = time(flat) else { continue }
                absolute = absolute && abs
                var v: [String: Double] = [:]
                for (k, x) in flat {
                    guard let n = (x as? NSNumber)?.doubleValue ?? (x as? String).flatMap(Double.init), !timeKeys.contains(k.lowercased()) else { continue }
                    let spaced = k.replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
                    let (key, value) = CSVReader.known(spaced, n); v[key] = value
                }
                t.add(time, v)
            }
            t.relative = !absolute
            if t.count > 1, t.count * t.columns.count > (best.map { $0.count * $0.columns.count } ?? 0) { best = t }
        }
        guard let best else { throw TelemetryError.noTelemetry("\(name) has no list of time-stamped values.") }
        var r = try best.recording(device: name.lowercased().contains("flite") ? "Flite eFoil" : name)
        if r.stream("speed") != nil { r.warnings.append("This file doesn't state its units. Check that speed looks right, and correct it with the source's speed setting if not.") }
        return r
    }

    private static let timeKeys: Set<String> = ["time", "timestamp", "t", "ts", "date", "datetime", "utc", "epoch", "elapsed", "seconds", "createdat", "recordedat"]
    private static func flatten(_ d: [String: Any]) -> [String: Any] {
        var out: [String: Any] = [:]
        for (k, v) in d { if let n = v as? [String: Any] { for (a, b) in n where !(b is [Any]) { out[a] = b } } else { out[k] = v } }
        return out
    }
    private static func time(_ d: [String: Any]) -> (Double, Bool)? {
        for (k, v) in d where timeKeys.contains(k.lowercased()) {
            if let n = (v as? NSNumber)?.doubleValue ?? (v as? String).flatMap(Double.init) { let s = Insta360Reader.seconds(n); return (s, s > 1e9) }
            if let s = v as? String, let x = Dates.parse(s) { return (x, true) }
        }
        return nil
    }
}
