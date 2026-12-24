import Foundation
import Testing
@testable import NisabCore

@Suite struct CostTodayTests {
    private let now = Date(timeIntervalSince1970: 1_794_859_200)

    private func history(rows: [CostDay]) -> CostHistory {
        CostRangeTests.history(rows: rows)
    }

    @Test func todayIncludesOnlyToday() {
        let rows = [
            CostDay(date: "2026-11-15", totalTokens: 2_000_000, totalCost: 2),
            CostDay(date: "2026-11-16", totalTokens: 800_000, totalCost: 5.2,
                    modelBreakdowns: [ModelCost(modelName: "model", cost: 5.2, totalTokens: 800_000)])
        ]
        let overview = CostOverview(histories: [history(rows: rows)], now: now, days: 1, timeZone: .gmt)
        #expect(!overview.isEmpty)
        #expect(overview.totalCost == 5.2)
        #expect(overview.totalTokens == 800_000)
        #expect(overview.providers.first?.cost == 5.2)
        #expect(overview.models.first?.tokens == 800_000)
        #expect(overview.yesterday?.cost == 2)
        #expect(overview.dayKeys == ["2026-11-16"])
    }

    @Test func yesterdayIsNotToday() {
        let overview = CostOverview(histories: [history(rows: [CostDay(date: "2026-11-15", totalTokens: 100, totalCost: 3)])],
                                    now: now, days: 1, timeZone: .gmt)
        #expect(overview.isEmpty)
        #expect(overview.totalCost == 0)
        #expect(overview.totalTokens == 0)
    }

    @Test func syncedZeroIsData() {
        let overview = CostOverview(histories: [history(rows: [CostDay(date: "2026-11-16", totalTokens: 0, totalCost: 0)])],
                                    now: now, days: 1, timeZone: .gmt)
        #expect(!overview.isEmpty)
        #expect(overview.yesterday == nil)
    }

    @Test func phoneCalendarDeterminesToday() throws {
        let zone = try #require(TimeZone(identifier: "Asia/Tokyo"))
        let instant = try #require(CostCalendar(timeZone: .gmt).interval(forDayKey: "2026-11-16")?.start).addingTimeInterval(20 * 3600)
        let overview = CostOverview(histories: [history(rows: [CostDay(date: "2026-11-16", totalCost: 9)])],
                                    now: instant, days: 1, timeZone: zone)
        #expect(overview.dayKeys == ["2026-11-17"])
        #expect(overview.isEmpty)
        #expect(overview.yesterday?.cost == 9)
    }

    @Test func todayShareLabelAndMissingToday() throws {
        let history = history(rows: [CostDay(date: "2026-11-16", totalTokens: 100, totalCost: 5)])
        let share = try #require(ShareSnapshot.make(snapshot: nil, histories: [history], now: now, range: .today))
        #expect(share.rangeText == "Today")
        #expect(share.previewTitle == "AI usage · Today")
        #expect(share.totalCost == 5)
        #expect(share.totalTokens == 100)
        #expect(ShareSnapshot.make(snapshot: nil, histories: [history], now: now.addingTimeInterval(86400), range: .today) == nil)
    }
}
