import AVFoundation
import Foundation
import GaugeKit
import TelemetryKit

/// One data file used in a project. Clips' own data is added as a source too.
public struct SourceRef: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case clips, file, demo }
    public var id = UUID()
    public var kind = Kind.file
    public var path = "", name = ""
    public var link = SyncLink()
    public var filter = DataFilter()
    /// How the sync was set, shown to the user.
    public var syncNote = ""
    public init() {}
    public init(kind: Kind, path: String = "", name: String) { self.kind = kind; self.path = path; self.name = name }
}

public struct Grade: Codable, Hashable, Sendable {
    public var exposure = 0.0, contrast = 1.0, saturation = 1.0, warmth = 0.0, highlights = 0.0, shadows = 0.0
    public init() {}
    public var isNeutral: Bool { self == Grade() }
}
/// Shaded strips along the edges that help gauges stand out. Sizes are fractions of the picture.
public struct Drawers: Codable, Hashable, Sendable {
    public var top = 0.0, bottom = 0.0, left = 0.0, right = 0.0, color = RGBA(0, 0, 0, 0.55), soft = false
    public init() {}
}
public struct ExportSettings: Codable, Hashable, Sendable {
    public enum Format: String, Codable, CaseIterable, Sendable { case hevc, h264, prores4444, hevcAlpha, png
        public var title: String { switch self { case .hevc: "HEVC (H.265) video"; case .h264: "H.264 video"; case .prores4444: "Transparent ProRes 4444"; case .hevcAlpha: "Transparent HEVC"; case .png: "PNG pictures" } }
        public var isTransparent: Bool { self == .prores4444 || self == .hevcAlpha || self == .png }
        public var ext: String { switch self { case .hevc, .h264: "mp4"; case .png: ""; default: "mov" } }
    }
    public enum Background: String, Codable, CaseIterable, Sendable { case video, green, blue, black
        public var title: String { switch self { case .video: "Your video"; case .green: "Green screen"; case .blue: "Blue screen"; case .black: "Black" } } }
    public var format = Format.hevc, background = Background.video
    /// 0 keeps about the original's bitrate.
    public var megabits = 0.0
    /// Gauges redraw on every frame divided by this.
    public var gaugeStep = 1
    public var audio = true, timecode = false
    public init() {}
}
public struct Soundtrack: Codable, Hashable, Sendable { public var path = "", volume = 0.6, loop = true, clipVolume = 1.0; public init() {} }
/// Places the gauges on a flat screen floating inside a 360 video.
public struct Panorama: Codable, Hashable, Sendable { public var enabled = false, yaw = 0.0, pitch = -8.0, width = 75.0; public init() {} }

public struct Project: Codable, Hashable, Sendable {
    public var version = 1
    public var name = "Untitled"
    public var clips: [String] = []
    public var sources: [SourceRef] = []
    /// 0 follows the video.
    public var width = 0, height = 0, fps = 0.0
    public var fill = false                    // crop to fill instead of fitting inside
    /// Length when there is no video.
    public var blankSeconds = 60.0
    public var inPoint: Double?, outPoint: Double?
    public var look = Look(), rider = RiderSettings(), laps = LapSettings()
    public var gauges: [Gauge] = []
    /// Minutes from UTC. Nil uses this Mac's zone.
    public var zoneMinutes: Int?
    public var grade = Grade(), drawers = Drawers(), sound = Soundtrack(), panorama = Panorama()
    public var export = ExportSettings()
    /// Address of map tiles with {z}, {x} and {y}, for the Custom map style.
    public var tileAddress = "", tileCredit = ""
    public init() {}

    public var zone: TimeZone { zoneMinutes.flatMap { TimeZone(secondsFromGMT: $0 * 60) } ?? .current }

    public func save(to url: URL) throws {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try e.encode(self).write(to: url, options: .atomic)
    }
    public static func open(_ url: URL) throws -> Project {
        do {
            var p = try Lenient.decode(try Data(contentsOf: url), over: Project(), elements: ["gauges": Lenient.template(Gauge()), "sources": Lenient.template(SourceRef())])
            // Every gauge and source needs its own identity.
            var seen = Set<UUID>()
            for i in p.gauges.indices where !seen.insert(p.gauges[i].id).inserted { p.gauges[i].id = UUID() }
            for i in p.sources.indices where !seen.insert(p.sources[i].id).inserted { p.sources[i].id = UUID() }
            // Files moved together with the project are found beside it.
            let folder = url.deletingLastPathComponent()
            func find(_ s: String) -> String { let q = folder.appendingPathComponent((s as NSString).lastPathComponent).path; return s.isEmpty || FileManager.default.fileExists(atPath: s) || !FileManager.default.fileExists(atPath: q) ? s : q }
            p.clips = p.clips.map(find); for i in p.sources.indices { p.sources[i].path = find(p.sources[i].path) }; p.sound.path = find(p.sound.path)
            for i in p.gauges.indices where p.gauges[i].form == .image || p.gauges[i].form == .video || p.gauges[i].style == .image { p.gauges[i].options.content = find(p.gauges[i].options.content) }
            return p
        } catch { throw TelemetryError.unsupported("\(url.lastPathComponent) isn't a RideGauge project, or it's damaged.") }
    }
}

/// A project with its files opened, ready to preview or export.
public struct LoadedProject: @unchecked Sendable {
    public var project: Project
    public var timeline: Timeline
    public var data: [UUID: Recording] = [:]
    public var problems: [String] = []
    public init(project: Project, timeline: Timeline) { self.project = project; self.timeline = timeline }

    public func sets(_ p: Project) -> [DataSource] {
        p.sources.compactMap { s in data[s.id].map { DataSource(id: s.id, name: s.name, data: DataSet($0, filter: s.filter, rider: p.rider), link: s.link) } }
    }
    public func environment(_ p: Project, sources: [DataSource]? = nil, map: MapSource? = nil, media: MediaSource? = nil) -> GaugeEnvironment {
        GaugeEnvironment(sources: sources ?? sets(p), look: p.look, rider: p.rider, laps: p.laps, range: range(p), fps: rate(p), zone: p.zone, videoDate: timeline.date, map: map, media: media)
    }
    public func duration(_ p: Project) -> Double { timeline.isBlank ? max(p.blankSeconds, 0.5) : timeline.duration }
    public func range(_ p: Project) -> ClosedRange<Double> {
        let d = duration(p), a = min(max(p.inPoint ?? 0, 0), d), b = min(max(p.outPoint ?? d, 0), d); return b > a ? a...b : 0...d
    }
    public func rate(_ p: Project) -> Double { p.fps > 0 ? p.fps : timeline.fps }
    public func size(_ p: Project) -> CGSize {
        func even(_ v: Double) -> Double { max(2, (v / 2).rounded() * 2) }
        let s = timeline.size
        if p.width > 0, p.height > 0 { return CGSize(width: even(Double(p.width)), height: even(Double(p.height))) }
        return CGSize(width: even(s.width), height: even(s.height))
    }

    public static func load(_ project: Project) async -> LoadedProject {
        var out = LoadedProject(project: project, timeline: await Timeline.make(project.clips))
        out.problems += out.timeline.problems
        for s in project.sources {
            do {
                switch s.kind {
                case .demo: out.data[s.id] = DemoRide.recording(seconds: max(project.blankSeconds, 30))
                case .file: out.data[s.id] = try TelemetryFile.read(url: URL(fileURLWithPath: s.path))
                case .clips:
                    let parts = out.timeline.parts.compactMap { p in (try? TelemetryFile.read(url: p.url)).map { (recording: $0, start: p.start) } }
                    if let r = Recording.joined(parts, duration: out.timeline.duration) { out.data[s.id] = r }
                }
            } catch { out.problems.append("\(s.name): \(error.localizedDescription)") }
        }
        return out
    }

    /// Adds clips to a project and picks up the data recorded inside them.
    public static func adding(clips urls: [URL], to project: Project) async -> LoadedProject {
        var p = project
        // GoPro and Insta360 number split recordings, so name order is time order.
        p.clips += urls.map(\.path).sorted { Self.order($0) < Self.order($1) }.filter { !p.clips.contains($0) }
        if !p.sources.contains(where: { $0.kind == .clips }) { p.sources.insert(SourceRef(kind: .clips, name: "Camera"), at: 0) }
        var l = await load(p)
        if let i = l.project.sources.firstIndex(where: { $0.kind == .clips }) {
            if let r = l.data[l.project.sources[i].id] { l.project.sources[i].name = r.device; l.project.sources[i].syncNote = "Recorded in the video" }
            else { l.project.sources.remove(at: i) }
        }
        return l
    }
    /// GX020034 is chapter 2 of recording 34, so sort by recording, then chapter.
    static func order(_ path: String) -> String {
        let n = ((path as NSString).lastPathComponent as NSString).deletingPathExtension.uppercased()
        if n.count == 8, ["GX", "GH", "GL", "GP", "GS"].contains(n.prefix(2)), n.dropFirst(2).allSatisfy(\.isNumber) { return "G" + n.suffix(4) + n.dropFirst(2).prefix(2) }
        if n.hasPrefix("GOPR"), n.count == 8 { return "G" + n.suffix(4) + "00" }
        return n
    }

    /// Adds a data file and lines it up with the video as well as it can.
    public func adding(data url: URL) throws -> LoadedProject {
        var out = self, s = SourceRef(kind: .file, path: url.path, name: url.lastPathComponent)
        let r = try TelemetryFile.read(url: url)
        (s.link, s.syncNote) = sync(r)
        out.data[s.id] = r; out.project.sources.append(s)
        return out
    }
    public func sync(_ r: Recording) -> (SyncLink, String) {
        let d = duration(project), set = DataSet(r)
        func overlaps(_ l: SyncLink) -> Bool { l.data(0) < r.duration && l.data(d) > 0 }
        if let cam = sets(project).first(where: { $0.data.recording.isEmbedded && $0.data.track.times.count > 1 }) {
            let clock = cam.data.recording.startDate.flatMap { SyncLink.byClock(r, videoStart: $0) }
            if let m = SyncLink.bySpeed(set, against: cam.data, cameraLink: cam.link, duration: d) { return (m.link, "Matched to the camera's speed (\(Int(m.match * 100))% alike)") }
            if let clock, overlaps(clock) { return (clock, "Matched by GPS clock") }
        }
        if let v = timeline.date, let l = SyncLink.byClock(r, videoStart: v) {
            if overlaps(l) { return (l, "Matched by the video's date. Camera clocks drift, so check it.") }
            // Many cameras save local time as if it were UTC.
            for h in stride(from: -14.0, through: 14, by: 0.5) { let q = SyncLink(offset: l.offset + h * 3600); if q.data(0) >= -5, q.data(d) <= r.duration + 5, abs(h) > 0 { return (q, "Matched by the video's date after a \(h > 0 ? "+" : "")\(h.formatted()) hour correction. Please check it.") } }
        }
        return (SyncLink(), "Not lined up yet. Set it in Sync.")
    }
}

/// The project's clips joined end to end.
public struct Timeline: @unchecked Sendable {
    public struct Part: Sendable { public let url: URL, start: Double, duration: Double }
    public var asset: AVAsset?
    public var parts: [Part] = []
    public var duration = 0.0, fps = 30.0, size = CGSize(width: 1920, height: 1080), dataRate = 0.0
    var natural = CGSize.zero, transform = CGAffineTransform.identity, deep = false, extensions: [CFString: Any] = [:]
    public var date: Date?
    public var hasAudio = false, isHDR = false
    public var problems: [String] = []
    public var isBlank: Bool { asset == nil }
    public init() {}

    public static func make(_ paths: [String]) async -> Timeline {
        var out = Timeline(), pieces: [(AVURLAsset, AVAssetTrack, CMTimeRange)] = []
        for p in paths {
            let a = AVURLAsset(url: Self.playable(URL(fileURLWithPath: p)), options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]), name = (p as NSString).lastPathComponent
            guard FileManager.default.fileExists(atPath: p) else { out.problems.append("\(name) can't be found. It may have been moved or its drive isn't connected."); continue }
            guard let v = try? await a.loadTracks(withMediaType: .video).first, let r = try? await v.load(.timeRange) else { out.problems.append("\(name) has no video this Mac can play."); continue }
            if pieces.isEmpty, let (n, t, rate, f, fps) = try? await v.load(.naturalSize, .preferredTransform, .estimatedDataRate, .formatDescriptions, .nominalFrameRate) {
                let b = CGRect(origin: .zero, size: n).applying(t)
                out.natural = n; out.transform = t; out.size = CGSize(width: abs(b.width).rounded(), height: abs(b.height).rounded()); out.dataRate = Double(rate)
                out.fps = Self.exact(Double(fps)); out.extensions = f.first.flatMap { CMFormatDescriptionGetExtensions($0) as? [CFString: Any] } ?? [:]
                out.deep = (out.extensions[kCMFormatDescriptionExtension_BitsPerComponent] as? Int ?? 8) > 8
                let c = out.extensions[kCMFormatDescriptionExtension_TransferFunction] as? String
                out.isHDR = c == AVVideoTransferFunction_ITU_R_2100_HLG || c == AVVideoTransferFunction_SMPTE_ST_2084_PQ
                out.date = try? await a.load(.creationDate)?.load(.dateValue)
            }
            pieces.append((a, v, r))
        }
        guard let first = pieces.first else { return out }
        if pieces.count == 1 {
            out.asset = first.0; out.duration = first.2.duration.seconds; out.parts = [Part(url: first.0.url, start: 0, duration: out.duration)]
            out.hasAudio = !((try? await first.0.loadTracks(withMediaType: .audio)) ?? []).isEmpty
            return out
        }
        let c = AVMutableComposition(); let v = c.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!; var sound: AVMutableCompositionTrack?, at = CMTime.zero
        for (a, t, r) in pieces {
            do {
                try v.insertTimeRange(r, of: t, at: at)
                if let s = try? await a.loadTracks(withMediaType: .audio).first {
                    if sound == nil { sound = c.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) }
                    try? sound?.insertTimeRange(r, of: s, at: at)
                }
                out.parts.append(Part(url: a.url, start: at.seconds, duration: r.duration.seconds)); at = at + r.duration
            } catch { out.problems.append("\(a.url.lastPathComponent) couldn't be joined to the others.") }
        }
        v.preferredTransform = out.transform; out.asset = c; out.duration = at.seconds; out.hasAudio = sound != nil
        return out
    }
    /// Insta360 files are MP4s under another name, which the system won't open. A link with the right ending fixes that.
    static func playable(_ u: URL) -> URL {
        guard ["insv", "lrv", "360"].contains(u.pathExtension.lowercased()) else { return u }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("RideGauge-links"); try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var h = 5381; for b in u.path.utf8 { h = h &* 33 &+ Int(b) }
        let l = folder.appendingPathComponent("\(UInt(bitPattern: h))-\(u.deletingPathExtension().lastPathComponent).mp4")
        if (try? FileManager.default.destinationOfSymbolicLink(atPath: l.path)) != u.path { try? FileManager.default.removeItem(at: l); try? FileManager.default.createSymbolicLink(at: l, withDestinationURL: u) }
        return l
    }
    static func exact(_ f: Double) -> Double {
        for k in [24.0, 30, 48, 60, 120, 240] where abs(k * 1000 / 1001 - f) < 0.02 { return k * 1000 / 1001 }
        return abs(f - f.rounded()) < 0.02 ? max(1, f.rounded()) : max(1, f)
    }
}
