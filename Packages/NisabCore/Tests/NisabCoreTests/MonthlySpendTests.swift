import Foundation
import Testing
@testable import NisabCore

@Suite struct MonthlySpendTests {
    static let cairo = TimeZone(identifier: "Africa/Cairo") ?? .gmt
    static let now = Date(timeIntervalSince1970: 1_795_168_800)

    static func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso) ?? .distantPast
    }

    static func history(
        _ provider: String,
        currency: String? = nil,
        capturedAt: Date = now,
        days: [CostDay]
    ) -> CostHistory {
        let cost = ProviderCost(provider: provider, updatedAt: capturedAt, currencyCode: currency, daily: days)
        return CostHistory(cost: cost, capturedAt: capturedAt, timeZone: cairo)
    }

    static func day(_ date: String, _ cost: Double?, tokens: Int? = nil, models: [ModelCost] = []) -> CostDay {
        CostDay(date: date, totalTokens: tokens, totalCost: cost, modelBreakdowns: models)
    }

    @Test func sumsCurrentMonthAcrossProviders() {
        let first = Self.history("claude", days: [Self.day("2026-10-31", 100), Self.day("2026-11-01", 5), Self.day("2026-11-20", 7)])
        let second = Self.history("codex", days: [Self.day("2026-10-31", 50), Self.day("2026-11-01", 1.5), Self.day("2026-11-20", 2)])
        let spend = MonthlySpend(histories: [first, second], now: Self.now)
        #expect(abs(spend.spent - 15.5) < 1e-9)
        #expect(spend.monthKey == "2026-11")
        #expect(spend.dataThroughDay == "2026-11-20")
        #expect(spend.dayOfMonth == 20)
        #expect(spend.daysInMonth == 30)
        #expect(!spend.isEmpty)
    }

    @Test func usesModelCostsWhenDayTotalIsNil() {
        let models = [ModelCost(modelName: "a", cost: 1.5), ModelCost(modelName: "b", cost: 2)]
        let history = Self.history("claude", days: [Self.day("2026-11-10", nil, models: models)])
        let spend = MonthlySpend(histories: [history], now: Self.now)
        #expect(abs(spend.spent - 3.5) < 1e-9)
    }

    @Test func idleDaysAfterLastRowCountAsZero() {
        let history = Self.history("claude", days: [Self.day("2026-11-10", 40)])
        let spend = MonthlySpend(histories: [history], now: Self.now)
        #expect(spend.dayOfMonth == 20)
        #expect(spend.dataThroughDay == "2026-11-20")
        #expect(spend.projected == 60)
    }

    @Test func staleCaptureProjectsFromItsAnchorDay() {
        let captured = Self.date("2026-11-10T10:00:00Z")
        let history = Self.history("claude", capturedAt: captured, days: [Self.day("2026-11-10", 40)])
        let spend = MonthlySpend(histories: [history], now: Self.now)
        #expect(spend.dayOfMonth == 20)
        #expect(spend.dataThroughDay == "2026-11-10")
        #expect(spend.projected == 120)
    }

    @Test func coverageUsesLatestAnchorAcrossProviders() {
        let stale = Self.history("claude", capturedAt: Self.date("2026-11-10T10:00:00Z"), days: [Self.day("2026-11-10", 30)])
        let fresh = Self.history("codex", capturedAt: Self.date("2026-11-15T10:00:00Z"), days: [Self.day("2026-11-14", 15)])
        let spend = MonthlySpend(histories: [stale, fresh], now: Self.now)
        #expect(spend.dataThroughDay == "2026-11-15")
        #expect(spend.projected == 90)
    }

    @Test func anchorInEarlierMonthHasNoProjection() {
        let captured = Self.date("2026-10-31T10:00:00Z")
        let history = Self.history("claude", capturedAt: captured, days: [Self.day("2026-10-30", 5)])
        for iso in ["2026-11-02T10:00:00Z", "2026-11-03T10:00:00Z", "2026-11-10T10:00:00Z", "2026-11-20T10:00:00Z"] {
            let spend = MonthlySpend(histories: [history], now: Self.date(iso))
            #expect(spend.monthKey == "2026-11")
            #expect(spend.spent == 0)
            #expect(spend.dataThroughDay == nil)
            #expect(spend.projected == nil)
        }
    }

    @Test func anchorAheadOfTodayIsCappedAtToday() {
        let captured = Self.date("2026-11-21T10:00:00Z")
        let history = Self.history("claude", capturedAt: captured, days: [Self.day("2026-11-10", 40)])
        let spend = MonthlySpend(histories: [history], now: Self.now)
        #expect(spend.dataThroughDay == "2026-11-20")
        #expect(spend.projected == 60)
    }

    @Test func noProjectionWhenCoverageEndsBeforeThirdDay() {
        let captured = Self.date("2026-11-02T10:00:00Z")
        let history = Self.history("claude", capturedAt: captured, days: [Self.day("2026-11-02", 6)])
        let spend = MonthlySpend(histories: [history], now: Self.now)
        #expect(spend.dayOfMonth == 20)
        #expect(spend.dataThroughDay == "2026-11-02")
        #expect(spend.projected == nil)
    }

    @Test func projectsFromTodayWithoutData() {
        let history = Self.history("claude", days: [Self.day("2026-10-31", 6)])
        let spend = MonthlySpend(histories: [history], now: Self.now)
        #expect(spend.dataThroughDay == "2026-11-20")
        #expect(spend.projected == 0)
    }

    @Test func noProjectionBeforeThirdDay() {
        let now = Self.date("2026-11-02T10:00:00Z")
        let history = Self.history("claude", capturedAt: now, days: [Self.day("2026-11-01", 4)])
        let spend = MonthlySpend(histories: [history], now: now)
        #expect(spend.dayOfMonth == 2)
        #expect(spend.projected == nil)
    }

    @Test func nonUSDExcluded() {
        let euro = Self.history("claude", currency: "EUR", days: [Self.day("2026-11-10", 99)])
        let only = MonthlySpend(histories: [euro], now: Self.now)
        #expect(only.isEmpty)
        #expect(only.spent == 0)
        #expect(only.dataThroughDay == nil)
        #expect(only.projected == nil)

        let usd = Self.history("codex", days: [Self.day("2026-11-10", 4)])
        let mixed = MonthlySpend(histories: [euro, usd], now: Self.now)
        #expect(mixed.spent == 4)
        #expect(!mixed.isEmpty)
    }

    @Test func monthBoundaryFollowsMacZone() {
        let now = Self.date("2026-11-30T22:30:00Z")
        let history = Self.history("claude", capturedAt: now, days: [Self.day("2026-11-30", 8), Self.day("2026-12-01", 3)])
        let spend = MonthlySpend(histories: [history], now: now)
        #expect(spend.monthKey == "2026-12")
        #expect(spend.dayOfMonth == 1)
        #expect(spend.daysInMonth == 31)
        #expect(spend.spent == 3)
    }

    @Test func duplicateDateCountsOnce() {
        let history = Self.history("claude", days: [Self.day("2026-11-05", 2), Self.day("2026-11-05", 9)])
        let spend = MonthlySpend(histories: [history], now: Self.now)
        #expect(spend.spent == 2)
    }

    @Test func futureDatesInTheMonthAreIgnored() {
        let history = Self.history("claude", days: [Self.day("2026-11-10", 2), Self.day("2026-11-25", 9)])
        let spend = MonthlySpend(histories: [history], now: Self.now)
        #expect(spend.spent == 2)
        #expect(spend.dataThroughDay == "2026-11-20")
    }

    @Test func overWhenSpentAboveBudget() {
        let spend = MonthlySpend(monthKey: "2026-11", spent: 120, dataThroughDay: "2026-11-20", dayOfMonth: 20, daysInMonth: 30, projected: 180, isEmpty: false)
        let status = BudgetStatus(spend: spend, budget: 100)
        #expect(status.level == .over)
        #expect(abs(status.fraction - 1.2) < 1e-9)
        #expect(abs(status.remaining + 20) < 1e-9)
    }

    @Test func projectedOverWhenOnlyProjectionAbove() {
        let spend = MonthlySpend(monthKey: "2026-11", spent: 40, dataThroughDay: "2026-11-20", dayOfMonth: 20, daysInMonth: 30, projected: 60, isEmpty: false)
        let status = BudgetStatus(spend: spend, budget: 50)
        #expect(status.level == .projectedOver)
        #expect(status.remaining == 10)
    }

    @Test func underOtherwise() {
        let spend = MonthlySpend(monthKey: "2026-11", spent: 10, dataThroughDay: "2026-11-02", dayOfMonth: 2, daysInMonth: 30, projected: nil, isEmpty: false)
        #expect(BudgetStatus(spend: spend, budget: 50).level == BudgetStatus.Level.under)
        let steady = MonthlySpend(monthKey: "2026-11", spent: 20, dataThroughDay: "2026-11-20", dayOfMonth: 20, daysInMonth: 30, projected: 30, isEmpty: false)
        #expect(BudgetStatus(spend: steady, budget: 50).level == BudgetStatus.Level.under)
    }
}
