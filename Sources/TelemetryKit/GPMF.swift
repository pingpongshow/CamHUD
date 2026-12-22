import Foundation

/// GoPro Metadata Format: nested key/type/size/repeat records, big-endian, padded to 4 bytes.
/// Written from GoPro's published description (github.com/gopro/gpmf-parser).
struct GPMFItem {
    let key: String
    let type: UInt8
    let size: Int       // bytes per sample
    let count: Int      // samples
    let data: ArraySlice<UInt8>
    let children: [GPMFItem]

    var text: String {
        String(data.prefix(size * count).prefix { $0 != 0 }.map { Character(UnicodeScalar($0)) })
    }

    /// Reads records until the data ends. `damaged` is set if a record doesn't fit.
    static func parse(_ d: ArraySlice<UInt8>, depth: Int = 0, damaged: inout Bool) -> [GPMFItem] {
        var out: [GPMFItem] = [], p = d.startIndex
        while d.endIndex - p >= 8 {
            if d[p] == 0 { p += 4; continue }                         // padding
            let key = String(d[p..<p + 4].map { Character(UnicodeScalar($0)) })
            let type = d[p + 4], size = Int(d[p + 5])
            let count = Int(d[p + 6]) << 8 | Int(d[p + 7])
            let length = size * count, padded = (length + 3) & ~3
            p += 8
            guard length <= d.endIndex - p else { damaged = true; break }
            let body = d[p..<p + length]
            let children = type == 0 && depth < 8 ? parse(body, depth: depth + 1, damaged: &damaged) : []
            out.append(GPMFItem(key: key, type: type, size: size, count: count, data: body, children: children))
            p = min(p + padded, d.endIndex)
        }
        return out
    }

    /// Decodes every sample to doubles. `layout` is the TYPE text for complex ('?') samples.
    /// Returns nil for text or unknown types.
    func rows(layout: String? = nil) -> [[Double]]? {
        let fields: [UInt8]
        if type == UInt8(ascii: "?") {
            guard let layout, let f = Self.expand(layout) else { return nil }
            fields = f
        } else {
            guard let w = Self.width(type), size >= w, size % w == 0 else { return nil }
            fields = Array(repeating: type, count: size / w)
        }
        let widths = fields.compactMap(Self.width)
        guard widths.count == fields.count, widths.reduce(0, +) == size, size > 0 else { return nil }

        var out: [[Double]] = []; out.reserveCapacity(count)
        var p = data.startIndex
        for _ in 0..<count {
            var row: [Double] = []; row.reserveCapacity(fields.count)
            for (t, w) in zip(fields, widths) {
                var v: UInt64 = 0
                for i in 0..<w { v = v << 8 | UInt64(data[p + i]) }
                p += w
                row.append(Self.number(v, t))
            }
            out.append(row)
        }
        return out
    }

    private static func width(_ t: UInt8) -> Int? {
        switch t {
        case UInt8(ascii: "b"), UInt8(ascii: "B"): return 1
        case UInt8(ascii: "s"), UInt8(ascii: "S"): return 2
        case UInt8(ascii: "l"), UInt8(ascii: "L"), UInt8(ascii: "f"), UInt8(ascii: "q"): return 4
        case UInt8(ascii: "d"), UInt8(ascii: "j"), UInt8(ascii: "J"), UInt8(ascii: "Q"): return 8
        default: return nil
        }
    }

    private static func number(_ v: UInt64, _ t: UInt8) -> Double {
        switch t {
        case UInt8(ascii: "b"): return Double(Int8(truncatingIfNeeded: v))
        case UInt8(ascii: "s"): return Double(Int16(truncatingIfNeeded: v))
        case UInt8(ascii: "l"): return Double(Int32(truncatingIfNeeded: v))
        case UInt8(ascii: "j"): return Double(Int64(bitPattern: v))
        case UInt8(ascii: "f"): return Double(Float(bitPattern: UInt32(truncatingIfNeeded: v)))
        case UInt8(ascii: "d"): return Double(bitPattern: v)
        case UInt8(ascii: "q"): return Double(Int32(truncatingIfNeeded: v)) / 65536
        case UInt8(ascii: "Q"): return Double(Int64(bitPattern: v)) / 4294967296
        default: return Double(v)
        }
    }

    /// "f[3]L" -> f f f L
    static func expand(_ s: String) -> [UInt8]? {
        var out: [UInt8] = [], u = ArraySlice(Array(s.utf8))
        while let c = u.popFirst() {
            if c == UInt8(ascii: "[") {
                var n = 0
                while let d = u.popFirst(), d != UInt8(ascii: "]") {
                    guard d >= 48, d <= 57, n < 256 else { return nil }
                    n = n * 10 + Int(d - 48)
                }
                guard let last = out.last, n >= 1, n <= 255 else { return nil }
                out.append(contentsOf: repeatElement(last, count: n - 1))
            } else { out.append(c) }
        }
        return out.isEmpty ? nil : out
    }
}
