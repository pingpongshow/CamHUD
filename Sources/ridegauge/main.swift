import Foundation
import GaugeKit
import RenderKit
import TelemetryFixtures
import TelemetryKit

let usage = """
RideGauge: put ride data on your video

  ridegauge info <file>                    Show what data a clip or log contains
  ridegauge csv <file> [-o folder]         Save every data stream as CSV
  ridegauge gpx <file> <output.gpx>        Save the route as GPX
  ridegauge burn <clip> <output> [options] Draw gauges on a video
  ridegauge render <project> <output>      Export a project made in the app
  ridegauge picture <project> <out.png> --at <seconds>
  ridegauge presets                        List ready-made layouts
  ridegauge demo <output> [options]        Make a test clip with known speeds

Burn options
  --preset <name>          layout, default Basic
  --data <file>            also use a GPX, FIT, CSV or other log
  --units metric|imperial|nautical
  --format hevc|h264|prores4444|hevcAlpha|png   default hevc
  --from <seconds> --to <seconds>
  --overwrite              replace an existing output file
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
        let r = try TelemetryFile.read(url: try positional(["<file>"])[0])
        print("Source:  \(r.device)\nLength:  \(String(format: "%.1f", r.duration)) s")
        if let d = r.startDate { print("Started: \(d.formatted(.iso8601)) ") }
        let d = DataSet(r); print("Can show: \(d.available.map { Metric.named($0).title }.joined(separator: ", "))"); print("Streams:")
        for s in r.streams { print("  \(s.id): \(s.count) samples, \(String(format: "%.1f", s.rate)) per second [\(s.channels.map(\.name).joined(separator: ", "))]") }
        r.warnings.forEach { print("Note: \($0)") }

    case "csv":
        let folder = try option("-o")
        let input = try positional(["<file>"])[0]
        let r = try TelemetryFile.read(url: input)
        let out = folder.map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? input.deletingPathExtension().appendingPathExtension("telemetry")
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        for s in r.streams {
            let safe = s.id.map { $0.isLetter || $0.isNumber ? $0 : "_" }
            try CSVExport.text(s).write(to: out.appendingPathComponent(String(safe) + ".csv"), atomically: true, encoding: .utf8)
        }
        r.warnings.forEach { note("Note: \($0)") }
        print("Saved \(r.streams.count) file(s) in \(out.path)")

    case "gpx":
        let f = try positional(["<file>", "<output.gpx>"]), d = DataSet(try TelemetryFile.read(url: f[0]))
        guard d.track.times.count > 1 else { throw UsageError("This file has no route.") }
        guard !FileManager.default.fileExists(atPath: f[1].path) else { throw UsageError("\(f[1].lastPathComponent) already exists.") }
        try GPXExport.text(d, name: f[0].deletingPathExtension().lastPathComponent).write(to: f[1], atomically: true, encoding: .utf8)
        if d.recording.startDate == nil { note("Note: this file has no clock time, so the GPX starts in 1970.") }
        print("Saved \(d.track.times.count) points in \(f[1].path)")

    case "reference": try Reference.write(try positional(["<docs folder>"])[0])

    case "presets": Preset.all.forEach { print("\($0.name): \($0.about)") }

    case "burn", "render", "picture":
        let overwrite = flag("--overwrite"), at = try number("--at", 0...1_000_000)
        var loaded: LoadedProject, out: URL
        if command == "burn" {
            let name = try option("--preset") ?? "Basic", log = try option("--data"), units = try option("--units"), format = try option("--format"), a = try number("--from", 0...1_000_000), b = try number("--to", 0...1_000_000)
            guard let preset = Preset.all.first(where: { $0.name.lowercased() == name.lowercased() }) else { throw UsageError("No preset called \(name). See: ridegauge presets") }
            let f = try positional(["<clip>", "<output>"]); out = f[1]
            loaded = await LoadedProject.adding(clips: [f[0]], to: Project())
            if let log { loaded = try loaded.adding(data: URL(fileURLWithPath: (log as NSString).expandingTildeInPath)); note("Sync: \(loaded.project.sources.last!.syncNote)") }
            preset.apply(to: &loaded.project)
            if let units { guard let u = UnitSystem(rawValue: units) else { throw UsageError("--units must be metric, imperial or nautical.") }; loaded.project.look.units = u }
            if let format { guard let x = ExportSettings.Format(rawValue: format) else { throw UsageError("Unknown format \(format).") }; loaded.project.export.format = x }
            loaded.project.inPoint = a; loaded.project.outPoint = b
            loaded.project.gauges = Preset.trimmed(loaded.project.gauges, for: loaded.environment(loaded.project))
            loaded.data.values.forEach { $0.warnings.forEach { note("Note: \($0)") } }
        } else {
            let f = try positional(["<project>", "<output>"]); out = f[1]; loaded = await LoadedProject.load(try Project.open(f[0]))
        }
        loaded.problems.forEach { note("Note: \($0)") }
        if command == "burn", loaded.timeline.isBlank { throw ExportError.noVideo }
        if command == "picture" {
            guard overwrite || !FileManager.default.fileExists(atPath: out.path) else { throw ExportError.exists(out.lastPathComponent) }
            let maps = MapStore(); let e = loaded.environment(loaded.project, map: maps); var q = loaded.project; q.inPoint = at ?? 0; q.outPoint = (at ?? 0) + 0.1; _ = e
            if let s = await maps.prepare(q.gauges, loaded.environment(q, map: maps), canvas: loaded.size(q)) { note("Note: \(s)") }
            try Exporter.png(try await Exporter.still(loaded, loaded.project, at: at ?? 0, maps: maps), to: out); print("Saved \(out.path)"); return
        }
        let ext = loaded.project.export.format.ext
        guard ext.isEmpty || ext == out.pathExtension.lowercased() || (ext == "mp4" && out.pathExtension.lowercased() == "mov") else { throw UsageError("The output name must end in .\(ext).") }
        let tty = isatty(STDERR_FILENO) == 1
        let result = try await Exporter.export(loaded, loaded.project, to: out, overwrite: overwrite) { p in if tty { FileHandle.standardError.write(Data(String(format: "\r%3.0f%%", p * 100).utf8)) } }
        if tty { note("") }
        result.warnings.forEach { note("Note: \($0)") }
        print("Saved \(out.path)\n\(Int(result.size.width))x\(Int(result.size.height)), \(result.frames) frames in \(String(format: "%.1f", result.seconds)) s (\(String(format: "%.0f", Double(result.frames) / result.seconds)) frames per second)")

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
