import Compression
import Foundation

/// Reads files from a ZIP archive. Supports stored and deflated entries, which is what profile archives use.
enum ZipReader {
    enum ZipError: Error, Equatable { case invalid, unsupported, tooLarge }

    static func isZip(_ data: Data) -> Bool { data.starts(with: [0x50, 0x4B, 3, 4]) || data.starts(with: [0x50, 0x4B, 5, 6]) }

    /// Returns the entries whose names pass `include`. The total unpacked size may not exceed `limit`.
    static func entries(_ data: Data, limit: Int, include: (String) -> Bool) throws -> [(name: String, data: Data)] {
        let bytes = [UInt8](data)
        func u16(_ i: Int) throws -> Int {
            guard i >= 0, i + 2 <= bytes.count else { throw ZipError.invalid }
            return Int(bytes[i]) | Int(bytes[i + 1]) << 8
        }
        func u32(_ i: Int) throws -> Int { try u16(i) | u16(i + 2) << 16 }
        guard bytes.count >= 22 else { throw ZipError.invalid }
        let lowest = max(0, bytes.count - 22 - 65535)
        guard let end = stride(from: bytes.count - 22, through: lowest, by: -1).first(where: { (try? u32($0)) == 0x0605_4B50 })
        else { throw ZipError.invalid }
        let count = try u16(end + 10)
        var at = try u32(end + 16), total = 0
        var result: [(name: String, data: Data)] = []
        for _ in 0..<count {
            guard try u32(at) == 0x0201_4B50 else { throw ZipError.invalid }
            let flags = try u16(at + 8), method = try u16(at + 10), packed = try u32(at + 20), size = try u32(at + 24)
            let nameLength = try u16(at + 28), header = try u32(at + 42)
            guard at + 46 + nameLength <= bytes.count else { throw ZipError.invalid }
            let name = String(decoding: bytes[(at + 46)..<(at + 46 + nameLength)], as: UTF8.self)
            at += 46 + nameLength + (try u16(at + 30)) + (try u16(at + 32))
            guard include(name) else { continue }
            guard flags & 1 == 0 else { throw ZipError.unsupported }
            total += size
            guard total <= limit else { throw ZipError.tooLarge }
            guard try u32(header) == 0x0403_4B50 else { throw ZipError.invalid }
            let start = header + 30 + (try u16(header + 26)) + (try u16(header + 28))
            guard start <= bytes.count, packed <= bytes.count - start else { throw ZipError.invalid }
            let body = Array(bytes[start..<(start + packed)])
            switch method {
            case 0: guard packed == size else { throw ZipError.invalid }; result.append((name, Data(body)))
            case 8: result.append((name, try inflate(body, size: size)))
            default: throw ZipError.unsupported
            }
        }
        return result
    }

    private static func inflate(_ body: [UInt8], size: Int) throws -> Data {
        guard size > 0 else { return Data() }
        // One spare byte shows when the data is longer than declared.
        var out = [UInt8](repeating: 0, count: size + 1)
        let written = compression_decode_buffer(&out, out.count, body, body.count, nil, COMPRESSION_ZLIB)
        guard written == size else { throw ZipError.invalid }
        return Data(out[..<size])
    }
}
