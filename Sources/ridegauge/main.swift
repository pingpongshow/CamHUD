import Foundation
import GaugeKit
import RenderKit
import TelemetryFixtures
import TelemetryKit

let usage = """
RideGauge: put GoPro speed data on your video

  ridegauge info <clip>                    Show what data a clip contains
  ridegauge csv <clip> [-o folder]         Save every data stream as CSV
  ridegauge burn <clip> <output> [options] Draw a speed gauge on the video
  ridegauge demo <output> [options]        Make a test clip with known speeds

Burn options
  --unit kmh|mph|kn|ms   default kmh
  --max <number>         full-scale value, default chosen from the clip
  --at <x,y>             gauge centre from the top left, 0 to 1, default 0.12,0.80
  --size <number>        gauge height as a fraction of the picture, default 0.26
  --codec hevc|h264      default hevc
  --overwrite            replace an existing output file
Demo options
  --seconds <n>  --4k  --gps5
"""

struct UsageError: LocalizedError { let errorDescription: String?; init(_ s: String) { errorDescription = s } }

nonisolated(unsafe) var words = Array(CommandLine.arguments.dropFirst())
func flag(_ n: String) -> Bool { if let i = words.firstIndex(of: n) { words.remove(at: i); return true }; return false }
func option(_ n: String) throws -> String? {
    guard let i = words.firstIndex(of: n) else { return nil }
    guard i + 1 < words.count else { throw UsageError("\(n) needs a value.") }
    defer { words.removeSubrange(i...i + 1) }
    return words[i + 1]
}
func number(_ n: String, _ range: ClosedRange<Double>) throws -> Double? {
    guard let s = try option(n) else { return nil }
    guard let v = Double(s), range.contains(v) else { throw UsageError("\(n) must be a number from \(range.lowerBound) to \(range.upperBound).") }
    return v
}
func positional(_ names: [String]) throws -> [URL] {
    if let bad = words.first(where: { $0.hasPrefix("-") }) { throw UsageError("Unknown option \(bad).") }
    guard words.count == names.count else { throw UsageError("Expected: \(names.joined(separator: " "))") }
    return words.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) }
}
func note(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

func run() async throws {
    guard let command = words.first, !["help", "--help", "-h"].contains(command) else { print(usage); return }
    words.removeFirst()
    switch command {
    case "info":
        let r = try GoProReader.read(url: try positional(["<clip>"])[0])
        print("Camera:  \(r.device)\nLength:  \(String(format: "%.1f", r.duration)) s")
        if let d = r.startDate { print("Started: \(d.formatted(.iso8601)) (from GPS)") }
        print("Data:")
        for s in r.streams { print("  \(s.id): \(s.count) samples, \(String(format: "%.1f", s.rate)) per second [\(s.channels.map(\.name).joined(separator: ", "))]") }
        r.warnings.forEach { print("Note: \($0)") }

    case "csv":
        let folder = try option("-o")
        let input = try positional(["<clip>"])[0]
        let r = try GoProReader.read(url: input)
        let out = folder.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? input.deletingPathExtension().appendingPathExtension("telemetry")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for s in r.streams {
            let safe = s.id.map { $0.isLetter || $0.isNumber ? $0 : "_" }
            try CSVExport.text(s).write(to: out.appendingPathComponent(String(safe) + ".csv"), atomically: true, encoding: .utf8)
        }
        r.warnings.forEach { note("Note: \($0)") }
        print("Saved \(r.streams.count) file(s) in \(out.path)")

    case "burn":
        guard let unit = SpeedUnit(rawValue: try option("--unit") ?? "kmh") else { throw UsageError("--unit must be kmh, mph, kn or ms.") }
        guard let codec = Exporter.Codec(rawValue: try option("--codec") ?? "hevc") else { throw UsageError("--codec must be hevc or h264.") }
        let top = try number("--max", 1...100_000), size = try number("--size", 0.05...1), at = try option("--at"), overwrite = flag("--overwrite")
        let files = try positional(["<clip>", "<output>"])
        guard ["mp4", "mov"].contains(files[1].pathExtension.lowercased()) else { throw UsageError("The output name must end in .mp4 or .mov.") }
        let r = try GoProReader.read(url: files[0])
        r.warnings.forEach { note("Note: \($0)") }
        guard var overlay = SpeedOverlay(recording: r, unit: unit) else { throw UsageError("This clip has no GPS speed to show.") }
        if let top { overlay.gauge.maximum = top }
        if let size { overlay.gauge.size = size }
        if let at {
            let p = at.split(separator: ",").compactMap { Double($0) }
            guard p.count == 2, p.allSatisfy({ (0...1).contains($0) }) else { throw UsageError("--at needs two numbers from 0 to 1, like 0.12,0.80.") }
            overlay.gauge.center = CGPoint(x: p[0], y: p[1])
        }
        let tty = isatty(STDERR_FILENO) == 1
        let result = try await Exporter.burn(input: files[0], output: files[1], overlay: overlay, codec: codec, overwrite: overwrite) { p in
            if tty { FileHandle.standardError.write(Data(String(format: "\r%3.0f%%", p * 100).utf8)) }
        }
        if tty { note("") }
        result.warnings.forEach { note("Note: \($0)") }
        print("Saved \(files[1].path)\n\(Int(result.size.width))x\(Int(result.size.height)), \(result.frames) frames in \(String(format: "%.1f", result.seconds)) s (\(String(format: "%.0f", Double(result.frames) / result.seconds)) frames per second)")

    case "demo":
        var o = GoProFixture.Options()
        o.seconds = try number("--seconds", 1...600) ?? 20
        if flag("--4k") { o.width = 3840; o.height = 2160 } else { o.width = 1920; o.height = 1080 }
        if flag("--gps5") { o.gps = .gps5 }
        let url = try positional(["<output>"])[0]
        guard !FileManager.default.fileExists(atPath: url.path) else { throw UsageError("\(url.lastPathComponent) already exists.") }
        try await GoProFixture.make(url, o)
        print("Saved \(url.path)")

    default: throw UsageError("Unknown command '\(command)'.\n\n\(usage)")
    }
}

do { try await run() } catch { note("Error: \(error.localizedDescription)"); exit(1) }
