import Foundation
import Testing
@testable import NisabCore

@Suite struct CostFormatterTests {
    private static let now = Date(timeIntervalSince1970: 1_794_859_200)

    @Test func currencyUsesDollarsAndTwoDecimals() {
        #expect(CostFormatter.currency(4116.830297) == "$4,116.83")
        #expect(CostFormatter.currency(0) == "$0.00")
    }

    @Test func tokensAbbreviate() {
        #expect(CostFormatter.tokens(9_591_858_811) == "9.6B")
        #expect(CostFormatter.tokens(499_706_977) == "499.7M")
        #expect(CostFormatter.tokens(12_345) == "12.3K")
        #expect(CostFormatter.tokens(999) == "999")
        #expect(CostFormatter.tokens(999_949) == "999.9K")
        #expect(CostFormatter.tokens(999_950) == "1.0M")
        #expect(CostFormatter.tokens(999_950_000) == "1.0B")
    }

    @Test func shareRoundsToWholePercent() {
        #expect(CostFormatter.share(0.8234) == "82%")
    }

    @Test func staleBoundary() {
        let captured = Self.now.addingTimeInterval(-7800)
        #expect(!CostFreshness.isStale(capturedAt: captured, now: Self.now))
        #expect(CostFreshness.isStale(capturedAt: captured.addingTimeInterval(-1), now: Self.now))
    }

    @Test func staleMessageForToday() {
        let dates = [
            Date(timeIntervalSince1970: 1_794_841_920),
            Date(timeIntervalSince1970: 1_794_848_400)
        ]
        let message = CostFreshness.staleMessage(capturedAt: dates, now: Self.now, timeZone: .gmt)
        #expect(message == "Cost data from 3:12 PM")
    }

    @Test func staleMessageForEarlierDay() {
        let dates = [Date(timeIntervalSince1970: 1_794_777_120)]
        let message = CostFreshness.staleMessage(capturedAt: dates, now: Self.now, timeZone: .gmt)
        #expect(message == "Cost data from Nov 15, 9:12 PM")
    }

    @Test func noStaleDatesMeansNoMessage() {
        let dates = [Date(timeIntervalSince1970: 1_794_855_600)]
        #expect(CostFreshness.staleMessage(capturedAt: dates, now: Self.now, timeZone: .gmt) == nil)
    }
}
