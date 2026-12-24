#if os(macOS)
import Foundation
import Testing
@testable import NisabCore

@Suite struct CostBucketTimeZoneTests {
    private let utc = TimeZone(identifier: "UTC")!

    @Test func resolvesNamedZone() {
        #expect(CostBucketTimeZone.resolve("Asia/Tokyo").identifier == "Asia/Tokyo")
    }

    @Test func trimsWhitespace() {
        #expect(CostBucketTimeZone.resolve("  Europe/Istanbul ").identifier == "Europe/Istanbul")
    }

    @Test func invalidEmptyOrMissingFallBack() {
        #expect(CostBucketTimeZone.resolve("Not/AZone", fallback: utc) == utc)
        #expect(CostBucketTimeZone.resolve("", fallback: utc) == utc)
        #expect(CostBucketTimeZone.resolve(nil, fallback: utc) == utc)
    }
}
#endif
