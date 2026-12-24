import Foundation
import Testing
@testable import NisabCore

@Suite struct GzipTests {
    @Test func roundTrip() throws {
        let line = Data(#"{"provider":"claude","date":"2026-11-16","cost":1.25}"#.utf8)
        var input = Data()
        while input.count < 200_000 { input.append(line) }
        let packed = try Gzip.compress(input)
        #expect(packed.count < input.count)
        #expect(Array(packed.prefix(3)) == [0x1f, 0x8b, 0x08])
        #expect(try Gzip.decompress(packed) == input)
    }

    @Test func decompressesGzipToolOutput() throws {
        let out = try Gzip.decompress(Fixture.data("gzip-cli.json.gz"))
        #expect(out == Data(#"{"hello":"nisab"}"#.utf8))
    }

    @Test func rejectsBadHeader() {
        #expect(throws: GzipError.invalidHeader) { try Gzip.decompress(Data("nope".utf8)) }
    }

    @Test func detectsCorruptChecksum() throws {
        var packed = try Gzip.compress(Data(#"{"hello":"nisab"}"#.utf8))
        packed[packed.count - 8] ^= 0xff
        #expect(throws: GzipError.checksumMismatch) { try Gzip.decompress(packed) }
    }

    @Test func rejectsTruncated() throws {
        let packed = try Gzip.compress(Data(#"{"hello":"nisab"}"#.utf8))
        #expect(throws: GzipError.truncated) { try Gzip.decompress(packed.dropLast(4)) }
    }

    private func gzip(flags: UInt8, optional: [UInt8], payload: Data) throws -> Data {
        let packed = try Gzip.compress(payload)
        var header = Array(packed.prefix(10))
        header[3] = flags
        return Data(header) + Data(optional) + packed.dropFirst(10)
    }

    @Test func skipsFextraField() throws {
        let payload = Data(#"{"extra":true}"#.utf8)
        let extra = [UInt8](repeating: 0x41, count: 300)
        let optional = [UInt8(300 & 0xff), UInt8(300 >> 8)] + extra
        #expect(try Gzip.decompress(gzip(flags: 0x04, optional: optional, payload: payload)) == payload)
    }

    @Test func skipsFcommentField() throws {
        let payload = Data(#"{"comment":true}"#.utf8)
        let optional = Array("a comment".utf8) + [0]
        #expect(try Gzip.decompress(gzip(flags: 0x10, optional: optional, payload: payload)) == payload)
    }

    @Test func skipsFhcrcField() throws {
        let payload = Data(#"{"crc":true}"#.utf8)
        #expect(try Gzip.decompress(gzip(flags: 0x02, optional: [0x12, 0x34], payload: payload)) == payload)
    }

    @Test func skipsEveryOptionalHeaderFieldTogether() throws {
        let payload = Data(#"{"all":true}"#.utf8)
        var optional: [UInt8] = [3, 0, 1, 2, 3]
        optional += Array("name".utf8)
        optional.append(0)
        optional += Array("note".utf8)
        optional.append(0)
        optional += [0xab, 0xcd]
        #expect(try Gzip.decompress(gzip(flags: 0x04 | 0x08 | 0x10 | 0x02, optional: optional, payload: payload)) == payload)
    }
}
