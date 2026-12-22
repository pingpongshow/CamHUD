import AVFoundation
import CoreImage
import AppKit
import GaugeKit
@preconcurrency import MapKit
import TelemetryKit

/// Loads map pictures in squares and keeps them in memory, and on disk for custom tiles.
/// Apple's maps are drawn by the system. Loading them tells Apple which area is shown.
public final class MapStore: MapSource, @unchecked Sendable {
    struct Key: Hashable { let style: MapStyle, z: Int, x: Int, y: Int }
    private let lock = NSLock()
    private var tiles: [Key: CGImage] = [:], order: [Key] = [], wanted = Set<Key>(), failed: [Key: Int] = [:], busy = Set<Key>()
    private var address = "", creditText = ""
    /// Called on the main queue when new pictures arrive.
    public var onChange: (@Sendable () -> Void)?
    /// Off while exporting, when everything is loaded beforehand.
    public var loadsOnDemand = true
    public private(set) var lastProblem: String?
    static let limit = 900
    public init() {}

    public func configure(address: String, credit: String) { lock.withLock { if address != self.address { tiles = tiles.filter { $0.key.style != .custom }; failed = [:] }; self.address = address; creditText = credit } }
    public func credit(_ s: MapStyle) -> String { switch s { case .none: ""; case .custom: lock.withLock { creditText.isEmpty ? "Map tiles: source not credited" : creditText }; default: "Maps \u{A9} Apple and data providers" } }

    private func zoom(_ area: WorldRect, _ style: MapStyle, _ pixels: Double) -> Int {
        let tile = style == .custom ? 256.0 : 1024, want = pixels / area.w / tile
        return min(max(Int(log2(max(want, 1)).rounded()), 0), style == .custom ? 19 : 18)
    }
    private func keys(_ a: WorldRect, _ style: MapStyle, _ z: Int) -> [Key] {
        let n = Double(1 << z), x0 = Int(floor(a.x * n)), x1 = Int(floor((a.x + a.w) * n)), y0 = max(0, Int(floor(a.y * n))), y1 = min((1 << z) - 1, Int(floor((a.y + a.h) * n)))
        guard x1 - x0 < 24, y1 - y0 < 24, y1 >= y0 else { return [] }
        return (y0...y1).flatMap { y in (x0...x1).map { Key(style: style, z: z, x: $0, y: y) } }
    }

    public func pictures(_ area: WorldRect, style: MapStyle, pixelsAcross: Double) -> [(CGImage, WorldRect)] {
        guard style != .none, area.w > 0 else { return [] }
        let z = zoom(area, style, pixelsAcross); var out: [(CGImage, WorldRect)] = [], missing: [Key] = []
        lock.withLock {
            for k in keys(area, style, z) {
                if let i = tiles[k] { out.append((i, rect(k))) } else {
                    missing.append(k)
                    for up in 1...4 where k.z - up >= 0 {      // show a coarser square meanwhile
                        let q = Key(style: style, z: k.z - up, x: k.x >> up, y: k.y >> up); if let i = tiles[q] { out.insert((i, rect(q)), at: 0); break } }
                }
            }
            for k in missing where failed[k, default: 0] < 3 { wanted.insert(k) }
        }
        if !missing.isEmpty, loadsOnDemand { Task.detached(priority: .utility) { await self.load() } }
        return out
    }
    private func rect(_ k: Key) -> WorldRect { let s = 1 / Double(1 << k.z); return WorldRect(Double(k.x) * s, Double(k.y) * s, s, s) }

    /// Loads everything asked for so far.
    @discardableResult
    public func load(progress: @Sendable (Double) -> Void = { _ in }) async -> Bool {
        let list: [Key] = lock.withLock { let l = wanted.subtracting(busy); wanted.removeAll(); busy.formUnion(l); return Array(l) }
        guard !list.isEmpty else { return true }
        var done = 0, good = 0
        await withTaskGroup(of: (Key, CGImage?).self) { group in
            var i = 0
            func next() { if i < list.count { let k = list[i]; i += 1; group.addTask { (k, await self.fetch(k)) } } }
            for _ in 0..<4 { next() }       // gentle on the map service
            while let (k, img) = await group.next() {
                lock.withLock {
                    busy.remove(k)
                    if let img { tiles[k] = img; order.append(k); if order.count > Self.limit { tiles[order.removeFirst()] = nil } } else { failed[k, default: 0] += 1 }
                }
                if img != nil { good += 1 }
                done += 1; progress(Double(done) / Double(list.count)); next()
            }
        }
        if good > 0, let f = onChange { DispatchQueue.main.async(execute: f) }
        return good == list.count
    }

    private func fetch(_ k: Key) async -> CGImage? {
        if k.style == .custom { return await fetchTile(k) }
        let o = MKMapSnapshotter.Options(), r = rect(k), w = MKMapSize.world.width
        o.mapRect = MKMapRect(x: r.x * w, y: r.y * w, width: r.w * w, height: r.h * w); o.size = CGSize(width: 512, height: 512)
        switch k.style { case .satellite: o.preferredConfiguration = MKImageryMapConfiguration(); case .hybrid: o.preferredConfiguration = MKHybridMapConfiguration(); default: o.preferredConfiguration = MKStandardMapConfiguration() }
        o.appearance = NSAppearance(named: .aqua)
        nonisolated(unsafe) let shot = MKMapSnapshotter(options: o)
        return await withCheckedContinuation { c in
            shot.start(with: .global(qos: .userInitiated)) { s, e in
                _ = shot
                if let e { self.lock.withLock { self.lastProblem = e.localizedDescription } }
                guard let image = s?.image else { c.resume(returning: nil); return }
                var q = CGRect(origin: .zero, size: image.size)
                c.resume(returning: image.representations.compactMap { ($0 as? NSBitmapImageRep)?.cgImage }.first ?? image.cgImage(forProposedRect: &q, context: nil, hints: nil))
            }
        }
    }

    private static let session: URLSession = { let c = URLSessionConfiguration.default; c.httpShouldSetCookies = false; c.timeoutIntervalForRequest = 20; c.httpAdditionalHeaders = ["User-Agent": "RideGauge/1.0"]; c.urlCache = URLCache(memoryCapacity: 20 << 20, diskCapacity: 300 << 20); return URLSession(configuration: c) }()
    private func fetchTile(_ k: Key) async -> CGImage? {
        let a = lock.withLock { address }, n = 1 << k.z
        let s = a.replacingOccurrences(of: "{z}", with: "\(k.z)").replacingOccurrences(of: "{x}", with: "\(((k.x % n) + n) % n)").replacingOccurrences(of: "{y}", with: "\(k.y)")
        guard a.contains("{z}"), let u = URL(string: s), u.scheme == "https" || u.isFileURL else { lock.withLock { lastProblem = "The map address needs https and {z}, {x} and {y}." }; return nil }
        let d: Data?
        if u.isFileURL { d = try? Data(contentsOf: u) } else {
            guard let (b, r) = try? await Self.session.data(from: u), (r as? HTTPURLResponse)?.statusCode == 200 else { lock.withLock { lastProblem = "The map service didn't answer." }; return nil }
            d = b
        }
        return d.flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }.flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
    }

    /// Asks for every square the gauges will need, then waits for them.
    public func prepare(_ gauges: [Gauge], _ e: GaugeEnvironment, canvas: CGSize, progress: @Sendable (Double) -> Void = { _ in }) async -> String? {
        let use = gauges.filter { !$0.hidden && $0.options.mapStyle != .none && [.map, .path, .pathCompass].contains($0.form) }
        guard !use.isEmpty else { return nil }
        let live = loadsOnDemand; loadsOnDemand = false; defer { loadsOnDemand = live }
        for _ in 0..<3 {
            for g in use {
                let step = g.form == .map ? 0.5 : e.range.upperBound - e.range.lowerBound
                for t in stride(from: e.range.lowerBound, through: e.range.upperBound, by: max(step, 0.1)) { autoreleasepool { _ = GaugeRenderer.image(g, e, at: t, canvas: canvas) } }
            }
            let count = lock.withLock { wanted.count }
            if count == 0 { return nil }
            if count > Self.limit { return "This route needs \(count) map squares, more than can be kept at once. Use a wider map area or export a shorter part." }
            if await load(progress: progress) { return nil }
        }
        return "Some of the map couldn't be loaded\(lastProblem.map { " (\($0))" } ?? ""). Check your internet connection."
    }
}

/// Pictures and videos shown inside gauges.
public final class MediaStore: MediaSource, @unchecked Sendable {
    private let lock = NSLock()
    private var pictures: [String: CGImage?] = [:], clips: [String: ClipFrames] = [:]
    public init() {}
    public func picture(_ p: String) -> CGImage? {
        guard !p.isEmpty else { return nil }
        return lock.withLock {
            if let i = pictures[p] { return i }
            let u = URL(fileURLWithPath: p) as CFURL
            var i = CGImageSourceCreateWithURL(u, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 4096, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) }
            if i == nil, let n = NSImage(contentsOfFile: p) { var r = CGRect(x: 0, y: 0, width: 1024, height: 1024 * n.size.height / max(n.size.width, 1)); i = n.cgImage(forProposedRect: &r, context: nil, hints: nil) }   // SVG and PDF
            pictures[p] = .some(i); return i
        }
    }
    public func frame(_ p: String, at t: Double) -> CGImage? {
        guard !p.isEmpty, t >= 0 else { return nil }
        let c = lock.withLock { () -> ClipFrames in if let c = clips[p] { return c }; let c = ClipFrames(URL(fileURLWithPath: p)); clips[p] = c; return c }
        return c.frame(at: t)
    }
}

/// Reads frames in order, jumping only when asked for a distant time.
final class ClipFrames: @unchecked Sendable {
    private let asset: AVURLAsset, lock = NSLock(), context = CIContext(options: [.cacheIntermediates: false])
    private var reader: AVAssetReader?, output: AVAssetReaderTrackOutput?, now: (time: Double, image: CGImage)?, next: (time: Double, buffer: CVPixelBuffer)?
    private var transform = CGAffineTransform.identity, length = 0.0, track: AVAssetTrack?
    init(_ u: URL) { asset = AVURLAsset(url: Timeline.playable(u)) }

    func frame(at t: Double) -> CGImage? {
        lock.lock(); defer { lock.unlock() }
        if track == nil {
            let s = DispatchSemaphore(value: 0)
            Task.detached { [self] in if let v = try? await asset.loadTracks(withMediaType: .video).first { transform = (try? await v.load(.preferredTransform)) ?? .identity; length = (try? await v.load(.timeRange).duration.seconds) ?? 0; track = v }; s.signal() }
            s.wait()
        }
        guard let track, t <= length + 0.05 else { return nil }
        if reader == nil || t < (now?.time ?? 0) - 0.001 || t > (next?.time ?? now?.time ?? 0) + 2 { restart(track, t) }
        while let n = next, n.time <= t + 0.001 { now = (n.time, picture(n.buffer)); pull() }
        return now?.image
    }
    private func restart(_ v: AVAssetTrack, _ t: Double) {
        reader?.cancelReading(); now = nil; next = nil
        guard let r = try? AVAssetReader(asset: asset) else { return }
        let o = AVAssetReaderTrackOutput(track: v, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]); o.alwaysCopiesSampleData = false
        r.timeRange = CMTimeRange(start: CMTime(seconds: max(0, t - 0.1), preferredTimescale: 90_000), duration: .positiveInfinity); r.add(o); r.startReading(); reader = r; output = o; pull()
        if let n = next, n.time > t { now = (n.time, picture(n.buffer)) }
    }
    private func pull() { next = nil; while let s = output?.copyNextSampleBuffer() { if let b = CMSampleBufferGetImageBuffer(s) { next = (CMSampleBufferGetPresentationTimeStamp(s).seconds, b); return } } }
    private func picture(_ b: CVPixelBuffer) -> CGImage {
        var i = CIImage(cvPixelBuffer: b)
        if !transform.isIdentity { let h = i.extent.height; i = i.transformed(by: CGAffineTransform(1, 0, 0, -1, 0, h).concatenating(transform).concatenating(CGAffineTransform(scaleX: 1, y: -1))); i = i.transformed(by: CGAffineTransform(translationX: -i.extent.minX, y: -i.extent.minY)) }
        let k = min(1, 1280 / i.extent.width); if k < 1 { i = i.transformed(by: CGAffineTransform(scaleX: k, y: k)) }
        return context.createCGImage(i, from: i.extent.integral)!
    }
}
