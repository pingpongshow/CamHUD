import Foundation

/// Minimal MP4/MOV reader: finds tracks and the byte range and time of every sample.
/// Only the index is loaded, so multi-gigabyte clips open quickly.
public struct MP4File {
    public struct Sample { public let offset: UInt64; public let size: Int; public let time: Double; public let duration: Double }
    public struct Track {
        public let handler: String      // "vide", "soun", "meta"
        public let format: String       // "avc1", "gpmd", ...
        public let duration: Double
        public let samples: [Sample]
    }

    public let tracks: [Track]
    public let duration: Double
    /// Camera model text from `udta`, when present.
    public let firmware: String?
    private let handle: FileHandle

    public init(url: URL) throws {
        do { handle = try FileHandle(forReadingFrom: url) }
        catch { throw TelemetryError.notMP4("couldn't open \(url.lastPathComponent)") }
        let size = try handle.seekToEnd()

        var pos: UInt64 = 0, moov: Data?, sawFtyp = false
        while pos + 8 <= size {
            let head = ByteReader(try Self.read(handle, pos, Int(min(16, size - pos))))
            guard let s32 = head.u32(0), let type = head.ascii(4, 4) else { break }
            var boxSize = UInt64(s32), header: UInt64 = 8
            if s32 == 1 { guard let s = head.u64(8) else { break }; boxSize = s; header = 16 }
            if s32 == 0 { boxSize = size - pos }
            guard boxSize >= header else {
                if moov != nil { break }
                throw TelemetryError.notMP4("bad '\(type)' section")
            }
            if type == "ftyp" { sawFtyp = true }
            guard boxSize <= size - pos else {
                throw sawFtyp ? TelemetryError.damaged("'\(type)' runs past the end of the file. The copy or recording may have been cut short.")
                              : TelemetryError.notMP4("unrecognised contents")
            }
            if type == "moov", moov == nil {
                guard boxSize < 512 << 20 else { throw TelemetryError.damaged("index is implausibly large") }
                moov = try Self.read(handle, pos + header, Int(boxSize - header))
                break       // Insta360 appends its own data after this point
            }
            pos += boxSize
        }
        guard let moov else {
            throw sawFtyp ? TelemetryError.damaged("no index found. The recording may have been cut short.")
                          : TelemetryError.notMP4("unrecognised contents")
        }

        let r = ByteReader(moov)
        let top = Self.boxes(r, 0..<r.count)
        var tracks: [Track] = []
        for trak in top where trak.type == "trak" {
            if let t = try Self.track(r, trak.body, fileSize: size) { tracks.append(t) }
        }
        self.tracks = tracks
        var length = tracks.map(\.duration).max() ?? 0
        if let video = tracks.first(where: { $0.handler == "vide" }) { length = video.duration }
        duration = length
        firmware = top.first { $0.type == "udta" }
            .flatMap { u in Self.boxes(r, u.body).first { $0.type == "FIRM" } }
            .flatMap { r.ascii($0.body.lowerBound, $0.body.count) }
            .map { $0.trimmingCharacters(in: .controlCharacters.union(.whitespaces)) }
    }

    public func data(for sample: Sample) throws -> Data { try Self.read(handle, sample.offset, sample.size) }

    private static func read(_ h: FileHandle, _ offset: UInt64, _ count: Int) throws -> Data {
        try h.seek(toOffset: offset)
        guard let d = try h.read(upToCount: count), d.count == count else {
            throw TelemetryError.damaged("ended unexpectedly")
        }
        return d
    }

    private struct Box { let type: String; let body: Range<Int> }

    private static func boxes(_ r: ByteReader, _ range: Range<Int>) -> [Box] {
        var out: [Box] = [], p = range.lowerBound
        while p + 8 <= range.upperBound, let s32 = r.u32(p), let type = r.ascii(p + 4, 4) {
            var size = Int(s32), header = 8
            if s32 == 1 { guard let s = r.u64(p + 8), s < UInt64(Int.max) else { break }; size = Int(s); header = 16 }
            if s32 == 0 { size = range.upperBound - p }
            guard size >= header, size <= range.upperBound - p else { break }
            out.append(Box(type: type, body: p + header..<p + size))
            p += size
        }
        return out
    }

    private static func track(_ r: ByteReader, _ range: Range<Int>, fileSize: UInt64) throws -> Track? {
        guard let mdia = boxes(r, range).first(where: { $0.type == "mdia" }) else { return nil }
        let m = boxes(r, mdia.body)
        guard let mdhd = m.first(where: { $0.type == "mdhd" })?.body,
              let hdlr = m.first(where: { $0.type == "hdlr" })?.body,
              let minf = m.first(where: { $0.type == "minf" }),
              let stbl = boxes(r, minf.body).first(where: { $0.type == "stbl" }),
              let version = r.u8(mdhd.lowerBound),
              let scale = r.u32(mdhd.lowerBound + (version == 1 ? 20 : 12)), scale > 0,
              let ticks = version == 1 ? r.u64(mdhd.lowerBound + 24) : r.u32(mdhd.lowerBound + 16).map(UInt64.init),
              let handler = r.ascii(hdlr.lowerBound + 8, 4) else { return nil }
        let timescale = Double(scale)

        var table: [String: Range<Int>] = [:]
        for b in boxes(r, stbl.body) { table[b.type] = b.body }
        guard let stsd = table["stsd"], let format = r.ascii(stsd.lowerBound + 12, 4) else { return nil }
        let duration = Double(ticks) / timescale

        // Only metadata samples are ever read directly; AVFoundation handles picture and sound.
        guard handler != "vide", handler != "soun" else {
            return Track(handler: handler, format: format, duration: duration, samples: [])
        }

        func entries(_ name: String, _ stride: Int, header: Int = 8) throws -> (start: Int, n: Int)? {
            guard let b = table[name] else { return nil }
            guard let n = r.u32(b.lowerBound + header - 4), Int(n) * stride <= b.count - header else {
                throw TelemetryError.damaged("bad '\(name)' table")
            }
            return (b.lowerBound + header, Int(n))
        }

        guard let stsz = table["stsz"], let fixed = r.u32(stsz.lowerBound + 4), let nSamples = r.u32(stsz.lowerBound + 8) else { return nil }
        var sizes: [Int] = []
        if fixed > 0 {
            guard UInt64(fixed) * UInt64(nSamples) <= fileSize else { throw TelemetryError.damaged("bad sample sizes") }
            sizes = Array(repeating: Int(fixed), count: Int(nSamples))
        } else if let e = try entries("stsz", 4, header: 12) {
            sizes = (0..<e.n).map { Int(r.u32(e.start + $0 * 4)!) }
        }

        var chunks: [UInt64] = []
        if let e = try entries("stco", 4) { chunks = (0..<e.n).map { UInt64(r.u32(e.start + $0 * 4)!) } }
        else if let e = try entries("co64", 8) { chunks = (0..<e.n).map { r.u64(e.start + $0 * 8)! } }

        var perChunk: [(first: Int, n: Int)] = []
        if let e = try entries("stsc", 12) {
            perChunk = (0..<e.n).map { (Int(r.u32(e.start + $0 * 12)!), Int(r.u32(e.start + $0 * 12 + 4)!)) }
        }

        var durations: [UInt32] = []
        if let e = try entries("stts", 8) {
            for i in 0..<e.n {
                let n = Int(r.u32(e.start + i * 8)!), d = r.u32(e.start + i * 8 + 4)!
                durations.append(contentsOf: repeatElement(d, count: min(n, max(0, sizes.count - durations.count))))
            }
        }

        var samples: [Sample] = [], tick: UInt64 = 0, rule = 0
        samples.reserveCapacity(sizes.count)
        outer: for (c, base) in chunks.enumerated() {
            while rule + 1 < perChunk.count, perChunk[rule + 1].first <= c + 1 { rule += 1 }
            guard rule < perChunk.count else { break }
            var offset = base
            for _ in 0..<perChunk[rule].n {
                let i = samples.count
                guard i < sizes.count, i < durations.count else { break outer }
                guard offset <= fileSize, UInt64(sizes[i]) <= fileSize - offset else { throw TelemetryError.damaged("data points outside the file") }
                samples.append(Sample(offset: offset, size: sizes[i], time: Double(tick) / timescale, duration: Double(durations[i]) / timescale))
                offset += UInt64(sizes[i]); tick += UInt64(durations[i])
            }
        }
        return Track(handler: handler, format: format, duration: duration, samples: samples)
    }
}
