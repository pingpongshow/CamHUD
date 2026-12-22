import Foundation

public enum CSVExport {
    /// One stream as CSV, with column names in the "name (unit)" style common to telemetry tools.
    public static func text(_ s: TelemetryStream) -> String {
        var out = (["time (s)"] + s.channels.map { $0.unit.isEmpty ? $0.name : "\($0.name) (\($0.unit))" } + ["reliable"])
            .map { $0.replacingOccurrences(of: ",", with: ";") }.joined(separator: ",") + "\n"
        for i in 0..<s.count {
            out += String(format: "%.4f", s.times[i])
            for v in s.rows[i] { out += "," + (v.isFinite ? "\(v)" : "") }
            out += s.valid[i] ? ",1\n" : ",0\n"
        }
        return out
    }
}
