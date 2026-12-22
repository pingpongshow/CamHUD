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

/// Everything read from one file.
public struct Recording: Sendable {
    public var device: String
    public var duration: Double
    public var streams: [TelemetryStream]
    /// UTC time at the first frame, when the source has a trustworthy clock.
    public var startDate: Date?
    public var warnings: [String]

    public init(device: String, duration: Double, streams: [TelemetryStream], startDate: Date? = nil, warnings: [String] = []) {
        self.device = device; self.duration = duration; self.streams = streams
        self.startDate = startDate; self.warnings = warnings
    }

    public func stream(_ id: String) -> TelemetryStream? { streams.first { $0.id == id } }
}

public enum TelemetryError: LocalizedError, Equatable {
    case notMP4(String)
    case damaged(String)
    case noTelemetry(String)

    public var errorDescription: String? {
        switch self {
        case .notMP4(let s): return "Not a readable MP4 or MOV file: \(s)"
        case .damaged(let s): return "The file looks damaged or incomplete: \(s)"
        case .noTelemetry(let s): return s
        }
    }
}
