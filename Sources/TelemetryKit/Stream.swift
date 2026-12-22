import Foundation

/// One column of a stream, e.g. "lat (deg)".
public struct Channel: Equatable, Sendable {
    public let name: String
    public let unit: String
    public init(_ name: String, _ unit: String) { self.name = name; self.unit = unit }
}

/// Timed samples sharing one clock. Times are seconds from the start of the video.
public struct TelemetryStream: Sendable {
    public let id: String
    public let name: String
    public let channels: [Channel]
    public private(set) var times: [Double] = []
    /// Row-major: one row of `channels.count` values per sample.
    public private(set) var rows: [[Double]] = []
    /// False when the source itself says the sample is unreliable (no GPS fix, poor precision).
    public private(set) var valid: [Bool] = []

    public init(id: String, name: String, channels: [Channel]) {
        self.id = id; self.name = name; self.channels = channels
    }

    public var count: Int { times.count }

    public mutating func append(time: Double, row: [Double], valid isValid: Bool = true) {
        precondition(row.count == channels.count, "row width must match channels")
        times.append(time); rows.append(row)
        valid.append(isValid && row.allSatisfy(\.isFinite))
    }

    public func channelIndex(_ name: String) -> Int? { channels.firstIndex { $0.name == name } }

    /// Average samples per second.
    public var rate: Double {
        guard count > 1, let first = times.first, let last = times.last, last > first else { return 0 }
        return Double(count - 1) / (last - first)
    }

    /// Value at a moment, interpolated between neighbours.
    /// Returns nil rather than inventing a value across bad samples or long gaps.
    public func value(_ channel: Int, at time: Double, maxGap: Double = 2, edgeHold: Double = 0.25) -> Double? {
        guard !times.isEmpty else { return nil }
        var lo = 0, hi = times.count            // first index with times[i] > time
        while lo < hi {
            let mid = (lo + hi) / 2
            if times[mid] <= time { lo = mid + 1 } else { hi = mid }
        }
        if lo == 0 {
            return valid[0] && times[0] - time <= edgeHold ? rows[0][channel] : nil
        }
        let a = lo - 1
        guard valid[a] else { return nil }
        if lo == times.count {
            return time - times[a] <= edgeHold ? rows[a][channel] : nil
        }
        if times[a] == time { return rows[a][channel] }
        let span = times[lo] - times[a]
        guard valid[lo], span <= maxGap else { return nil }
        let f = (time - times[a]) / span
        return rows[a][channel] + (rows[lo][channel] - rows[a][channel]) * f
    }

    /// Largest reliable value in a channel.
    public func maximum(_ channel: Int) -> Double? {
        zip(rows, valid).lazy.filter { $0.1 }.map { $0.0[channel] }.max()
    }
}

/// Written values, such as a text column in a CSV.
public struct TextStream: Sendable {
    public let name: String
    public var times: [Double] = []
    public var values: [String] = []
    public init(name: String) { self.name = name }
    public func value(at t: Double) -> String? {
        guard let i = times.lastIndex(where: { $0 <= t }) else { return nil }
        return values[i]
    }
}

/// Everything read from one file.
public struct Recording: Sendable {
    public var device: String
    public var duration: Double
    public var streams: [TelemetryStream]
    /// UTC time at the first frame, when the source has a trustworthy clock.
    public var startDate: Date?
    public var warnings: [String]
    public var texts: [TextStream] = []
    /// True when times already line up with the video (data came from inside the clip).
    public var isEmbedded = false

    public init(device: String, duration: Double, streams: [TelemetryStream], startDate: Date? = nil, warnings: [String] = []) {
        self.device = device; self.duration = duration; self.streams = streams
        self.startDate = startDate; self.warnings = warnings
    }

    /// Clock time without a known zone. Shown to the user, never used to sync.
    public var localStart: Date?

    public func stream(_ id: String) -> TelemetryStream? { streams.first { $0.id == id } }

    public func shifted(by seconds: Double) -> Recording {
        var r = self
        r.streams = streams.map { s in
            var n = TelemetryStream(id: s.id, name: s.name, channels: s.channels)
            for i in 0..<s.count { n.append(time: s.times[i] + seconds, row: s.rows[i], valid: s.valid[i]) }
            return n
        }
        r.texts = texts.map { var t = $0; t.times = t.times.map { $0 + seconds }; return t }
        r.startDate = startDate?.addingTimeInterval(-seconds)
        return r
    }

    /// Joins recordings from consecutive clips. `starts` are the video times where each begins.
    public static func joined(_ parts: [(recording: Recording, start: Double)], duration: Double) -> Recording? {
        guard var out = parts.first.map({ $0.recording.shifted(by: $0.start) }) else { return nil }
        for p in parts.dropFirst() {
            let r = p.recording.shifted(by: p.start)
            for s in r.streams {
                guard let i = out.streams.firstIndex(where: { $0.id == s.id && $0.channels == s.channels }) else { out.streams.append(s); continue }
                for k in 0..<s.count where s.times[k] > (out.streams[i].times.last ?? -.infinity) {
                    out.streams[i].append(time: s.times[k], row: s.rows[k], valid: s.valid[k])
                }
            }
            for w in r.warnings where !out.warnings.contains(w) { out.warnings.append(w) }
            if out.startDate == nil { out.startDate = r.startDate }
        }
        out.duration = duration
        return out
    }
}

public enum TelemetryError: LocalizedError, Equatable {
    case notMP4(String)
    case damaged(String)
    case noTelemetry(String)
    case unsupported(String)

    public var errorDescription: String? {
        switch self {
        case .notMP4(let s): return "Not a readable MP4 or MOV file: \(s)"
        case .damaged(let s): return "The file looks damaged or incomplete: \(s)"
        case .noTelemetry(let s), .unsupported(let s): return s
        }
    }
}
