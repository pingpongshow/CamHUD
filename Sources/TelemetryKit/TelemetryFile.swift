import Foundation

/// Opens any supported file and works out what it is from its contents, not just its name.
public enum TelemetryFile {
    public static let videoExtensions: Set<String> = ["mp4", "mov", "insv", "lrv", "360", "m4v"]
    public static let dataExtensions: Set<String> = ["gpx", "fit", "tcx", "kml", "csv", "tsv", "txt", "log", "nmea", "igc", "vbo", "srt", "json", "gcsv", "insv", "lrv", "mp4", "mov", "360"]

    public static func read(url: URL) throws -> Recording {
        let name = url.lastPathComponent
        let head: [UInt8]
        do { let h = try FileHandle(forReadingFrom: url); head = [UInt8](try h.read(upToCount: 4096) ?? Data()) }
        catch { throw TelemetryError.unsupported("Couldn't open \(name).") }
        guard !head.isEmpty else { throw TelemetryError.noTelemetry("\(name) is empty.") }
        if head.count > 12, Array(head[8..<12]) == Array(".FIT".utf8) { return try FITReader.read(url: url) }
        if Insta360Reader.hasTrailer(url) { return try Insta360Reader.read(url: url) }
        if videoExtensions.contains(url.pathExtension.lowercased()) || (head.count > 8 && Array(head[4..<8]) == Array("ftyp".utf8)) { return try video(url) }

        let start = String(decoding: head, as: UTF8.self), low = start.lowercased()
        let text = { try LineReaders.text(url) }
        if low.contains("<gpx") { return try ActivityXML.read(url: url, kind: "GPX") }
        if low.contains("<trainingcenterdatabase") { return try ActivityXML.read(url: url, kind: "TCX") }
        if low.contains("<kml") { return try ActivityXML.read(url: url, kind: "KML") }
        if low.contains("[header]") && low.contains("file created") || low.contains("[column names]") { return try LineReaders.vbox(try text()) }
        if start.contains("-->") { return try DJIReader.srt(try text()) }
        if let c = start.first(where: { !$0.isWhitespace && $0 != "\u{FEFF}" }), c == "{" || c == "[" { return try FliteReader.json(try Data(contentsOf: url), name: name) }
        if start.range(of: #"\$(G[PNLAB]|I[IN])[A-Z]{3},"#, options: .regularExpression) != nil { return try LineReaders.nmea(try text()) }
        if start.hasPrefix("A"), start.contains("HFDTE") { return try LineReaders.igc(try text()) }
        guard !head.contains(0) || head.starts(with: [0xFF, 0xFE]) else { throw TelemetryError.unsupported("\(name) isn't a file type this app can read.") }
        return try CSVReader.read(try text(), name: name)
    }

    private static func video(_ url: URL) throws -> Recording {
        let f = try MP4File(url: url)
        if f.tracks.contains(where: { $0.format == "gpmd" }) { return try GoProReader.read(url: url) }
        if let t = f.tracks.first(where: { $0.format == "djmd" }) { return try DJIReader.read(track: t, file: f) }
        if let t = f.tracks.first(where: { $0.format == "camm" }) { return try CAMMReader.read(track: t, file: f) }
        if let t = f.tracks.first(where: { ["text", "sbtl", "subt"].contains($0.handler) && !$0.samples.isEmpty }), let r = try? DJIReader.subtitles(track: t, file: f) { return r }
        throw TelemetryError.noTelemetry("No telemetry in \(url.lastPathComponent). Edited or re-exported clips usually lose it. Try the original, or add a GPX, FIT or CSV file.")
    }
}
