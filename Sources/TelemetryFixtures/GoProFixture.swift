import AVFoundation
import CoreText

/// Makes GoPro-style clips whose true speed is known at every moment.
/// The writer is separate from the reader, so tests compare against the source formula.
public enum GoProFixture {
    public enum GPS: Sendable { case gps5, gps9, both, none }

    public struct Options: Sendable {
        public var seconds = 10.0
        public var width = 1280, height = 720
        public var fps = 30_000.0 / 1001
        public var gps = GPS.gps9
        /// No satellite fix before this time.
        public var fixAt = 0.0
        /// Clockwise rotation flag, as written when the camera is mounted upside down.
        public var rotation = 0
        public var hevc = true
        public init() {}
    }

    /// True speed in m/s.
    public static func speed(_ t: Double) -> Double { 11 + 9 * sin(2 * .pi * t / 13) }
    public static func latitude(_ t: Double) -> Double { -33.86 + t * 1e-5 }
    public static let startUTC = 1_780_000_000.25      // seconds since 1970 at the first frame

    static let payloadSeconds = 1.001

    public static func make(_ url: URL, _ o: Options = Options()) async throws {
        try? FileManager.default.removeItem(at: url)
        try await video(url, o)
        try addTrack(url, payloads(o))
    }

    // MARK: Data blocks

    static func payloads(_ o: Options) -> [Data] {
        (0..<Int((o.seconds / payloadSeconds).rounded(.up))).map { payload(Double($0) * payloadSeconds, index: $0, o) }
    }

    static func item(_ key: String, _ type: Character, _ size: Int, _ count: Int, _ body: Data) -> Data {
        var d = Data(key.utf8); d.append(type == "0" ? 0 : type.asciiValue!); d.append(UInt8(size))
        d.append(be(UInt16(count))); d.append(body)
        while d.count % 4 != 0 { d.append(0) }
        return d
    }
    static func nest(_ key: String, _ body: Data) -> Data { item(key, "0", 1, body.count, body) }
    static func text(_ key: String, _ s: String) -> Data { let b = Data(s.unicodeScalars.map { UInt8($0.value) }); return item(key, "c", 1, b.count, b) }
    static func be<T: FixedWidthInteger>(_ v: T) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
    static func ints(_ v: [Double]) -> Data { v.reduce(into: Data()) { $0 += be(Int32($1.rounded())) } }

    static func payload(_ t0: Double, index: Int, _ o: Options) -> Data {
        var dev = item("DVID", "L", 4, 1, be(UInt32(1))) + text("DVNM", "Test Camera")
        func times(_ n: Int) -> [Double] { (0..<n).map { t0 + payloadSeconds * Double($0) / Double(n) } }
        let fixed = t0 >= o.fixAt

        // Motion: stored y, -x, z like HERO6 and later, with counts that vary per block as on real cameras.
        let ta = times([199, 202, 201, 198][index % 4])
        var body = Data()
        for t in ta { for v in [2.0, -sin(t), 9.81] { body += be(Int16((v * 400).rounded())) } }
        dev += nest("STRM", item("TSMP", "L", 4, 1, be(UInt32(200 * (index + 1)))) + text("STNM", "Accelerometer") + text("ORIN", "YxZ")
                    + text("SIUN", "m/s\u{B2}") + item("SCAL", "s", 2, 1, be(Int16(400))) + item("ACCL", "s", 6, ta.count, body))

        if o.gps == .gps5 || o.gps == .both {
            let ts = times(18), f = DateFormatter()
            f.dateFormat = "yyMMddHHmmss.SSS"; f.timeZone = TimeZone(identifier: "UTC"); f.locale = Locale(identifier: "en_US_POSIX")
            let utc = f.string(from: Date(timeIntervalSince1970: startUTC + t0))
            var d = Data()
            for t in ts { d += ints([latitude(t) * 1e7, 151.2e7, 25_000, speed(t) * 1000, speed(t) * 100]) }
            dev += nest("STRM", text("STNM", "GPS (Lat., Long., Alt., 2D speed, 3D speed)") + item("GPSF", "L", 4, 1, be(UInt32(fixed ? 3 : 0)))
                        + item("GPSU", "U", 16, 1, Data(utc.utf8)) + item("GPSP", "S", 2, 1, be(UInt16(fixed ? 180 : 9999)))
                        + item("SCAL", "l", 4, 5, ints([1e7, 1e7, 1000, 1000, 100])) + item("GPS5", "l", 20, ts.count, d))
        }
        if o.gps == .gps9 || o.gps == .both {
            let ts = times(10); var d = Data()
            for t in ts {
                let utc = startUTC + t - 946_684_800, day = floor(utc / 86400)
                d += ints([latitude(t) * 1e7, 151.2e7, 25_000, speed(t) * 1000, speed(t) * 100, day, (utc - day * 86400) * 1000])
                d += be(UInt16(fixed ? 180 : 9999)); d += be(UInt16(fixed ? 3 : 0))
            }
            dev += nest("STRM", text("STNM", "GPS (Lat., Long., Alt., 2D, 3D, days, secs, DOP, fix)") + text("TYPE", "lllllllSS")
                        + item("SCAL", "l", 4, 9, ints([1e7, 1e7, 1000, 1000, 100, 1, 1000, 100, 1])) + item("GPS9", "?", 32, ts.count, d))
        }
        return nest("DEVC", dev)
    }

    // MARK: Adding the data track

    static func box(_ type: String, _ body: Data) -> Data { be(UInt32(body.count + 8)) + Data(type.utf8) + body }

    static func addTrack(_ url: URL, _ payloads: [Data], format: String = "gpmd") throws {
        let file = try Data(contentsOf: url)
        var p = 0, moov: Range<Int>?
        func u32(_ i: Int) -> Int { file[i..<i + 4].reduce(0) { $0 << 8 | Int($1) } }
        while p + 8 <= file.count {
            var n = u32(p); if n == 1 { n = u32(p + 8) << 32 | u32(p + 12) }
            if file[p + 4..<p + 8] == Data("moov".utf8) { moov = p..<p + n }
            p += n
        }
        guard let moov, moov.upperBound == file.count else { throw CocoaError(.fileReadCorruptFile) }   // index must come last

        var out = file[..<moov.lowerBound]
        var offsets = Data()
        let mdat = payloads.reduce(Data(), +)
        var at = out.count + 8
        for d in payloads { offsets += be(UInt32(at)); at += d.count }
        out += box("mdat", mdat)

        let n = payloads.count, ticks = UInt32(n * 1001), zero4 = Data(count: 4)
        let one = Data([0, 1, 0, 0]), matrix = one + Data(count: 12) + one + Data(count: 12) + Data([0x40, 0, 0, 0])
        let tkhd = box("tkhd", Data([0, 0, 0, 1]) + Data(count: 8) + be(UInt32(99)) + zero4 + be(ticks) + Data(count: 16) + matrix + Data(count: 8))
        let mdhd = box("mdhd", Data(count: 12) + be(UInt32(1000)) + be(ticks) + Data([0x55, 0xC4, 0, 0]))
        let hdlr = box("hdlr", Data(count: 8) + Data("meta".utf8) + Data(count: 12) + Data("GoPro MET\0".utf8))
        let stbl = box("stbl", box("stsd", zero4 + be(UInt32(1)) + box(format, Data([0, 0, 0, 0, 0, 0, 0, 1]) + zero4))
            + box("stts", zero4 + be(UInt32(1)) + be(UInt32(n)) + be(UInt32(1001)))
            + box("stsc", zero4 + be(UInt32(1)) + be(UInt32(1)) + be(UInt32(1)) + be(UInt32(1)))
            + box("stsz", zero4 + zero4 + be(UInt32(n)) + payloads.reduce(Data()) { $0 + be(UInt32($1.count)) })
            + box("stco", zero4 + be(UInt32(n)) + offsets))
        let dinf = box("dinf", box("dref", zero4 + be(UInt32(1)) + box("url ", Data([0, 0, 0, 1]))))
        let trak = box("trak", tkhd + box("mdia", mdhd + hdlr + box("minf", box("nmhd", zero4) + dinf + stbl)))
        out += box("moov", file[(moov.lowerBound + 8)..<moov.upperBound] + trak)
        try Data(out).write(to: url)
    }

    // MARK: Picture and sound

    static func video(_ url: URL, _ o: Options) async throws {
        let w = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let v = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: o.hevc ? AVVideoCodecType.hevc : .h264, AVVideoWidthKey: o.width, AVVideoHeightKey: o.height,
            AVVideoColorPropertiesKey: [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
                                        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]])
        if o.rotation == 180 { v.transform = CGAffineTransform(-1, 0, 0, -1, Double(o.width), Double(o.height)) }
        let px = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: v, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: o.width, kCVPixelBufferHeightKey as String: o.height])
        let a = AVAssetWriterInput(mediaType: .audio, outputSettings: [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96000])
        w.add(v); w.add(a)
        guard w.startWriting() else { throw w.error ?? CocoaError(.fileWriteUnknown) }
        w.startSession(atSourceTime: .zero)

        let total = Int((o.seconds * o.fps).rounded())
        var asbd = AudioStreamBasicDescription(mSampleRate: 48000, mFormatID: kAudioFormatLinearPCM, mFormatFlags: kAudioFormatFlagIsSignedInteger | kAudioFormatFlagIsPacked,
                                               mBytesPerPacket: 2, mFramesPerPacket: 1, mBytesPerFrame: 2, mChannelsPerFrame: 1, mBitsPerChannel: 16, mReserved: 0)
        var fmt: CMAudioFormatDescription?
        CMAudioFormatDescriptionCreate(allocator: nil, asbd: &asbd, layoutSize: 0, layout: nil, magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &fmt)
        // Sound and picture are fed side by side. Taking turns can leave each waiting for the other for ever.
        nonisolated(unsafe) let (writer, video, audio, pixels, format) = (w, v, a, px, fmt!)
        @Sendable func ready(_ i: AVAssetWriterInput) async throws {
            while !i.isReadyForMoreMediaData { guard writer.status == .writing else { throw writer.error ?? CocoaError(.fileWriteUnknown) }; try await Task.sleep(nanoseconds: 500_000) }
        }
        async let heard: Void = {
            var sound = 0
            while Double(sound) / 48000 < o.seconds {
                try await ready(audio)
                let pcm = (0..<4800).map { Int16(3000 * sin(Double(sound + $0) * 2 * .pi * 440 / 48000)) }
                var block: CMBlockBuffer?, s: CMSampleBuffer?
                CMBlockBufferCreateWithMemoryBlock(allocator: nil, memoryBlock: nil, blockLength: 9600, blockAllocator: nil, customBlockSource: nil, offsetToData: 0, dataLength: 9600, flags: 0, blockBufferOut: &block)
                pcm.withUnsafeBytes { _ = CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: 9600) }
                CMAudioSampleBufferCreateReadyWithPacketDescriptions(allocator: nil, dataBuffer: block!, formatDescription: format, sampleCount: 4800, presentationTimeStamp: CMTime(value: Int64(sound), timescale: 48000), packetDescriptions: nil, sampleBufferOut: &s)
                audio.append(s!); sound += 4800
            }
            audio.markAsFinished()
        }()
        async let seen: Void = {
            for f in 0..<total {
                try await ready(video)
                var b: CVPixelBuffer?
                CVPixelBufferPoolCreatePixelBuffer(nil, pixels.pixelBufferPool!, &b)
                CVPixelBufferLockBaseAddress(b!, [])
                draw(Double(f) / o.fps, o, CGContext(data: CVPixelBufferGetBaseAddress(b!), width: o.width, height: o.height, bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(b!),
                                     space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!)
                CVPixelBufferUnlockBaseAddress(b!, [])
                pixels.append(b!, withPresentationTime: CMTime(value: Int64(f) * 1001, timescale: 30000))
            }
            video.markAsFinished()
        }()
        _ = try await (heard, seen)
        await w.finishWriting()
        if w.status != .completed { throw w.error ?? CocoaError(.fileWriteUnknown) }
    }

    /// The picture itself shows the true speed, so sync can be judged by eye.
    static func draw(_ t: Double, _ o: Options, _ c: CGContext) {
        let w = Double(o.width), h = Double(o.height)
        if o.rotation == 180 { c.translateBy(x: w, y: h); c.rotate(by: .pi) }
        c.setFillColor(CGColor(srgbRed: 0.25, green: 0.45, blue: 0.60, alpha: 1)); c.fill(CGRect(x: 0, y: h * 0.4, width: w, height: h * 0.6))
        c.setFillColor(CGColor(srgbRed: 0.35, green: 0.38, blue: 0.30, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h * 0.4))
        c.setFillColor(CGColor(srgbRed: 0.9, green: 0.9, blue: 0.85, alpha: 1))
        for i in 0..<8 { let x = (Double(i) / 8 - t * 0.15).truncatingRemainder(dividingBy: 1); c.fill(CGRect(x: (x < 0 ? x + 1 : x) * w, y: h * 0.18, width: w * 0.05, height: h * 0.015)) }
        let s = String(format: "%.2f s   true %.1f km/h", t, speed(t) * 3.6)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Menlo-Bold" as CFString, h * 0.06, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)]))
        c.textMatrix = .identity; c.textPosition = CGPoint(x: w * 0.3, y: h * 0.7); CTLineDraw(line, c)
    }
}
