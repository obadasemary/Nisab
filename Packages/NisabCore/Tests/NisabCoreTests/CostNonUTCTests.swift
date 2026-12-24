import Foundation
import Testing
@testable import NisabCore

@Suite struct CostNonUTCTests {
    private static let newYork = TimeZone(identifier: "America/New_York")!

    private static func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso)!
    }

    private static func history(in zone: TimeZone) -> CostHistory {
        let cost = ProviderCost(
            provider: "claude",
            updatedAt: date("2026-11-17T03:00:00Z"),
            sessionTokens: 500,
            sessionCostUSD: 5,
            daily: [
                CostDay(date: "2026-11-09", totalTokens: 10, totalCost: 1),
                CostDay(date: "2026-11-10", totalTokens: 20, totalCost: 2),
                CostDay(date: "2026-11-16", totalTokens: 40, totalCost: 4)
            ]
        )
        return CostHistory(cost: cost, capturedAt: date("2026-11-17T03:30:00Z"), timeZone: zone)
    }

    @Test func anchorDayUsesTheBucketZone() {
        #expect(Self.history(in: Self.newYork).anchorDay == "2026-11-16")
        #expect(Self.history(in: .gmt).anchorDay == "2026-11-17")
    }

    @Test func todayFollowsTheBucketZone() {
        let history = Self.history(in: Self.newYork)

        let evening = ProviderCostSummary(history, now: Self.date("2026-11-17T04:00:00Z"))
        #expect(evening.anchorDay == "2026-11-16")
        #expect(evening.todayCost == 5)
        #expect(evening.todayTokens == 500)

        let nextMorning = ProviderCostSummary(history, now: Self.date("2026-11-17T06:00:00Z"))
        #expect(nextMorning.todayCost == nil)
        #expect(nextMorning.todayTokens == nil)
        #expect(nextMorning.daily.last?.dayKey == "2026-11-16")
    }

    @Test func windowMembershipUsesTheBucketZoneMidnight() {
        let reset = Self.date("2026-11-17T05:00:00Z")
        let window = RateWindow(usedPercent: 40, resetsAt: reset, windowMinutes: 10_080)
        let now = Self.date("2026-11-17T04:00:00Z")

        let local = RecentWindows.estimate(Self.history(in: Self.newYork), window: window, now: now)
        #expect(local[0].start == Self.date("2026-11-10T05:00:00Z"))
        #expect(local[0].end == reset)
        #expect(local[0].cost == 6)
        #expect(local[0].tokens == 60)
        #expect(local[1].cost == 1)
        #expect(local[1].tokens == 10)

        let utc = RecentWindows.estimate(Self.history(in: .gmt), window: window, now: now)
        #expect(utc[0].cost == 4)
        #expect(utc[0].tokens == 40)
        #expect(utc[1].cost == 1)
    }
}
