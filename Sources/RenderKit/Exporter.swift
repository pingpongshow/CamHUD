import AVFoundation
import CoreImage
import GaugeKit
import TelemetryKit
import VideoToolbox

public struct SpeedOverlay: Sendable {
    public var gauge: ArcGauge
    public var unit: SpeedUnit
    let stream: TelemetryStream
    let channel: Int

    /// Nil when the recording has no GPS speed.
    public init?(recording: Recording, unit: SpeedUnit) {
        guard let s = recording.stream("gps"), let c = s.channelIndex("speed") else { return nil }
        stream = s; channel = c; self.unit = unit
        gauge = ArcGauge(label: unit.label, maximum: ArcGauge.niceMaximum((s.maximum(c) ?? 0) * unit.factor))
    }

    public func value(at time: Double) -> Double? { stream.value(channel, at: time).map { $0 * unit.factor } }
}

public struct ExportResult: Sendable {
    public let frames: Int
    public let seconds: Double
    public let size: CGSize
    public let warnings: [String]
}

public enum ExportError: LocalizedError {
    case noVideo, exists(String), sameFile, failed(String)
    public var errorDescription: String? {
        switch self {
        case .noVideo: "This file has no video."
        case .exists(let p): "\(p) already exists. Choose another name or use --overwrite."
        case .sameFile: "The output can't replace the original clip."
        case .failed(let s): "Export failed: \(s)"
        }
    }
}

public enum Exporter {
    public enum Codec: String, Sendable { case hevc, h264 }

    /// Draws the gauge onto the video. Sound is copied untouched.
    public static func burn(input: URL, output: URL, overlay: SpeedOverlay, codec: Codec = .hevc, overwrite: Bool = false,
                            progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws -> ExportResult {
        guard input.resolvingSymlinksInPath().standardizedFileURL != output.resolvingSymlinksInPath().standardizedFileURL else { throw ExportError.sameFile }
        let fm = FileManager.default
        if fm.fileExists(atPath: output.path), !overwrite { throw ExportError.exists(output.lastPathComponent) }

        let asset = AVURLAsset(url: input, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        guard let video = try await asset.loadTracks(withMediaType: .video).first else { throw ExportError.noVideo }
        let (natural, transform, dataRate, formats, range) = try await video.load(.naturalSize, .preferredTransform, .estimatedDataRate, .formatDescriptions, .timeRange)
        let duration = range.duration.seconds
        var warnings: [String] = []

        // Turn the picture upright so gauges are too.
        let box = CGRect(origin: .zero, size: natural).applying(transform)
        let size = CGSize(width: abs(box.width).rounded(), height: abs(box.height).rounded())
        let upright = CGAffineTransform(1, 0, 0, -1, 0, natural.height).concatenating(transform)
            .concatenating(CGAffineTransform(1, 0, 0, -1, -box.minX, box.maxY))

        let ext = formats.first.flatMap { CMFormatDescriptionGetExtensions($0) as? [CFString: Any] } ?? [:]
        let deep = (ext[kCMFormatDescriptionExtension_BitsPerComponent] as? Int ?? 8) > 8 && codec == .hevc
        let transfer = ext[kCMFormatDescriptionExtension_TransferFunction] as? String
        if transfer == AVVideoTransferFunction_ITU_R_2100_HLG || transfer == AVVideoTransferFunction_SMPTE_ST_2084_PQ {
            warnings.append("This is an HDR clip. Gauge colours may look brighter than intended.")
        }
        let pixel = deep ? kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange : kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange

        // Write beside the destination and move into place only when finished.
        let temp = output.deletingLastPathComponent().appendingPathComponent(".ridegauge-\(UUID().uuidString).\(output.pathExtension)")
        defer { try? fm.removeItem(at: temp) }

        let reader = try AVAssetReader(asset: asset)
        let frames = AVAssetReaderTrackOutput(track: video, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: pixel, kCVPixelBufferMetalCompatibilityKey as String: true])
        frames.alwaysCopiesSampleData = false
        reader.add(frames)

        let writer = try AVAssetWriter(outputURL: temp, fileType: output.pathExtension.lowercased() == "mov" ? .mov : .mp4)
        var settings: [String: Any] = [
            AVVideoCodecKey: codec == .hevc ? AVVideoCodecType.hevc : .h264,
            AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: max(Double(dataRate), size.width * size.height * 2),
                AVVideoProfileLevelKey: codec == .h264 ? AVVideoProfileLevelH264HighAutoLevel
                    : (deep ? kVTProfileLevel_HEVC_Main10_AutoLevel : kVTProfileLevel_HEVC_Main_AutoLevel) as String,
            ] as [String: Any],
        ]
        if let p = ext[kCMFormatDescriptionExtension_ColorPrimaries], let t = transfer, let m = ext[kCMFormatDescriptionExtension_YCbCrMatrix] {
            settings[AVVideoColorPropertiesKey] = [AVVideoColorPrimariesKey: p, AVVideoTransferFunctionKey: t, AVVideoYCbCrMatrixKey: m]
        }
        let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        videoIn.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoIn, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: pixel, kCVPixelBufferWidthKey as String: size.width, kCVPixelBufferHeightKey as String: size.height,
            kCVPixelBufferMetalCompatibilityKey as String: true, kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()])
        writer.add(videoIn)

        var audio: [(AVAssetReaderTrackOutput, AVAssetWriterInput)] = []
        for track in try await asset.loadTracks(withMediaType: .audio) {
            let hint = try await track.load(.formatDescriptions).first
            let i = AVAssetWriterInput(mediaType: .audio, outputSettings: nil, sourceFormatHint: hint)
            let o = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
            guard writer.canAdd(i), reader.canAdd(o) else { warnings.append("One sound track couldn't be copied."); continue }
            writer.add(i); reader.add(o); audio.append((o, i))
        }

        let began = Date()
        guard writer.startWriting() else { throw ExportError.failed(writer.error?.localizedDescription ?? "couldn't create the file") }
        guard reader.startReading() else { writer.cancelWriting(); throw ExportError.failed(reader.error?.localizedDescription ?? "couldn't read the clip") }
        writer.startSession(atSourceTime: .zero)

        let painter = try Painter(overlay: overlay, size: size, upright: transform.isIdentity ? nil : upright)
        let problem = Problem()
        let counter = Counter()

        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                await pump(videoIn, label: "video") {
                    guard problem.text == nil, let s = frames.copyNextSampleBuffer() else { return false }
                    guard let source = CMSampleBufferGetImageBuffer(s) else { return true }
                    let time = CMSampleBufferGetPresentationTimeStamp(s)
                    var made: CVPixelBuffer?
                    guard let pool = adaptor.pixelBufferPool,
                          CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) == kCVReturnSuccess, let target = made else {
                        problem.set("out of video memory"); return false
                    }
                    do { try painter.paint(source, onto: target, time: time.seconds) } catch { problem.set(error.localizedDescription); return false }
                    guard adaptor.append(target, withPresentationTime: time) else { problem.set(writer.error?.localizedDescription ?? "couldn't write a frame"); return false }
                    if counter.add() % 30 == 0, duration > 0 { progress(min(time.seconds / duration, 1)) }
                    return true
                }
            }
            for (n, (o, i)) in audio.enumerated() {
                group.addTask {
                    await pump(i, label: "audio\(n)") {
                        guard problem.text == nil, let s = o.copyNextSampleBuffer() else { return false }
                        guard i.append(s) else { problem.set(writer.error?.localizedDescription ?? "couldn't write sound"); return false }
                        return true
                    }
                }
            }
        }

        if problem.text == nil, reader.status == .failed { problem.set(reader.error?.localizedDescription ?? "the clip couldn't be read to the end") }
        if let p = problem.text { reader.cancelReading(); writer.cancelWriting(); throw ExportError.failed(p) }
        await writer.finishWriting()
        guard writer.status == .completed else { throw ExportError.failed(writer.error?.localizedDescription ?? "couldn't finish the file") }
        if fm.fileExists(atPath: output.path) { _ = try fm.replaceItemAt(output, withItemAt: temp) } else { try fm.moveItem(at: temp, to: output) }
        progress(1)
        return ExportResult(frames: counter.value, seconds: Date().timeIntervalSince(began), size: size, warnings: warnings)
    }

    /// Feeds a writer input until `step` returns false.
    private static func pump(_ input: AVAssetWriterInput, label: String, step: @escaping () -> Bool) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            var finished = false
            nonisolated(unsafe) let input = input       // only used on the queue below
            input.requestMediaDataWhenReady(on: DispatchQueue(label: "ridegauge.\(label)")) {
                while !finished, input.isReadyForMoreMediaData {
                    if !autoreleasepool(invoking: step) { finished = true; input.markAsFinished(); done.resume() }
                }
            }
        }
    }
}

private final class Problem: @unchecked Sendable {
    private let lock = NSLock(); private var t: String?
    var text: String? { lock.withLock { t } }
    func set(_ s: String) { lock.withLock { if t == nil { t = s } } }
}
private final class Counter: @unchecked Sendable {
    private(set) var value = 0          // only touched from the video queue until it finishes
    func add() -> Int { value += 1; return value }
}

/// Combines a video frame with the gauge on the GPU.
final class Painter {
    private let overlay: SpeedOverlay
    private let size: CGSize
    private let upright: CGAffineTransform?
    private let frame: CGRect
    private let pool: CVPixelBufferPool
    private let context: CIContext
    private let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    init(overlay: SpeedOverlay, size: CGSize, upright: CGAffineTransform?) throws {
        self.overlay = overlay; self.size = size; self.upright = upright
        frame = overlay.gauge.frame(in: size)
        // Colour management is off so the original picture passes through unchanged.
        context = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull(), .cacheIntermediates: false])
        var p: CVPixelBufferPool?
        CVPixelBufferPoolCreate(nil, nil, [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey: Int(frame.width), kCVPixelBufferHeightKey: Int(frame.height),
            kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [String: Any](),
        ] as CFDictionary, &p)
        guard let p else { throw ExportError.failed("couldn't prepare the gauge") }
        pool = p
    }

    func paint(_ source: CVPixelBuffer, onto target: CVPixelBuffer, time: Double) throws {
        var made: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made)
        guard let dial = made else { throw ExportError.failed("couldn't prepare the gauge") }
        CVPixelBufferLockBaseAddress(dial, [])
        guard let c = CGContext(data: CVPixelBufferGetBaseAddress(dial), width: Int(frame.width), height: Int(frame.height), bitsPerComponent: 8,
                                bytesPerRow: CVPixelBufferGetBytesPerRow(dial), space: srgb,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else {
            CVPixelBufferUnlockBaseAddress(dial, []); throw ExportError.failed("couldn't draw the gauge")
        }
        c.clear(CGRect(origin: .zero, size: frame.size))
        overlay.gauge.draw(overlay.value(at: time), in: c, diameter: frame.width)
        CVPixelBufferUnlockBaseAddress(dial, [])

        CVBufferPropagateAttachments(source, target)
        let raw: [CIImageOption: Any] = [.colorSpace: NSNull()]
        var picture = CIImage(cvPixelBuffer: source, options: raw)
        if let upright { picture = picture.transformed(by: upright) }
        let combined = CIImage(cvPixelBuffer: dial, options: raw)
            .transformed(by: CGAffineTransform(translationX: frame.minX, y: frame.minY))
            .composited(over: picture)
        context.render(combined, to: target, bounds: CGRect(origin: .zero, size: size), colorSpace: nil)
    }
}
