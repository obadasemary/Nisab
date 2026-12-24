import Foundation
import Testing
@testable import NisabCore

@Suite struct CostCalendarTests {
    private let newYork = CostCalendar(timeZone: TimeZone(identifier: "America/New_York")!)

    @Test func dayKeyUsesTheBucketZone() {
        let instant = Date(timeIntervalSince1970: 1_794_884_400)
        #expect(newYork.dayKey(for: instant) == "2026-11-16")
    }

    @Test func dayKeysAreOldestFirstAndIncludeTheEnd() {
        #expect(newYork.dayKeys(endingAt: "2026-03-09", count: 3) == ["2026-03-07", "2026-03-08", "2026-03-09"])
    }

    @Test func springForwardDayLastsTwentyThreeHours() throws {
        let interval = try #require(newYork.interval(forDayKey: "2026-03-08"))
        #expect(interval.duration == 23 * 3600)
    }

    @Test func dayWithoutMidnightEndsAtTheNextMidnight() throws {
        let cairo = CostCalendar(timeZone: try #require(TimeZone(identifier: "Africa/Cairo")))
        let interval = try #require(cairo.interval(forDayKey: "2026-04-24"))
        #expect(interval.start == Date(timeIntervalSince1970: 1_776_981_600))
        #expect(interval.end == Date(timeIntervalSince1970: 1_777_064_400))
        #expect(interval.duration == 23 * 3600)
        let next = try #require(cairo.interval(forDayKey: "2026-04-25"))
        #expect(next.start == interval.end)
    }

    @Test func impossibleAndMalformedKeysHaveNoInterval() {
        #expect(newYork.interval(forDayKey: "2026-02-30") == nil)
        #expect(newYork.interval(forDayKey: "2026-1-5") == nil)
        #expect(newYork.interval(forDayKey: "2026-11-16x") == nil)
        #expect(newYork.interval(forDayKey: "2026-11-16") != nil)
    }

    @Test func invalidKeyHasNoInterval() {
        #expect(newYork.interval(forDayKey: "nope") == nil)
    }
}
