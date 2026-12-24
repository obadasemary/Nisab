import Foundation
import Testing
@testable import NisabCore

@Suite struct CostRangeTests {
    static let now = ProviderCostSummaryTests.now

    static func history(_ provider: String = "alpha", rows: [CostDay], anchor: String = "2026-11-16", zone: TimeZone = .gmt) -> CostHistory {
        let calendar = CostCalendar(timeZone: zone)
        let updated = calendar.interval(forDayKey: anchor)!.start.addingTimeInterval(3_600)
        let cost = ProviderCost(provider: provider, updatedAt: updated, daily: rows)
        return CostHistory(cost: cost, capturedAt: updated, timeZone: zone)
    }

    @Test func rangeCases() {
        #expect(CostRange.available(histories: []) == [.today, .week, .month, .quarter])
        #expect(CostRange.today.effective(histories: []) == .today)
        #expect(CostRange.today.label() == "Today")
        #expect(CostRange.allCases.map(\.days) == [1, 7, 30, 90, 180])
        #expect(CostMeasure.allCases == [.cost, .tokens])
    }

    @Test(arguments: CostRange.allCases.filter { $0 != .today })
    func inclusiveBoundaries(range: CostRange) throws {
        let calendar = CostCalendar(timeZone: .gmt)
        let keys = calendar.dayKeys(endingAt: "2026-11-17", count: range.days + 2)
        let first = try #require(keys.dropFirst().first)
        let rows = [
            CostDay(date: keys[0], inputTokens: 900, totalTokens: 900, totalCost: 90),
            CostDay(date: first, inputTokens: 10, totalTokens: 10, totalCost: 1),
            CostDay(date: "2026-11-16", inputTokens: 20, totalTokens: 20, totalCost: 2),
            CostDay(date: "2026-11-17", inputTokens: 900, totalTokens: 900, totalCost: 90)
        ]
        let history = Self.history(rows: rows)
        let summary = ProviderCostSummary(history, now: Self.now, days: range.days)
        let overview = CostOverview(histories: [history], now: Self.now, days: range.days)
        #expect(summary.daily.count == range.days)
        #expect(summary.daily.first?.dayKey == first)
        #expect(summary.daily.last?.dayKey == "2026-11-16")
        #expect(summary.windowCost == 3)
        #expect(summary.windowTokens == 30)
        #expect(summary.tokenTypes.inputTokens == 30)
        #expect(overview.totalCost == 3)
        #expect(overview.totalTokens == 30)
        #expect(overview.tokenTypes == summary.tokenTypes)
        #expect(overview.dayKeys == summary.daily.map(\.dayKey))
        #expect(overview.dailyTotals == [DailySpend(dayKey: "2026-11-16", cost: 2, tokens: 20), DailySpend(dayKey: first, cost: 1, tokens: 10)])
        #expect(!overview.hasShortHistory)
    }

    @Test func defaultEqualsExplicitMonth() throws {
        let histories = try CostOverviewTests.fixtureHistories()
        for history in histories {
            #expect(ProviderCostSummary(history, now: Self.now) == ProviderCostSummary(history, now: Self.now, days: 30))
        }
        #expect(CostOverview(histories: histories, now: Self.now) == CostOverview(histories: histories, now: Self.now, days: 30))
    }

    @Test(arguments: CostRange.allCases.filter { $0 != .today })
    func shortHistoryAndSyncedZeroRows(range: CostRange) {
        let history = Self.history(rows: [CostDay(date: "2026-11-14", totalTokens: 0, totalCost: 0)])
        let overview = CostOverview(histories: [history], now: Self.now, days: range.days)
        #expect(overview.firstDataDay == "2026-11-14")
        #expect(overview.hasShortHistory)
        #expect(overview.activeDays == 0)
        #expect(overview.dailyTotals == [DailySpend(dayKey: "2026-11-14", cost: 0, tokens: 0)])
        #expect(overview.daily.count == range.days)
    }

    @Test func historyBeginningAtBoundaryIsNotShort() {
        let history = Self.history(rows: [CostDay(date: "2026-11-10")])
        #expect(!CostOverview(histories: [history], now: Self.now, days: 7).hasShortHistory)
    }

    @Test func firstDayUsesAllIncludedHistory() {
        let recent = Self.history(rows: [CostDay(date: "2026-11-16", totalTokens: 10, totalCost: 1)])
        let old = Self.history("beta", rows: [CostDay(date: "2025-01-01")])
        let excluded = CostHistory(cost: ProviderCost(provider: "eur", currencyCode: "EUR", daily: [CostDay(date: "2020-01-01")]),
                                   capturedAt: Self.now, timeZone: .gmt)
        let overview = CostOverview(histories: [recent, old, excluded], now: Self.now, days: 7)
        #expect(overview.firstDataDay == "2025-01-01")
        #expect(!overview.hasShortHistory)
        #expect(overview.dailyTotals.count == 1)
        let empty = CostOverview(histories: [excluded], now: Self.now)
        #expect(empty.firstDataDay == nil)
        #expect(!empty.hasShortHistory)
        #expect(empty.dailyTotals.isEmpty)
        #expect(empty.tokenTypes == TokenTypeTotals())
    }

    @Test(arguments: CostRange.allCases.filter { $0 != .today })
    func differentAnchorsUseCommonWindow(range: CostRange) {
        let keys = CostCalendar(timeZone: .gmt).dayKeys(endingAt: "2026-11-16", count: range.days + 1)
        let older = Self.history("older", rows: [CostDay(date: keys[0], totalTokens: 900, totalCost: 90),
                                                  CostDay(date: keys[1], totalTokens: 10, totalCost: 1)], anchor: "2026-11-15")
        let newer = Self.history("newer", rows: [CostDay(date: "2026-11-16", totalTokens: 20, totalCost: 2)])
        let overview = CostOverview(histories: [older, newer], now: Self.now, days: range.days)
        #expect(overview.totalCost == 3)
        #expect(overview.totalTokens == 30)
        #expect(overview.dailyTotals.map(\.tokens) == [20, 10])
        #expect(overview.daily.reduce(0) { $0 + $1.tokens } == 30)
    }

    @Test(arguments: CostRange.allCases.filter { $0 != .today })
    func nonUTCWindowAcrossDaylightSaving(range: CostRange) throws {
        let zone = try #require(TimeZone(identifier: "America/New_York"))
        let calendar = CostCalendar(timeZone: zone)
        let keys = calendar.dayKeys(endingAt: "2026-11-16", count: range.days + 1)
        let rows = keys.map { CostDay(date: $0, totalTokens: 10, totalCost: 1) }
        let history = Self.history(rows: rows, zone: zone)
        let summary = ProviderCostSummary(history, now: Self.now, days: range.days)
        let overview = CostOverview(histories: [history], now: Self.now, days: range.days)
        #expect(summary.windowCost == Double(range.days))
        #expect(summary.windowTokens == range.days * 10)
        #expect(overview.dayKeys == Array(keys.dropFirst()))
        #expect(overview.dailyTotals.count == range.days)
        #expect(overview.firstDataDay == keys.first)
    }

    @Test func todayTokensMatchesTodayCostRules() {
        let cost = ProviderCost(provider: "alpha", sessionTokens: 1234, sessionCostUSD: 2, daily: [CostDay(date: "2026-11-16")])
        let history = CostHistory(cost: cost, capturedAt: Self.now, timeZone: .gmt)
        let overview = CostOverview(histories: [history], now: Self.now)
        #expect(overview.todayTokens == 1234)
        #expect(overview.todayCost == 2)
        let later = CostOverview(histories: [history], now: Self.now.addingTimeInterval(86400))
        #expect(later.todayTokens == nil)
        #expect(later.todayCost == nil)
        #expect(CostOverview(histories: [], now: Self.now).todayTokens == nil)
    }

    @Test func shareSnapshotKeepsThirtyDays() throws {
        let keys = CostCalendar(timeZone: .gmt).dayKeys(endingAt: "2026-11-16", count: 91)
        let history = Self.history(rows: keys.map { CostDay(date: $0, totalTokens: 10, totalCost: 1) })
        _ = CostOverview(histories: [history], now: Self.now, days: 7)
        _ = CostOverview(histories: [history], now: Self.now, days: 90)
        let share = try #require(ShareSnapshot.make(snapshot: nil, histories: [history], now: Self.now))
        #expect(ShareSnapshot.windowDays == 30)
        #expect(share.totalCost == 30)
        #expect(share.totalTokens == 300)
        #expect(share.subscriptions.first?.cost == 30)
        #expect(share.subscriptions.first?.tokens == 300)
    }
}
