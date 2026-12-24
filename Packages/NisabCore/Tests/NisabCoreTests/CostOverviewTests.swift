import Foundation
import Testing
@testable import NisabCore

@Suite struct CostOverviewTests {
    static let now = Date(timeIntervalSince1970: 1_794_859_200)

    static func fixtureHistories() throws -> [CostHistory] {
        let all = try ProviderCostSummaryTests.histories()
        return try ["claude", "codex", "cursor"].map { try #require(all[$0]) }
    }

    static func simple(provider: String, currency: String? = nil, days: [CostDay]) -> CostHistory {
        let captured = ProviderCostSummaryTests.capturedAt
        let cost = ProviderCost(provider: provider, updatedAt: captured, currencyCode: currency, daily: days)
        return CostHistory(cost: cost, capturedAt: captured, timeZone: .gmt)
    }

    static func sharedDay(_ date: String, cost: Double, tokens: Int) -> CostDay {
        CostDay(
            date: date,
            totalTokens: tokens,
            totalCost: cost,
            modelBreakdowns: [ModelCost(modelName: "shared-model", cost: cost, totalTokens: tokens)]
        )
    }

    @Test func totalsSumTheThirtyDayWindow() throws {
        let overview = CostOverview(histories: try Self.fixtureHistories(), now: Self.now)
        #expect(abs(overview.totalCost - 307.5) < 1e-9)
        #expect(overview.totalTokens == 30_000_000 + 750_000 + 30_000)
        #expect(overview.todayCost == 11.5)
        #expect(overview.activeDays == 30)
        #expect(overview.hasUnpricedUsage)
        #expect(!overview.isEmpty)
    }

    @Test func providerSharesSumToOne() throws {
        let overview = CostOverview(histories: try Self.fixtureHistories(), now: Self.now)
        #expect(overview.providers.map(\.provider) == ["claude", "codex", "cursor"])
        #expect(abs(overview.providers.reduce(0) { $0 + $1.share } - 1) < 1e-9)
        #expect(abs(overview.providers[0].share - 300 / 307.5) < 1e-9)
    }

    @Test func topDriverIsTheCostliestModel() throws {
        let overview = CostOverview(histories: try Self.fixtureHistories(), now: Self.now)
        let driver = try #require(overview.topDriver)
        #expect(driver.modelName == "claude-opus-5-5")
        #expect(driver.providers == ["claude"])
        #expect(abs(driver.share - 240 / 307.5) < 1e-9)
    }

    @Test func modelMixMergesAcrossProviders() {
        let alpha = Self.simple(provider: "alpha", days: [
            Self.sharedDay("2026-11-16", cost: 2, tokens: 100),
            Self.sharedDay("2026-10-01", cost: 50, tokens: 5_000)
        ])
        let beta = Self.simple(provider: "beta", days: [Self.sharedDay("2026-11-16", cost: 2, tokens: 100)])
        let overview = CostOverview(histories: [alpha, beta], now: Self.now)
        #expect(overview.models == [
            ModelMixEntry(modelName: "shared-model", providers: ["alpha", "beta"], cost: 4, tokens: 200, share: 1, tokenShare: 1)
        ])
        #expect(overview.totalCost == 4)
    }

    @Test func dailyIsStackedPerProvider() throws {
        let overview = CostOverview(histories: try Self.fixtureHistories(), now: Self.now)
        #expect(overview.dayKeys.count == 30)
        let last = overview.daily.filter { $0.dayKey == "2026-11-16" }
        #expect(last.map(\.provider) == ["claude", "codex", "cursor"])
        #expect(last.map(\.cost) == [10, 1, 0.5])
        #expect(overview.daily.count == 90)
    }

    @Test func unequalAnchorsShareOneWindow() throws {
        let histories = try Self.fixtureHistories()
        let claude = histories[0]
        let trimmed = ProviderCost(
            provider: "claude",
            updatedAt: Date(timeIntervalSince1970: 1_794_765_600),
            historyDays: claude.cost.historyDays,
            daily: claude.cost.daily.filter { $0.date != "2026-11-16" }
        )
        let staleClaude = CostHistory(cost: trimmed, capturedAt: claude.capturedAt, timeZone: .gmt)
        #expect(staleClaude.anchorDay == "2026-11-15")
        let overview = CostOverview(histories: [staleClaude, histories[2]], now: Self.now)
        #expect(overview.dayKeys.first == "2026-10-18")
        #expect(overview.dayKeys.last == "2026-11-16")
        let claudeShare = try #require(overview.providers.first { $0.provider == "claude" })
        #expect(abs(claudeShare.cost - 290) < 1e-9)
        #expect(abs(overview.daily.reduce(0) { $0 + $1.cost } - overview.totalCost) < 1e-9)
    }

    @Test func chartSumsMatchTotals() throws {
        let overview = CostOverview(histories: try Self.fixtureHistories(), now: Self.now)
        #expect(abs(overview.daily.reduce(0) { $0 + $1.cost } - overview.totalCost) < 1e-9)
        for share in overview.providers {
            let sum = overview.daily.filter { $0.provider == share.provider }.reduce(0) { $0 + $1.cost }
            #expect(abs(sum - share.cost) < 1e-9)
        }
    }

    @Test func nonUSDIsExcluded() throws {
        let euro = Self.simple(provider: "euro", currency: "EUR", days: [Self.sharedDay("2026-11-16", cost: 9, tokens: 10)])
        let overview = CostOverview(histories: try Self.fixtureHistories() + [euro], now: Self.now)
        #expect(overview.excludedProviderCount == 1)
        #expect(!overview.providers.contains { $0.provider == "euro" })
        #expect(abs(overview.totalCost - 307.5) < 1e-9)
    }

    @Test func emptyWhenNoHistories() {
        let overview = CostOverview(histories: [], now: Self.now)
        #expect(overview.isEmpty)
        #expect(overview.topDriver == nil)
        #expect(overview.todayCost == nil)
        #expect(overview.totalCost == 0)
        #expect(overview.dayKeys.isEmpty)
    }
}
