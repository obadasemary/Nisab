import Foundation
import Testing
@testable import NisabCore

@Suite struct ProviderCostSummaryTests {
    static let capturedAt = Date(timeIntervalSince1970: 1_794_852_000)
    static let now = Date(timeIntervalSince1970: 1_794_859_200)

    static func histories() throws -> [String: CostHistory] {
        let costs = try CodexBarCostDecoder.decode(Fixture.data("cost-synthetic-365.json"))
        return Dictionary(uniqueKeysWithValues: costs.map {
            ($0.provider, CostHistory(cost: $0, capturedAt: capturedAt, timeZone: .gmt))
        })
    }

    static func history(_ provider: String) throws -> CostHistory {
        try #require(histories()[provider])
    }

    static func summary(_ provider: String, now: Date = now, windowEnd: String? = nil) throws -> ProviderCostSummary {
        ProviderCostSummary(try history(provider), now: now, windowEnd: windowEnd)
    }

    static func custom(days: [CostDay], coverage: Bool? = nil) -> CostHistory {
        let cost = ProviderCost(
            provider: "claude",
            updatedAt: capturedAt,
            historyCoverageIsEstablished: coverage,
            daily: days
        )
        return CostHistory(cost: cost, capturedAt: capturedAt, timeZone: .gmt)
    }

    @Test func thirtyDayFiguresIgnoreYearTotals() throws {
        let summary = try Self.summary("claude")
        #expect(summary.windowCost == 300)
        #expect(summary.windowTokens == 30_000_000)
        #expect(summary.daily.count == 30)
        #expect(summary.daily.first?.dayKey == "2026-10-18")
        #expect(summary.daily.last?.dayKey == "2026-11-16")
        #expect(summary.currencyCode == "USD")
        #expect(summary.anchorDay == "2026-11-16")
    }

    @Test func todayUsesSessionValues() throws {
        let summary = try Self.summary("claude")
        #expect(summary.todayCost == 10)
        #expect(summary.todayTokens == 1_000_000)
    }

    @Test func todayIsNilOnceTheDayHasPassed() throws {
        let later = Date(timeIntervalSince1970: 1_794_875_400)
        let summary = try Self.summary("claude", now: later)
        #expect(summary.todayCost == nil)
        #expect(summary.todayTokens == nil)
        #expect(summary.windowCost == 300)
    }

    @Test func unpricedDaysCountTokensAndFlag() throws {
        let summary = try Self.summary("codex")
        #expect(summary.windowCost == 6)
        #expect(summary.windowTokens == 750_000)
        #expect(summary.hasUnpricedUsage)
        #expect(summary.daily.contains(DailySpend(dayKey: "2026-11-12", cost: 0, tokens: 100_000)))
        #expect(!summary.daily.contains { $0.dayKey == "2026-09-01" })
    }

    @Test func pricedProviderIsNotFlaggedUnpriced() throws {
        #expect(try !Self.summary("claude").hasUnpricedUsage)
    }

    @Test func zeroTokenUnpricedModelIsNotFlagged() {
        let day = CostDay(
            date: "2026-11-10",
            totalTokens: 10,
            totalCost: 1,
            modelBreakdowns: [ModelCost(modelName: "m", cost: nil, totalTokens: 0)]
        )
        #expect(!ProviderCostSummary(Self.custom(days: [day]), now: Self.now).hasUnpricedUsage)
    }

    @Test func unpricedDayTotalFallsBackToPricedModels() {
        let day = CostDay(
            date: "2026-11-10",
            totalTokens: 300,
            totalCost: nil,
            modelBreakdowns: [
                ModelCost(modelName: "priced", cost: 2, totalTokens: 200),
                ModelCost(modelName: "unpriced", cost: nil, totalTokens: 100)
            ]
        )
        let other = CostDay(date: "2026-11-11", totalTokens: 10, totalCost: 1)
        let summary = ProviderCostSummary(Self.custom(days: [day, other]), now: Self.now)
        #expect(summary.daily.contains(DailySpend(dayKey: "2026-11-10", cost: 2, tokens: 300)))
        #expect(summary.windowCost == 3)
        #expect(summary.hasUnpricedUsage)
        let overview = CostOverview(histories: [Self.custom(days: [day, other])], now: Self.now)
        #expect(overview.models.allSatisfy { $0.share <= 1 })
    }

    @Test func nilTokensWithNilCostDayIsFlagged() {
        let day = CostDay(date: "2026-11-10", totalTokens: nil, totalCost: nil)
        #expect(ProviderCostSummary(Self.custom(days: [day]), now: Self.now).hasUnpricedUsage)
    }

    @Test func explicitZeroTokenUnpricedDayIsNotFlagged() {
        let day = CostDay(date: "2026-11-10", totalTokens: 0, totalCost: nil)
        #expect(!ProviderCostSummary(Self.custom(days: [day]), now: Self.now).hasUnpricedUsage)
    }

    @Test func nilTokensWithNilCostModelIsFlagged() {
        let day = CostDay(
            date: "2026-11-10",
            totalTokens: 10,
            totalCost: 1,
            modelBreakdowns: [ModelCost(modelName: "m", cost: nil, totalTokens: nil)]
        )
        #expect(ProviderCostSummary(Self.custom(days: [day]), now: Self.now).hasUnpricedUsage)
    }

    @Test func incompleteDataIsFlagged() {
        let inside = CostDay(date: "2026-11-10", totalTokens: 10, totalCost: 1, incompleteRequestCount: 2)
        let outside = CostDay(date: "2026-09-10", totalTokens: 10, totalCost: 1, incompleteRequestCount: 2)
        let inModel = CostDay(
            date: "2026-11-11",
            totalTokens: 10,
            totalCost: 1,
            modelBreakdowns: [ModelCost(modelName: "m", cost: 1, totalTokens: 10, incompleteRequestCount: 1)]
        )
        let now = Self.now
        #expect(ProviderCostSummary(Self.custom(days: [inside]), now: now).hasIncompleteData)
        #expect(!ProviderCostSummary(Self.custom(days: [outside]), now: now).hasIncompleteData)
        #expect(ProviderCostSummary(Self.custom(days: [inModel]), now: now).hasIncompleteData)
        #expect(ProviderCostSummary(Self.custom(days: [], coverage: false), now: now).hasIncompleteData)
        #expect(!ProviderCostSummary(Self.custom(days: [], coverage: true), now: now).hasIncompleteData)
    }

    @Test func explicitWindowEnd() throws {
        let summary = try Self.summary("claude", windowEnd: "2026-11-15")
        #expect(summary.daily.last?.dayKey == "2026-11-15")
        #expect(summary.windowCost == 300)
    }

    @Test func todayStillComparesWithTheOwnAnchorDay() throws {
        let summary = try Self.summary("claude", windowEnd: "2026-11-15")
        #expect(summary.todayCost == 10)
    }

    @Test func zeroFilledDays() throws {
        let summary = try Self.summary("cursor")
        #expect(summary.daily.count == 30)
        #expect(summary.daily.prefix(27).allSatisfy { $0.cost == 0 && $0.tokens == 0 })
        #expect(summary.daily.suffix(3).allSatisfy { $0.cost == 0.5 })
    }

    @Test func topModelIgnoresZeroCost() throws {
        let claude = try Self.summary("claude")
        #expect(claude.topModel == ModelSpend(modelName: "claude-opus-5-5", cost: 240, tokens: 24_000_000))
        let codex = try Self.summary("codex")
        #expect(codex.models.last?.modelName == "codex-auto-review")
        #expect(codex.topModel?.modelName == "gpt-6.1-sol")
    }
}
