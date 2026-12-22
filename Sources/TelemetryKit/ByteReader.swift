import Foundation

/// Bounds-checked big-endian reads. Out-of-range reads return nil, so damaged files can't crash the app.
struct ByteReader {
    let bytes: [UInt8]
    init(_ data: Data) { bytes = [UInt8](data) }
    init(_ bytes: [UInt8]) { self.bytes = bytes }
    var count: Int { bytes.count }

    func uint(_ at: Int, _ width: Int) -> UInt64? {
        guard at >= 0, width >= 1, width <= 8, at <= count - width else { return nil }
        var v: UInt64 = 0
        for i in 0..<width { v = v << 8 | UInt64(bytes[at + i]) }
        return v
    }
    func u8(_ at: Int) -> UInt8? { uint(at, 1).map { UInt8($0) } }
    func u16(_ at: Int) -> UInt16? { uint(at, 2).map { UInt16($0) } }
    func u32(_ at: Int) -> UInt32? { uint(at, 4).map { UInt32($0) } }
    func u64(_ at: Int) -> UInt64? { uint(at, 8) }
    func ascii(_ at: Int, _ length: Int) -> String? {
        guard at >= 0, length >= 0, at <= count - length else { return nil }
        return String(bytes[at..<at + length].map { Character(UnicodeScalar($0)) })
    }
}
