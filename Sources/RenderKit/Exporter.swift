import AVFoundation
import CoreImage
import GaugeKit
import TelemetryKit
import UniformTypeIdentifiers
import VideoToolbox

public struct ExportResult: Sendable { public let url: URL, frames: Int, seconds: Double, size: CGSize, warnings: [String] }

public enum ExportError: LocalizedError {
    case noVideo, exists(String), sameFile, cancelled, failed(String)
    public var errorDescription: String? {
        switch self {
        case .noVideo: "This file has no video."
        case .exists(let p): "\(p) already exists. Choose another name."
        case .sameFile: "The output can't replace an original clip."
        case .cancelled: "Export cancelled."
        case .failed(let s): "Export failed: \(s)"
        }
    }
}

public final class CancelFlag: @unchecked Sendable {
    private let lock = NSLock(); private var on = false
    public init() {}
    public var isCancelled: Bool { lock.withLock { on } }
    public func cancel() { lock.withLock { on = true } }
}

public enum Exporter {
    public static func export(_ loaded: LoadedProject, _ p: Project, to output: URL, overwrite: Bool = false, maps: MapStore? = nil, cancel: CancelFlag = CancelFlag(),
                              progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> ExportResult {
        let fm = FileManager.default, x = p.export, line = loaded.timeline, target = output.resolvingSymlinksInPath().standardizedFileURL
        let inputs = p.clips + p.sources.map(\.path) + [p.sound.path] + p.gauges.map(\.options.content)
        guard !inputs.contains(where: { !$0.isEmpty && URL(fileURLWithPath: $0).resolvingSymlinksInPath().standardizedFileURL == target }) else { throw ExportError.sameFile }
        if fm.fileExists(atPath: output.path), !overwrite { throw ExportError.exists(output.lastPathComponent) }

        let size = loaded.size(p), range = loaded.range(p), fps = loaded.rate(p), began = Date()
        var warnings: [String] = []
        let store = MapStore(); let map = maps ?? store; map.configure(address: p.tileAddress, credit: p.tileCredit)
        let env = loaded.environment(p, map: map, media: MediaStore())
        if let s = await map.prepare(p.gauges, env, canvas: size, progress: { progress($0 * 0.02) }) { warnings.append(s) }
        if cancel.isCancelled { throw ExportError.cancelled }

        let overlayOnly = x.format.isTransparent, showVideo = !overlayOnly && x.background == .video && !line.isBlank
        let painter = Painter(p, env, size: size, line: showVideo ? line : nil)
        // Write beside the destination and move into place only when finished.
        let temp = output.deletingLastPathComponent().appendingPathComponent(".camhud-\(UUID().uuidString)" + (x.format == .png ? "" : ".\(output.pathExtension)"))
        defer { try? fm.removeItem(at: temp) }
        func finish(_ n: Int) throws -> ExportResult {
            if cancel.isCancelled { throw ExportError.cancelled }
            if fm.fileExists(atPath: output.path) { _ = try fm.replaceItemAt(output, withItemAt: temp) } else { try fm.moveItem(at: temp, to: output) }
            progress(1); return ExportResult(url: output, frames: n, seconds: Date().timeIntervalSince(began), size: size, warnings: warnings)
        }

        if x.format == .png {
            try fm.createDirectory(at: temp, withIntermediateDirectories: true)
            let total = max(1, Int(((range.upperBound - range.lowerBound) * fps).rounded()))
            for i in 0..<total {
                if cancel.isCancelled { throw ExportError.cancelled }
                try autoreleasepool { try Self.png(painter.picture(nil, at: range.lowerBound + Double(i) / fps), to: temp.appendingPathComponent(String(format: "frame_%06d.png", i))) }
                if i % 10 == 0 { progress(0.02 + 0.98 * Double(i) / Double(total)); await Task.yield() }
            }
            return try finish(total)
        }

        let deep = line.deep && showVideo && x.format == .hevc
        if line.isHDR, showVideo { warnings.append("This is an HDR clip. Gauge colours may look brighter than intended.") }
        let pixel = overlayOnly ? kCVPixelFormatType_32BGRA : deep ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        let writer = try AVAssetWriter(outputURL: temp, fileType: output.pathExtension.lowercased() == "mov" || overlayOnly ? .mov : .mp4)

        // Picture
        let pixels = size.width * size.height
        let automatic = showVideo && line.dataRate > 0 ? max(line.dataRate * 1.2 * max(pixels / (line.size.width * line.size.height), 0.25), pixels * fps * 0.12) : pixels * fps * 0.12     // room for crisp gauge edges
        var settings: [String: Any] = [AVVideoWidthKey: size.width, AVVideoHeightKey: size.height]
        switch x.format {
        case .prores4444: settings[AVVideoCodecKey] = AVVideoCodecType.proRes4444
        case .hevcAlpha: settings[AVVideoCodecKey] = AVVideoCodecType.hevcWithAlpha; settings[AVVideoCompressionPropertiesKey] = [kVTCompressionPropertyKey_TargetQualityForAlpha as String: 0.9, AVVideoQualityKey: 0.8]
        default:
            settings[AVVideoCodecKey] = x.format == .hevc ? AVVideoCodecType.hevc : .h264
            settings[AVVideoCompressionPropertiesKey] = [
                AVVideoAverageBitRateKey: x.megabits > 0 ? x.megabits * 1e6 : automatic, AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoProfileLevelKey: x.format == .h264 ? AVVideoProfileLevelH264HighAutoLevel : (deep ? kVTProfileLevel_HEVC_Main10_AutoLevel : kVTProfileLevel_HEVC_Main_AutoLevel) as String] as [String: Any]
        }
        if showVideo, let a = line.extensions[kCMFormatDescriptionExtension_ColorPrimaries], let t = line.extensions[kCMFormatDescriptionExtension_TransferFunction], let m = line.extensions[kCMFormatDescriptionExtension_YCbCrMatrix] {
            settings[AVVideoColorPropertiesKey] = [AVVideoColorPrimariesKey: a, AVVideoTransferFunctionKey: t, AVVideoYCbCrMatrixKey: m]
        } else if !overlayOnly { settings[AVVideoColorPropertiesKey] = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2] }
        guard writer.canApply(outputSettings: settings, forMediaType: .video) else { throw ExportError.failed("this Mac can't make \(Int(size.width))x\(Int(size.height)) \(x.format.title)") }
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: settings); videoIn.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoIn, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: pixel, kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height,
            kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()])
        writer.add(videoIn)

        let a = CMTime(seconds: range.lowerBound, preferredTimescale: 90_000), span = CMTimeRange(start: a, end: CMTime(seconds: range.upperBound, preferredTimescale: 90_000))
        let whole = p.inPoint == nil && p.outPoint == nil
        var readers: [AVAssetReader] = [], frames: AVAssetReaderTrackOutput?
        if showVideo, let asset = line.asset, let v = try await asset.loadTracks(withMediaType: .video).first {
            let r = try AVAssetReader(asset: asset); if !whole { r.timeRange = span }
            let o = AVAssetReaderTrackOutput(track: v, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: deep ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange, kCVPixelBufferMetalCompatibilityKey as String: true])
            o.alwaysCopiesSampleData = false; r.add(o); frames = o; readers.append(r)
        }

        // Sound: copied untouched when nothing changes it, otherwise mixed.
        var audio: [(AVAssetReaderOutput, AVAssetWriterInput)] = []
        if x.audio, !overlayOnly {
            let music = p.sound.path.isEmpty ? nil : AVURLAsset(url: URL(fileURLWithPath: p.sound.path)), tune = try? await music?.loadTracks(withMediaType: .audio).first
            if music != nil, tune == nil { warnings.append("The soundtrack couldn't be opened, so it was left out.") }
            let own = (try? await line.asset?.loadTracks(withMediaType: .audio)) ?? []
            if tune == nil, p.sound.clipVolume == 1, let asset = line.asset, !own.isEmpty {
                let r = try AVAssetReader(asset: asset); if !whole { r.timeRange = span }
                for track in own {
                    let hint = try await track.load(.formatDescriptions).first, i = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: hint), o = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
                    guard writer.canAdd(i), r.canAdd(o) else { warnings.append("One sound track couldn't be copied."); continue }
                    writer.add(i); r.add(o); audio.append((o, i))
                }
                if !audio.isEmpty { readers.append(r) }
            } else if tune != nil || !own.isEmpty {
                let mix = AVMutableComposition(), plan = AVMutableAudioMix(); var parts: [AVMutableAudioMixInputParameters] = []
                func add(_ t: AVAssetTrack, _ vol: Double, loop: Bool, from: CMTime) async {
                    guard let k = mix.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid), let len = try? await t.load(.timeRange), len.duration > .zero else { return }
                    var at = CMTime.zero; let total = span.duration
                    repeat { let left = total - at; try? k.insertTimeRange(CMTimeRange(start: len.start + from, duration: min(len.duration - from, left)), of: t, at: at); at = at + min(len.duration - from, left) } while loop && at < total
                    let q = AVMutableAudioMixInputParameters(track: k); q.setVolume(Float(vol), at: .zero)
                    if loop, total.seconds > 3 { q.setVolumeRamp(fromStartVolume: Float(vol), toEndVolume: 0, timeRange: CMTimeRange(start: total - CMTime(seconds: 2, preferredTimescale: 600), duration: CMTime(seconds: 2, preferredTimescale: 600))) }
                    parts.append(q)
                }
                if p.sound.clipVolume > 0, let t = own.first { await add(t, p.sound.clipVolume, loop: false, from: a) }
                if let tune { await add(tune, p.sound.volume, loop: p.sound.loop, from: .zero) }
                plan.inputParameters = parts
                let made = try await mix.loadTracks(withMediaType: .audio)
                if !made.isEmpty {
                    let r = try AVAssetReader(asset: mix), o = AVAssetReaderAudioMixOutput(audioTracks: made, audioSettings: nil); o.audioMix = plan
                    let i = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 192_000])
                    r.add(o); writer.add(i); readers.append(r); audio.append((o, i))
                }
            }
        }
        for (_, i) in audio { i.expectsMediaDataInRealTime = false }
        let mixed = audio.contains { $0.0 is AVAssetReaderAudioMixOutput }

        // Timecode, for lining up with other footage in an editor
        var code: AVAssetWriterInput?
        if x.timecode {
            if writer.outputFileType == .mov { let i = AVAssetWriterInput(mediaType: .timecode, outputSettings: nil); if writer.canAdd(i) { writer.add(i); videoIn.addTrackAssociation(withTrackOf: i, type: AVAssetTrack.AssociationType.timecode.rawValue); code = i } }
            else { warnings.append("Timecode needs a .mov file, so it was left out.") }
        }

        guard writer.startWriting() else { throw ExportError.failed(writer.error?.localizedDescription ?? "couldn't create the file") }
        for r in readers where !r.startReading() { writer.cancelWriting(); throw ExportError.failed(r.error?.localizedDescription ?? "couldn't read the clip") }
        writer.startSession(atSourceTime: whole ? .zero : a)
        if let code, let s = Self.timecode(at: whole ? .zero : a, duration: span.duration, start: loaded.timeline.date.map { $0.addingTimeInterval(range.lowerBound) }, fps: fps, zone: p.zone) { code.append(s); code.markAsFinished() }

        let problem = Problem(), counter = Counter(), length = range.upperBound - range.lowerBound
        let resample = p.fps > 0 && abs(p.fps - line.fps) > 0.01 || frames == nil, scale: Int32 = fps.rounded() == fps ? 600 * Int32(fps) : Int32((fps * 1001).rounded()), tick = fps.rounded() == fps ? 600 : Int64(1001)
        let base = whole ? CMTime.zero : a
        var pending: (Double, CVPixelBuffer)?, current: CVPixelBuffer?, index = Int64(0)
        let total = Int64(max(1, (length * fps).rounded()))

        await withTaskGroup(of: Void.self) { group in
            nonisolated(unsafe) let frames = frames, adaptor = adaptor
            group.addTask {
                await pump(videoIn, label: "video") {
                    guard problem.text == nil, !cancel.isCancelled else { return false }
                    var source: CVPixelBuffer?, stamp: CMTime
                    if resample {
                        guard index < total else { return false }
                        stamp = base + CMTime(value: index * tick, timescale: scale); index += 1
                        if let frames {     // newest source frame that has started by now
                            while true {
                                if pending == nil { while let s = frames.copyNextSampleBuffer() { if let b = CMSampleBufferGetImageBuffer(s) { pending = (CMSampleBufferGetPresentationTimeStamp(s).seconds, b); break } } }
                                guard let q = pending, q.0 <= stamp.seconds + 0.0005 || current == nil else { break }
                                current = q.1; pending = nil
                            }
                            source = current
                        }
                    } else {
                        guard let s = frames!.copyNextSampleBuffer() else { return false }
                        guard let b = CMSampleBufferGetImageBuffer(s) else { return true }
                        source = b; stamp = CMSampleBufferGetPresentationTimeStamp(s)
                    }
                    var made: CVPixelBuffer?
                    guard let pool = adaptor.pixelBufferPool, CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let target = made else { problem.set("out of video memory"); return false }
                    painter.paint(source, onto: target, at: stamp.seconds)
                    guard adaptor.append(target, withPresentationTime: stamp) else { problem.set(writer.error?.localizedDescription ?? "couldn't write a frame"); return false }
                    if counter.add() % 15 == 0, length > 0 { progress(min(0.02 + 0.98 * (stamp.seconds - range.lowerBound) / length, 1)) }
                    return true
                }
            }
            for (n, (o, i)) in audio.enumerated() {
                nonisolated(unsafe) let o = o
                group.addTask {
                    await pump(i, label: "audio\(n)") {
                        guard problem.text == nil, !cancel.isCancelled, var s = o.copyNextSampleBuffer() else { return false }
                        if mixed, !whole, let m = Self.moved(s, by: a) { s = m }
                        guard i.append(s) else { problem.set(writer.error?.localizedDescription ?? "couldn't write sound"); return false }
                        return true
                    }
                }
            }
        }
        for r in readers where problem.text == nil && !cancel.isCancelled && r.status == .failed { problem.set(r.error?.localizedDescription ?? "the clip couldn't be read to the end") }
        if cancel.isCancelled || problem.text != nil { readers.forEach { $0.cancelReading() }; writer.cancelWriting(); throw cancel.isCancelled ? ExportError.cancelled : ExportError.failed(problem.text!) }
        await writer.finishWriting()
        guard writer.status == .completed else { throw ExportError.failed(writer.error?.localizedDescription ?? "couldn't finish the file") }
        return try finish(counter.value)
    }

    /// One finished picture, exactly as the export would show it.
    public static func still(_ loaded: LoadedProject, _ p: Project, at t: Double, maps: MapStore? = nil, transparent: Bool = false) async throws -> CGImage {
        let size = loaded.size(p), env = loaded.environment(p, map: maps, media: MediaStore()), show = !transparent && p.export.background == .video && !loaded.timeline.isBlank
        var buffer: CVPixelBuffer?
        if show, let asset = loaded.timeline.asset, let v = try await asset.loadTracks(withMediaType: .video).first {
            let r = try AVAssetReader(asset: asset), o = AVAssetReaderTrackOutput(track: v, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange])
            r.timeRange = CMTimeRange(start: CMTime(seconds: max(0, t - 0.5), preferredTimescale: 90_000), end: CMTime(seconds: t + 1 / loaded.timeline.fps, preferredTimescale: 90_000)); r.add(o); r.startReading()
            while let s = o.copyNextSampleBuffer() { if CMSampleBufferGetPresentationTimeStamp(s).seconds > t + 0.001, buffer != nil { break }; if let b = CMSampleBufferGetImageBuffer(s) { buffer = b } }
        }
        var q = p; if transparent { q.export.format = .png }
        return Painter(q, env, size: size, line: show ? loaded.timeline : nil).picture(buffer, at: t)
    }
    /// One picture of a project's gauges on its background, without a clip.
    public static func still(_ p: Project, _ e: GaugeEnvironment, size: CGSize, at t: Double) -> CGImage { Painter(p, e, size: size, line: nil).picture(nil, at: t) }
    public static func png(_ i: CGImage, to u: URL) throws {
        guard let d = CGImageDestinationCreateWithURL(u as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw ExportError.failed("couldn't create \(u.lastPathComponent)") }
        CGImageDestinationAddImage(d, i, nil); guard CGImageDestinationFinalize(d) else { throw ExportError.failed("couldn't save \(u.lastPathComponent)") }
    }

    private static func moved(_ s: CMSampleBuffer, by t: CMTime) -> CMSampleBuffer? {
        var i = CMSampleTimingInfo(duration: .invalid, presentationTimeStamp: CMSampleBufferGetPresentationTimeStamp(s) + t, decodeTimeStamp: .invalid), out: CMSampleBuffer?
        CMSampleBufferGetSampleTimingInfo(s, at: 0, timingInfoOut: &i); i.presentationTimeStamp = CMSampleBufferGetPresentationTimeStamp(s) + t; i.decodeTimeStamp = .invalid
        CMSampleBufferCreateCopyWithNewTiming(allocator: nil, sampleBuffer: s, sampleTimingEntryCount: 1, sampleTimingArray: &i, sampleBufferOut: &out); return out
    }
    static func timecode(at: CMTime, duration: CMTime, start: Date?, fps: Double, zone: TimeZone) -> CMSampleBuffer? {
        let k = UInt32(max(1, fps.rounded())), drop = abs(fps - Double(k)) > 0.001 && k % 30 == 0; var f: CMTimeCodeFormatDescription?
        let frame = fps.rounded() == fps ? CMTime(value: 1, timescale: Int32(fps)) : CMTime(value: 1001, timescale: Int32((fps * 1001).rounded()))
        CMTimeCodeFormatDescriptionCreate(allocator: nil, timeCodeFormatType: kCMTimeCodeFormatType_TimeCode32, frameDuration: frame, frameQuanta: k, flags: kCMTimeCodeFlag_24HourMax | (drop ? kCMTimeCodeFlag_DropFrame : 0), extensions: nil, formatDescriptionOut: &f)
        var c = Calendar(identifier: .gregorian); c.timeZone = zone
        let day = start.map { $0.timeIntervalSince(c.startOfDay(for: $0)) } ?? at.seconds
        var n = Int32((day * fps).rounded()).bigEndian, b: CMBlockBuffer?, s: CMSampleBuffer?, size = 4
        CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: 4, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: 4, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &b)
        guard let f, let b else { return nil }
        CMBlockBufferReplaceDataBytes(with: &n, blockBuffer: b, offsetIntoDestination: 0, dataLength: 4)
        var i = CMSampleTimingInfo(duration: duration, presentationTimeStamp: at, decodeTimeStamp: .invalid)
        CMSampleBufferCreateReady(allocator: nil, dataBuffer: b, formatDescription: f, sampleCount: 1, sampleTimingEntryCount: 1, sampleTimingArray: &i, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &s)
        return s
    }

    /// Feeds a writer input until `step` returns false.
    private static func pump(_ input: AVAssetWriterInput, label: String, step: @escaping () -> Bool) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            var finished = false
            nonisolated(unsafe) let input = input
            input.requestMediaDataWhenReady(on: DispatchQueue(label: "camhud.\(label)", qos: .userInitiated)) {
                while !finished, input.isReadyForMoreMediaData { if !autoreleasepool(invoking: step) { finished = true; input.markAsFinished(); done.resume() } }
            }
        }
    }
}

private final class Problem: @unchecked Sendable {
    private let lock = NSLock(); private var t: String?
    var text: String? { lock.withLock { t } }
    func set(_ s: String) { lock.withLock { if t == nil { t = s } } }
}
private final class Counter: @unchecked Sendable { private(set) var value = 0; func add() -> Int { value += 1; return value } }

/// Combines the picture, shading and gauges on the GPU.
public final class Painter: @unchecked Sendable {
    let p: Project, e: GaugeEnvironment, size: CGSize, line: Timeline?
    private let context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(), .cacheIntermediates: false])    // no colour management, so the original passes through unchanged
    private var last: (time: Double, image: CIImage?)?
    private let place: CGAffineTransform, warp: CIWarpKernel?
    private let raw: [CIImageOption: Any] = [.colorSpace: NSNull()]

    init(_ p: Project, _ e: GaugeEnvironment, size: CGSize, line: Timeline?) {
        self.p = p; self.e = e; self.size = size; self.line = line
        if let l = line {
            // Turn upright, then fit or fill the frame.
            let b = CGRect(origin: .zero, size: l.natural).applying(l.transform)
            let up = l.transform.isIdentity ? CGAffineTransform.identity : CGAffineTransform(1, 0, 0, -1, 0, l.natural.height).concatenating(l.transform).concatenating(CGAffineTransform(1, 0, 0, -1, -b.minX, b.maxY))
            let kx = size.width / l.size.width, ky = size.height / l.size.height, k = p.fill ? max(kx, ky) : min(kx, ky)
            place = l.size == size ? up : up.concatenating(CGAffineTransform(k, 0, 0, k, (size.width - l.size.width * k) / 2, (size.height - l.size.height * k) / 2))
        } else { place = .identity }
        warp = p.panorama.enabled ? Self.kernel : nil
    }

    /// Finds, for each point of a 360 picture, where it falls on a flat screen in front of the viewer.
    static let kernel: CIWarpKernel? = CIWarpKernel(source: """
    kernel vec2 camhudSphere(vec2 full, vec2 board, float yaw, float pitch, float reach) {
        vec2 d = destCoord();
        float lon = (d.x / full.x - 0.5) * 6.28318530718 - yaw, lat = (d.y / full.y - 0.5) * 3.14159265359;
        vec3 v = vec3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon));
        float y = v.y * cos(pitch) - v.z * sin(pitch), z = v.y * sin(pitch) + v.z * cos(pitch);
        vec2 q = vec2(v.x, y) / max(z, 0.0001) / reach * 0.5 * board.x + board * 0.5;
        return z > 0.05 ? q : vec2(-99999.0, -99999.0);
    }
    """)

    /// Gauges and shading alone. Drawn again only when the gauge clock has moved on.
    private func overlay(at time: Double) -> CIImage? {
        let step = Double(max(p.export.gaugeStep, 1)) / e.fps, t = p.export.gaugeStep > 1 ? floor((time - e.range.lowerBound) / step + 1e-6) * step + e.range.lowerBound : time
        if let last, abs(last.time - t) < 1e-9 { return last.image }
        let flat = p.panorama.enabled ? CGSize(width: 1920, height: 1080) : size
        var made = [(CGImage, CGRect)?](repeating: nil, count: p.gauges.count)
        made.withUnsafeMutableBufferPointer { b in nonisolated(unsafe) let out = b; DispatchQueue.concurrentPerform(iterations: p.gauges.count) { i in autoreleasepool { out[i] = GaugeRenderer.image(p.gauges[i], e, at: t, canvas: flat).map { ($0.image, $0.rect) } } } }
        var all: CIImage? = nil
        if let d = Self.shade(p.drawers, flat) { all = d }
        for case let (i, r)? in made { let c = CIImage(cgImage: i, options: raw).transformed(by: CGAffineTransform(translationX: r.minX, y: flat.height - r.maxY)); all = all.map { c.composited(over: $0) } ?? c }
        if let warp, let a = all {
            let flatRect = CGRect(origin: .zero, size: flat), half = tan(min(max(p.panorama.width, 20), 140) * .pi / 360)
            all = warp.apply(extent: CGRect(origin: .zero, size: size), roiCallback: { _, _ in flatRect }, image: a.cropped(to: flatRect),
                             arguments: [CIVector(x: size.width, y: size.height), CIVector(x: flat.width, y: flat.height), p.panorama.yaw * .pi / 180, p.panorama.pitch * .pi / 180, half])
        }
        last = (t, all); return all
    }
    public static func shade(_ d: Drawers, _ s: CGSize) -> CIImage? {
        let sides = [(d.top, 0), (d.bottom, 1), (d.left, 2), (d.right, 3)].filter { $0.0 > 0 }; guard !sides.isEmpty else { return nil }
        var out: CIImage?
        for (v, side) in sides {
            let r = [CGRect(x: 0, y: s.height * (1 - v), width: s.width, height: s.height * v), CGRect(x: 0, y: 0, width: s.width, height: s.height * v), CGRect(x: 0, y: 0, width: s.width * v, height: s.height), CGRect(x: s.width * (1 - v), y: 0, width: s.width * v, height: s.height)][side]
            // Made with Core Graphics so soft edges and flat ones share one path.
            let w = side > 1 ? 256 : 1, h = side > 1 ? 1 : 256; guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { continue }
            if d.soft, let g = CGGradient(colorsSpace: nil, colors: [d.color.cg, d.color.opacity(0).cg] as CFArray, locations: nil) {
                let W = CGFloat(w), H = CGFloat(h), ends = [(CGPoint(x: 0, y: H), CGPoint.zero), (CGPoint.zero, CGPoint(x: 0, y: H)), (CGPoint.zero, CGPoint(x: W, y: 0)), (CGPoint(x: W, y: 0), CGPoint.zero)][side]; c.drawLinearGradient(g, start: ends.0, end: ends.1, options: [])
            } else { c.setFillColor(d.color.cg); c.fill(CGRect(x: 0, y: 0, width: w, height: h)) }
            let i = CIImage(cgImage: c.makeImage()!, options: [.colorSpace: NSNull()]).clampedToExtent().transformed(by: CGAffineTransform(scaleX: r.width / Double(w), y: r.height / Double(h)).concatenating(CGAffineTransform(translationX: r.minX, y: r.minY))).cropped(to: r)
            out = out.map { i.composited(over: $0) } ?? i
        }
        return out
    }

    public static func graded(_ i: CIImage, _ g: Grade) -> CIImage {
        guard !g.isNeutral else { return i }
        var o = i
        if g.exposure != 0 { o = o.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: g.exposure]) }
        if g.highlights != 0 || g.shadows != 0 { o = o.applyingFilter("CIHighlightShadowAdjust", parameters: ["inputHighlightAmount": 1 + min(g.highlights, 0), "inputShadowAmount": g.shadows]) }
        if g.contrast != 1 || g.saturation != 1 { o = o.applyingFilter("CIColorControls", parameters: [kCIInputContrastKey: g.contrast, kCIInputSaturationKey: g.saturation]) }
        if g.warmth != 0 { o = o.applyingFilter("CITemperatureAndTint", parameters: ["inputNeutral": CIVector(x: 6500 + g.warmth * 2500, y: 0), "inputTargetNeutral": CIVector(x: 6500, y: 0)]) }
        return o.cropped(to: i.extent)
    }

    private func scene(_ source: CVPixelBuffer?, at t: Double) -> CIImage {
        let full = CGRect(origin: .zero, size: size)
        let back: CIImage
        if p.export.format.isTransparent { back = CIImage(color: .clear).cropped(to: full) }
        else {
            let k: CIColor = source != nil || p.export.background == .black || p.export.background == .video ? CIColor(red: 0, green: 0, blue: 0) : p.export.background == .green ? CIColor(red: 0, green: 1, blue: 0) : CIColor(red: 0, green: 0, blue: 1)
            back = CIImage(color: k).cropped(to: full)
        }
        var pic = back
        if let source { let v = Self.graded(CIImage(cvPixelBuffer: source, options: raw), p.grade).transformed(by: place); pic = v.extent.contains(full) ? v : v.composited(over: back) }
        return overlay(at: t).map { $0.composited(over: pic) } ?? pic
    }
    func paint(_ source: CVPixelBuffer?, onto target: CVPixelBuffer, at t: Double) {
        if let source { CVBufferPropagateAttachments(source, target) } else if p.export.format.isTransparent { CVBufferSetAttachment(target, kCVImageBufferAlphaChannelModeKey, kCVImageBufferAlphaChannelMode_PremultipliedAlpha, .shouldPropagate) }
        context.render(scene(source, at: t), to: target, bounds: CGRect(origin: .zero, size: size), colorSpace: nil)
    }
    func picture(_ source: CVPixelBuffer?, at t: Double) -> CGImage {
        context.createCGImage(scene(source, at: t), from: CGRect(origin: .zero, size: size), format: .BGRA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
    }
}
