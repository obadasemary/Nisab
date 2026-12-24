import Foundation
import Testing
@testable import NisabCore

@Suite struct TokenHeatmapTests {
    static let now = MonthlySpendTests.now

    static func row(_ date: String, tokens: Int) -> CostDay {
        CostDay(date: date, totalTokens: tokens)
    }

    @Test func has365DaysEndingToday() {
        let history = MonthlySpendTests.history("claude", days: [Self.row("2026-11-20", tokens: 10)])
        let heatmap = TokenHeatmap(histories: [history], now: Self.now)
        #expect(heatmap.days.count == 365)
        #expect(heatmap.days.last?.dayKey == "2026-11-20")
        #expect(!heatmap.isEmpty)
    }

    @Test func noDataBeforeEarliestRow() throws {
        let history = MonthlySpendTests.history("claude", days: [Self.row("2026-11-10", tokens: 500), Self.row("2026-11-12", tokens: 700)])
        let heatmap = TokenHeatmap(histories: [history], now: Self.now)
        let first = try #require(heatmap.days.firstIndex { $0.dayKey == "2026-11-10" })
        #expect(first > 0)
        #expect(heatmap.days[first].tokens == 500)
        #expect(heatmap.days[..<first].allSatisfy { $0.tokens == nil && $0.level == nil })
        let gap = heatmap.days.first { $0.dayKey == "2026-11-11" }
        #expect(gap?.tokens == 0)
        #expect(gap?.level == 0)
        #expect(heatmap.activeDays == 2)
        #expect(heatmap.totalTokens == 1_200)
        #expect(heatmap.maxTokens == 700)
    }

    @Test func quartileLevels() {
        let values = [1, 2, 3, 4, 5, 6, 7, 8, 1_000_000]
        let rows = values.enumerated().map { Self.row(String(format: "2026-11-%02d", $0.offset + 1), tokens: $0.element) }
        let heatmap = TokenHeatmap(histories: [MonthlySpendTests.history("claude", days: rows)], now: Self.now)
        let levels = heatmap.days.filter { ($0.tokens ?? 0) > 0 }.compactMap(\.level)
        #expect(levels == [1, 1, 1, 2, 2, 3, 3, 4, 4])
    }

    @Test func fewNonZeroDaysAreAllTopLevel() {
        let rows = [Self.row("2026-11-01", tokens: 5), Self.row("2026-11-02", tokens: 50), Self.row("2026-11-03", tokens: 500)]
        let heatmap = TokenHeatmap(histories: [MonthlySpendTests.history("claude", days: rows)], now: Self.now)
        #expect(heatmap.days.filter { ($0.tokens ?? 0) > 0 }.compactMap(\.level) == [4, 4, 4])
    }

    @Test func weeksAreSundayStart() throws {
        let heatmap = TokenHeatmap(histories: [MonthlySpendTests.history("claude", days: [Self.row("2026-11-20", tokens: 1)])], now: Self.now)
        let saturdayIndex = try #require(heatmap.days.firstIndex { $0.weekday == 7 })
        let saturday = heatmap.days[saturdayIndex]
        let sunday = heatmap.days[saturdayIndex + 1]
        #expect(sunday.weekday == 1)
        #expect(sunday.week == saturday.week + 1)
        #expect(heatmap.days[0].week == 0)
        let november20 = try #require(heatmap.days.last)
        #expect(november20.weekday == 6)
    }

    @Test func sumsTokensAcrossCurrencies() {
        let usd = MonthlySpendTests.history("claude", days: [Self.row("2026-11-20", tokens: 100)])
        let euro = MonthlySpendTests.history("codex", currency: "EUR", days: [Self.row("2026-11-20", tokens: 40)])
        let heatmap = TokenHeatmap(histories: [usd, euro], now: Self.now)
        #expect(heatmap.days.last?.tokens == 140)
        #expect(heatmap.totalTokens == 140)
    }

    @Test func duplicateDateUsesFirstRow() {
        let history = MonthlySpendTests.history("claude", days: [Self.row("2026-11-05", tokens: 3), Self.row("2026-11-05", tokens: 90)])
        let heatmap = TokenHeatmap(histories: [history], now: Self.now)
        #expect(heatmap.days.first { $0.dayKey == "2026-11-05" }?.tokens == 3)
    }

    @Test func noDataAfterNewestAnchorDay() throws {
        let captured = MonthlySpendTests.date("2026-11-15T10:00:00Z")
        let older = MonthlySpendTests.history("claude", capturedAt: captured.addingTimeInterval(-2 * 86_400), days: [Self.row("2026-11-12", tokens: 30)])
        let newer = MonthlySpendTests.history("codex", capturedAt: captured, days: [Self.row("2026-11-14", tokens: 40)])
        let heatmap = TokenHeatmap(histories: [older, newer], now: Self.now)
        let anchor = try #require(heatmap.days.firstIndex { $0.dayKey == "2026-11-15" })
        #expect(heatmap.days[anchor].tokens == 0)
        #expect(heatmap.days[anchor].level == 0)
        #expect(heatmap.days[(anchor + 1)...].count == 5)
        #expect(heatmap.days[(anchor + 1)...].allSatisfy { $0.tokens == nil && $0.level == nil })
        #expect(heatmap.days.last?.dayKey == "2026-11-20")
        #expect(heatmap.totalTokens == 70)
    }

    @Test func emptyWhenNewestAnchorPredatesWindow() {
        let captured = Self.now.addingTimeInterval(-400 * 86_400)
        let history = MonthlySpendTests.history("claude", capturedAt: captured, days: [Self.row("2025-10-15", tokens: 900)])
        let heatmap = TokenHeatmap(histories: [history], now: Self.now)
        #expect(heatmap.days.count == 365)
        #expect(heatmap.days.allSatisfy { $0.tokens == nil })
        #expect(heatmap.isEmpty)
    }

    @Test func emptyWithoutHistories() {
        let heatmap = TokenHeatmap(histories: [], now: Self.now)
        #expect(heatmap.isEmpty)
        #expect(heatmap.totalTokens == 0)
    }
}
