import Foundation
import Testing
@testable import NisabCore

@Suite struct RecentWindowsTests {
    static let now = Date(timeIntervalSince1970: 1_794_859_200)
    static let reset = Date(timeIntervalSince1970: 1_795_089_600)

    static func claude(historyDays: Int? = nil) throws -> CostHistory {
        let base = try ProviderCostSummaryTests.history("claude")
        guard let historyDays else { return base }
        let cost = base.cost
        let trimmed = ProviderCost(
            provider: cost.provider,
            updatedAt: cost.updatedAt,
            historyDays: historyDays,
            daily: cost.daily
        )
        return CostHistory(cost: trimmed, capturedAt: base.capturedAt, timeZone: .gmt)
    }

    static func weekly(resetsAt: Date?, minutes: Int? = 10_080) -> RateWindow {
        RateWindow(usedPercent: 40, resetsAt: resetsAt, windowMinutes: minutes)
    }

    @Test func omitsStraddlingDays() throws {
        let windows = RecentWindows.estimate(try Self.claude(), window: Self.weekly(resetsAt: Self.reset), now: Self.now)
        #expect(windows.map(\.offset) == [0, 1, 2, 3])
        #expect(windows[0].start == Self.reset.addingTimeInterval(-7 * 86_400))
        #expect(windows[0].end == Self.reset)
        #expect(windows.map(\.cost) == [40, 60, 60, 60])
        #expect(windows.map(\.tokens) == [4_000_000, 6_000_000, 6_000_000, 6_000_000])
    }

    @Test func rollsPastResetForward() throws {
        let past = Self.reset.addingTimeInterval(-7 * 86_400)
        let windows = RecentWindows.estimate(try Self.claude(), window: Self.weekly(resetsAt: past), now: Self.now)
        #expect(windows.first?.start == Self.reset.addingTimeInterval(-7 * 86_400))
        #expect(windows.first?.end == Self.reset)
        #expect(windows.first?.cost == 40)
    }

    @Test func resetAtNowRollsAFullPeriodForward() throws {
        let windows = RecentWindows.estimate(try Self.claude(), window: Self.weekly(resetsAt: Self.now), now: Self.now)
        #expect(windows.first?.end == Self.now.addingTimeInterval(7 * 86_400))
        #expect(windows.first?.start == Self.now)
    }

    @Test func noResetMeansNoWindows() throws {
        #expect(RecentWindows.estimate(try Self.claude(), window: Self.weekly(resetsAt: nil), now: Self.now).isEmpty)
    }

    @Test func oddDurationFallsBackToAWeek() throws {
        let windows = RecentWindows.estimate(
            try Self.claude(),
            window: Self.weekly(resetsAt: Self.reset, minutes: 300),
            now: Self.now
        )
        #expect(windows.allSatisfy { $0.end.timeIntervalSince($0.start) == 7 * 86_400 })
    }

    @Test func dropsWindowsBeforeHistory() throws {
        let windows = RecentWindows.estimate(
            try Self.claude(historyDays: 10),
            window: Self.weekly(resetsAt: Self.reset),
            now: Self.now
        )
        #expect(windows.map(\.offset) == [0])
    }
}
