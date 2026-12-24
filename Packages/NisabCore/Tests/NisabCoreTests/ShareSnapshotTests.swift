import Foundation
import Testing
@testable import NisabCore

@Suite struct ShareSnapshotTests {
    static let now = ProviderCostSummaryTests.now
    static let macName = "Example-MacBook"

    static func usage(_ name: String = "usage-2026-10-28.json") throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: now, cliVersion: "0.0.0", macName: macName, usageJSON: Fixture.data(name))
    }

    static func rebuilt(
        _ history: CostHistory,
        currencyCode: String? = nil,
        updatedAt: Date? = nil,
        capturedAt: Date? = nil,
        daily: [CostDay]? = nil
    ) -> CostHistory {
        let cost = history.cost
        let copy = ProviderCost(
            provider: cost.provider,
            source: cost.source,
            updatedAt: updatedAt ?? cost.updatedAt,
            currencyCode: currencyCode ?? cost.currencyCode,
            historyDays: cost.historyDays,
            sessionTokens: cost.sessionTokens,
            sessionCostUSD: cost.sessionCostUSD,
            last30DaysTokens: cost.last30DaysTokens,
            last30DaysCostUSD: cost.last30DaysCostUSD,
            meteredCostUSD: cost.meteredCostUSD,
            provenance: cost.provenance,
            historyCoverageIsEstablished: cost.historyCoverageIsEstablished,
            incompleteRequestCount: cost.incompleteRequestCount,
            totals: cost.totals,
            daily: daily ?? cost.daily,
            error: cost.error
        )
        let zone = TimeZone(identifier: history.timeZoneIdentifier) ?? .gmt
        return CostHistory(cost: copy, capturedAt: capturedAt ?? history.capturedAt, timeZone: zone)
    }

    static func identityUsage(_ entries: [(provider: String, identity: [String: String])]) throws -> UsageSnapshot {
        let elements = entries.map { ["provider": $0.provider, "usage": ["identity": $0.identity]] as [String: Any] }
        let data = try JSONSerialization.data(withJSONObject: elements)
        return try UsageSnapshot(generatedAt: now, cliVersion: "0.0.0", macName: macName, usageJSON: data)
    }

    static func make(snapshot: UsageSnapshot?, histories: [CostHistory], now: Date = now) throws -> ShareSnapshot {
        try #require(ShareSnapshot.make(snapshot: snapshot, histories: histories, now: now))
    }

    static func date(_ text: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: text))
    }

    @Test func heroMatchesCostOverview() throws {
        let share = try Self.make(snapshot: Self.usage(), histories: CostOverviewTests.fixtureHistories())
        #expect(abs(share.totalCost - 307.5) < 1e-9)
        #expect(share.totalTokens == 30_780_000)
        #expect(share.isPartial)
        #expect(share.tokensText == "~30.8M")
        #expect(share.spendText == "~$307.50")
    }

    @Test func heroEqualsSumOfRows() throws {
        let share = try Self.make(snapshot: Self.usage(), histories: CostOverviewTests.fixtureHistories())
        #expect(share.subscriptions.compactMap(\.tokens).reduce(0, +) == share.totalTokens)
        #expect(abs(share.subscriptions.compactMap(\.cost).reduce(0, +) - share.totalCost) < 1e-9)
    }

    @Test func consistentProvidersMatchLast30Fields() throws {
        let all = try ProviderCostSummaryTests.histories()
        let histories = try ["claude", "cursor"].map { try #require(all[$0]) }
        let share = try Self.make(snapshot: nil, histories: histories)
        #expect(abs(share.totalCost - 301.5) < 1e-9)
        #expect(share.totalTokens == 30_030_000)
        #expect(abs(share.totalCost - histories.compactMap(\.cost.last30DaysCostUSD).reduce(0, +)) < 1e-9)
        #expect(share.totalTokens == histories.compactMap(\.cost.last30DaysTokens).reduce(0, +))
        #expect(!share.isPartial)
        #expect(share.spendText == "$301.50")
    }

    @Test func rowsCarryPlansAndFigures() throws {
        let share = try Self.make(snapshot: Self.usage(), histories: CostOverviewTests.fixtureHistories())
        #expect(share.subscriptions.map(\.providerKey) == ["claude", "codex", "cursor"])
        let claude = share.subscriptions[0]
        #expect(claude.name == "Claude")
        #expect(claude.plan == "Max 5x")
        #expect(claude.detail == "30.0M · $300.00")
        #expect(!claude.isPartial)
        let codex = share.subscriptions[1]
        #expect(codex.plan == "plus")
        #expect(codex.isPartial)
        #expect(codex.detail.hasPrefix("750.0K · ~$"))
        #expect(share.subscriptions[2].plan == "Pro")
        #expect(share.subscriptionSummary == "3 subscriptions")
    }

    @Test func topModelsBySpend() throws {
        let share = try Self.make(snapshot: Self.usage(), histories: CostOverviewTests.fixtureHistories())
        #expect(share.topModels.map(\.name) == ["claude-opus-5-5", "claude-haiku-4-5", "gpt-6.1-sol"])
        let first = try #require(share.topModels.first)
        #expect(first.detail == "$240.00")
        #expect(first.providerNames == "Claude")
        #expect(!share.topModels.contains { $0.name == "codex-auto-review" || $0.name == "default" })
        #expect(!share.hasHiddenModels)
        #expect(share.modelsDetail == "Top 3 by spend")
    }

    static func modelDay(_ models: [(String, Double)]) -> CostDay {
        CostDay(
            date: "2026-11-16",
            totalTokens: models.count * 100,
            totalCost: models.reduce(0) { $0 + $1.1 },
            modelBreakdowns: models.map { ModelCost(modelName: $0.0, cost: $0.1, totalTokens: 100) }
        )
    }

    @Test func rejectedModelInsideTopThreeIsHidden() throws {
        let day = Self.modelDay([("claude-opus-5-5", 5), ("/Users/example/x", 4), ("gpt-6.1-sol", 3), ("claude-haiku-4-5", 2), ("gpt-5", 1)])
        let share = try Self.make(snapshot: nil, histories: [CostOverviewTests.simple(provider: "claude", days: [day])])
        #expect(share.topModels.map(\.name) == ["claude-opus-5-5", "gpt-6.1-sol", "claude-haiku-4-5"])
        #expect(share.hasHiddenModels)
        #expect(share.modelsDetail == "Partial")
    }

    @Test func rejectedModelBelowTopThreeIsNotHidden() throws {
        let day = Self.modelDay([("claude-opus-5-5", 5), ("gpt-6.1-sol", 4), ("claude-haiku-4-5", 3), ("/Users/example/x", 2)])
        let share = try Self.make(snapshot: nil, histories: [CostOverviewTests.simple(provider: "claude", days: [day])])
        #expect(share.topModels.count == 3)
        #expect(!share.hasHiddenModels)
        #expect(share.modelsDetail == "Top 3 by spend")
    }

    @Test func onlyHiddenModelsSayNamesAreHidden() throws {
        let day = Self.modelDay([("/Users/example/x", 4), ("default", 2)])
        let share = try Self.make(snapshot: nil, histories: [CostOverviewTests.simple(provider: "claude", days: [day])])
        #expect(share.topModels.isEmpty)
        #expect(share.hasHiddenModels)
        #expect(share.modelsDetail == "Partial")
        #expect(share.modelsEmptyText == "Model names hidden")
    }

    @Test func dataThroughIsTheWindowEnd() throws {
        let share = try Self.make(snapshot: Self.usage(), histories: CostOverviewTests.fixtureHistories())
        #expect(share.dataThroughDay == "2026-11-16")
        #expect(share.dataThroughText == "Nov 16, 2026")
    }

    @Test func dataThroughUsesTheBucketZone() throws {
        let zone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let updated = try Self.date("2026-11-17T05:00:00Z")
        let cost = ProviderCost(provider: "claude", updatedAt: updated, daily: [CostOverviewTests.sharedDay("2026-11-16", cost: 2, tokens: 100)])
        let history = CostHistory(cost: cost, capturedAt: updated, timeZone: zone)
        let share = try Self.make(snapshot: nil, histories: [history], now: updated)
        #expect(share.dataThroughDay == "2026-11-16")
        #expect(share.dataThroughText == "Nov 16, 2026")
    }

    @Test func snapshotOnlyProviderHasNoFigures() throws {
        let claude = try ProviderCostSummaryTests.history("claude")
        let share = try Self.make(snapshot: Self.usage(), histories: [claude])
        #expect(share.subscriptions.map(\.providerKey) == ["claude", "codex", "cursor"])
        for row in share.subscriptions.dropFirst() {
            #expect(row.tokens == nil)
            #expect(row.cost == nil)
            #expect(row.detail == "No cost data")
        }
    }

    @Test func noPricedModelsSaysSo() throws {
        let day = CostDay(date: "2026-11-16", totalTokens: 100, totalCost: 2, modelBreakdowns: [ModelCost(modelName: "free-model-1", cost: 0, totalTokens: 100)])
        let share = try Self.make(snapshot: nil, histories: [CostOverviewTests.simple(provider: "claude", days: [day])])
        #expect(share.topModels.isEmpty)
        #expect(!share.hasHiddenModels)
        #expect(share.modelsDetail == "None priced")
        #expect(share.modelsEmptyText == "No priced model usage since Nov 16")
    }

    @Test func emptyHistoriesShareNothing() throws {
        let usage = try Self.usage()
        #expect(ShareSnapshot.make(snapshot: usage, histories: [], now: Self.now) == nil)
        let euros = try CostOverviewTests.fixtureHistories().map { Self.rebuilt($0, currencyCode: "EUR") }
        #expect(ShareSnapshot.make(snapshot: usage, histories: euros, now: Self.now) == nil)
    }

    @Test func rowsAreCappedOnlyInTheView() throws {
        let histories = [3, 6, 1, 4, 2, 5].map { rank in
            CostOverviewTests.simple(
                provider: "p\(rank)",
                days: [CostOverviewTests.sharedDay("2026-11-16", cost: Double(7 - rank), tokens: 100)]
            )
        }
        let share = try Self.make(snapshot: nil, histories: histories)
        #expect(share.subscriptions.map(\.providerKey) == ["p1", "p2", "p3", "p4", "p5", "p6"])
        #expect(share.subscriptions.map(\.cost) == [6, 5, 4, 3, 2, 1])
    }
}
