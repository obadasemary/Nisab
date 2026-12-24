import Foundation
import Testing
@testable import NisabCore

@Suite struct CostMeasureTests {
    static let now = CostRangeTests.now

    @Test func missingTokenTypesStayUnknown() {
        let history = CostRangeTests.history(rows: [CostDay(date: "2026-11-16", totalTokens: 50, totalCost: 1)])
        let summary = ProviderCostSummary(history, now: Self.now)
        let overview = CostOverview(histories: [history], now: Self.now)
        #expect(summary.tokenTypes == TokenTypeTotals())
        #expect(overview.tokenTypes == TokenTypeTotals())
    }

    @Test func tokenTypesSumOnlyReportedValuesInsideWindow() {
        let alpha = CostRangeTests.history(rows: [
            CostDay(date: "2026-11-16", inputTokens: 10, outputTokens: 20, cacheReadTokens: 0, totalTokens: 1, totalCost: 1),
            CostDay(date: "2026-11-15", inputTokens: 30, cacheCreationTokens: 40, reasoningTokens: 50, totalCost: 0),
            CostDay(date: "2026-10-01", inputTokens: 999, outputTokens: 999, cacheReadTokens: 999, totalCost: 0)
        ])
        let beta = CostRangeTests.history("beta", rows: [
            CostDay(date: "2026-11-16", outputTokens: 2, cacheReadTokens: 3, reasoningTokens: 5, totalCost: 0),
            CostDay(date: "2026-11-15", totalCost: 0)
        ])
        let summary = ProviderCostSummary(alpha, now: Self.now, days: 7)
        #expect(summary.tokenTypes == TokenTypeTotals(inputTokens: 40, outputTokens: 20, cacheReadTokens: 0, cacheCreationTokens: 40, reasoningTokens: 50))
        let overview = CostOverview(histories: [alpha, beta], now: Self.now, days: 7)
        #expect(overview.tokenTypes == TokenTypeTotals(inputTokens: 40, outputTokens: 22, cacheReadTokens: 3, cacheCreationTokens: 40, reasoningTokens: 55))
        #expect(overview.totalTokens == 1)
    }

    @Test func partlyMissingTypesRemainNilAcrossProviders() {
        let alpha = CostRangeTests.history(rows: [CostDay(date: "2026-11-16", inputTokens: 0, totalCost: 0)])
        let beta = CostRangeTests.history("beta", rows: [CostDay(date: "2026-11-16", totalCost: 0)])
        let overview = CostOverview(histories: [alpha, beta], now: Self.now)
        #expect(overview.tokenTypes == TokenTypeTotals(inputTokens: 0))
    }

    static func rankedHistory(_ name: String, cost: Double, tokens: Int) -> CostHistory {
        CostRangeTests.history(name, rows: [CostDay(
            date: "2026-11-16", totalTokens: tokens, totalCost: cost,
            modelBreakdowns: [ModelCost(modelName: name, cost: cost, totalTokens: tokens)]
        )])
    }

    @Test func tokenOrderingUsesCostThenNameForTies() throws {
        let histories = [Self.rankedHistory("z", cost: 100, tokens: 0),
                         Self.rankedHistory("c", cost: 1, tokens: 100),
                         Self.rankedHistory("b", cost: 2, tokens: 100),
                         Self.rankedHistory("a", cost: 2, tokens: 100),
                         Self.rankedHistory("free", cost: 0, tokens: 200)]
        let overview = CostOverview(histories: histories, now: Self.now)
        #expect(overview.providers.map(\.provider) == ["z", "a", "b", "c", "free"])
        #expect(overview.models.map(\.modelName) == ["z", "a", "b", "c", "free"])
        #expect(overview.providers(orderedBy: .tokens).map(\.provider) == ["free", "a", "b", "c", "z"])
        #expect(overview.models(orderedBy: .tokens).map(\.modelName) == ["free", "a", "b", "c", "z"])
        #expect(overview.topDriver(for: .tokens)?.modelName == "free")
        #expect(overview.topDriver(for: .cost) == overview.topDriver)
        #expect(overview.providers(orderedBy: .cost) == overview.providers)
        #expect(overview.models(orderedBy: .cost) == overview.models)
        #expect(overview == CostOverview(histories: histories, now: Self.now))
        let free = try #require(overview.providers.first { $0.provider == "free" })
        #expect(free.share == 0)
        #expect(free.tokenShare == 0.4)
        #expect(overview.models.first { $0.modelName == "free" }?.tokenShare == 0.4)
        #expect(overview.providers.reduce(0) { $0 + $1.tokenShare } == 1)
        #expect(overview.models.reduce(0) { $0 + $1.tokenShare } == 1)
        let models = histories.compactMap { $0.cost.daily.first?.modelBreakdowns.first }
        let history = CostRangeTests.history(rows: [CostDay(date: "2026-11-16", modelBreakdowns: models)])
        let summary = ProviderCostSummary(history, now: Self.now)
        #expect(summary.models(orderedBy: .tokens).map(\.modelName) == ["free", "a", "b", "c", "z"])
        #expect(summary.topModel(for: .tokens)?.modelName == "free")
        #expect(summary.topModel(for: .cost) == summary.topModel)
    }

    @Test func zeroTotalsHaveZeroSharesAndNoDriver() {
        let history = Self.rankedHistory("zero", cost: 0, tokens: 0)
        let overview = CostOverview(histories: [history], now: Self.now)
        #expect(overview.providers.first?.share == 0)
        #expect(overview.providers.first?.tokenShare == 0)
        #expect(overview.models.first?.share == 0)
        #expect(overview.models.first?.tokenShare == 0)
        #expect(overview.topDriver == nil)
        #expect(overview.topDriver(for: .tokens) == nil)
        let summary = ProviderCostSummary(history, now: Self.now)
        #expect(summary.topModel(for: .tokens) == nil)
        let priced = Self.rankedHistory("priced", cost: 1, tokens: 0)
        #expect(CostOverview(histories: [priced], now: Self.now).topDriver(for: .tokens) == nil)
    }
}
