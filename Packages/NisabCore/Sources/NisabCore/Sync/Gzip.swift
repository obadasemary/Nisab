import Foundation

public enum GzipError: Error, Equatable {
    case invalidHeader
    case truncated
    case checksumMismatch
}

public enum Gzip {
    private static let header: [UInt8] = [0x1f, 0x8b, 0x08, 0x00, 0, 0, 0, 0, 0x00, 0xff]

    public static func compress(_ data: Data) throws -> Data {
        let body = try (data as NSData).compressed(using: .zlib) as Data
        var out = Data(header)
        out.append(body)
        out.append(littleEndian(crc32(data)))
        out.append(littleEndian(UInt32(truncatingIfNeeded: data.count)))
        return out
    }

    public static func decompress(_ data: Data) throws -> Data {
        let bytes = [UInt8](data)
        guard bytes.count >= 10, bytes[0] == 0x1f, bytes[1] == 0x8b, bytes[2] == 0x08 else {
            throw GzipError.invalidHeader
        }
        let flags = bytes[3]
        var index = 10
        if flags & 0x04 != 0 {
            guard index + 2 <= bytes.count else { throw GzipError.truncated }
            index += 2 + Int(bytes[index]) + Int(bytes[index + 1]) << 8
        }
        for flag: UInt8 in [0x08, 0x10] where flags & flag != 0 {
            guard let end = bytes[min(index, bytes.count)...].firstIndex(of: 0) else { throw GzipError.truncated }
            index = end + 1
        }
        if flags & 0x02 != 0 { index += 2 }
        guard index + 8 <= bytes.count else { throw GzipError.truncated }
        let trailer = bytes.count - 8
        let body = Data(bytes[index..<trailer])
        let inflated: Data
        do {
            inflated = try (body as NSData).decompressed(using: .zlib) as Data
        } catch {
            throw GzipError.truncated
        }
        let expectedCRC = readLittleEndian(bytes, at: trailer)
        let expectedSize = readLittleEndian(bytes, at: trailer + 4)
        guard crc32(inflated) == expectedCRC, UInt32(truncatingIfNeeded: inflated.count) == expectedSize else {
            throw GzipError.checksumMismatch
        }
        return inflated
    }

    private static let table: [UInt32] = (0..<256).map { value in
        (0..<8).reduce(UInt32(value)) { crc, _ in crc & 1 == 1 ? 0xedb8_8320 ^ (crc >> 1) : crc >> 1 }
    }

    private static func crc32(_ data: Data) -> UInt32 {
        ~data.reduce(UInt32.max) { crc, byte in table[Int((crc ^ UInt32(byte)) & 0xff)] ^ (crc >> 8) }
    }

    private static func littleEndian(_ value: UInt32) -> Data {
        Data((0..<4).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) })
    }

    private static func readLittleEndian(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(bytes[offset + $1]) << (8 * UInt32($1)) }
    }
}
