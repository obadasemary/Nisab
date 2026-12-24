import Foundation
import Testing
@testable import NisabCore

@Suite struct ShareSnapshotPrivacyTests {
    static let orgSentinel = "Example Org Sentinel"
    static let piError = "Pi history unavailable"
    static let poisonedModels: Set<String> = ["/Users/example/projects/a", "user@example.com", "gpt-5-example-org"]

    static func poisonedUsage() throws -> UsageSnapshot {
        let raw = try JSONSerialization.jsonObject(with: Fixture.data("usage-provider-failure-synthetic.json"))
        var elements = try #require(raw as? [[String: Any]])
        let index = try #require(elements.firstIndex { $0["provider"] as? String == "claude" })
        var usage = try #require(elements[index]["usage"] as? [String: Any])
        var identity = try #require(usage["identity"] as? [String: Any])
        identity["accountOrganization"] = orgSentinel
        identity["loginMethod"] = identity["accountEmail"]
        usage["identity"] = identity
        elements[index]["usage"] = usage
        elements.append(["provider": "user@example.com"])
        let data = try JSONSerialization.data(withJSONObject: elements)
        return try UsageSnapshot(generatedAt: ShareSnapshotTests.now, cliVersion: "0.0.0", macName: ShareSnapshotTests.macName, usageJSON: data)
    }

    static func poisonedHistories() throws -> [CostHistory] {
        let fixture = try CostOverviewTests.fixtureHistories()
        let extra = poisonedModels.sorted().map { ModelCost(modelName: $0, cost: 500, totalTokens: 1000) }
        let histories = fixture.map { history in
            guard history.provider == "claude" else { return history }
            let days = history.cost.daily.map { day in
                guard day.date == "2026-11-16" else { return day }
                return CostDay(
                    date: day.date,
                    inputTokens: day.inputTokens,
                    outputTokens: day.outputTokens,
                    cacheReadTokens: day.cacheReadTokens,
                    cacheCreationTokens: day.cacheCreationTokens,
                    reasoningTokens: day.reasoningTokens,
                    totalTokens: day.totalTokens,
                    totalCost: day.totalCost,
                    incompleteRequestCount: day.incompleteRequestCount,
                    modelBreakdowns: day.modelBreakdowns + extra
                )
            }
            return ShareSnapshotTests.rebuilt(history, daily: days)
        }
        let captured = ProviderCostSummaryTests.capturedAt
        let pi = ProviderCost(provider: "pi", updatedAt: captured, daily: [], error: piError)
        return histories + [CostHistory(cost: pi, capturedAt: captured, timeZone: .gmt)]
    }

    static func strings(in value: Any) -> [String] {
        switch value {
        case let text as String: [text]
        case let object as [String: Any]: object.flatMap { [$0.key] + strings(in: $0.value) }
        case let array as [Any]: array.flatMap { strings(in: $0) }
        default: []
        }
    }

    @Test func modelNamingTheAccountIsHidden() throws {
        let usage = try ShareSnapshotTests.identityUsage([("claude", ["accountOrganization": "acme-9", "loginMethod": "Pro"])])
        let day = ShareSnapshotTests.modelDay([("acme-9-coder", 5), ("ft:gpt-5:acme", 4), ("claude-opus-5-5", 3)])
        let share = try ShareSnapshotTests.make(snapshot: usage, histories: [CostOverviewTests.simple(provider: "claude", days: [day])])
        #expect(share.topModels.map(\.name) == ["claude-opus-5-5"])
        #expect(share.hasHiddenModels)
    }

    @Test func planOnAProviderWithAnErrorIsDropped() throws {
        let raw = try JSONSerialization.jsonObject(with: Fixture.data("usage-provider-failure-synthetic.json"))
        var elements = try #require(raw as? [[String: Any]])
        let index = try #require(elements.firstIndex { $0["provider"] as? String == "claude" })
        elements[index]["error"] = ["code": 1, "kind": "provider", "message": "Session expired"]
        var usage = try #require(elements[index]["usage"] as? [String: Any])
        usage["identity"] = ["accountEmail": "user@example.com", "loginMethod": "Pro"]
        elements[index]["usage"] = usage
        let data = try JSONSerialization.data(withJSONObject: elements)
        let snapshot = try UsageSnapshot(generatedAt: ShareSnapshotTests.now, cliVersion: "0.0.0", macName: ShareSnapshotTests.macName, usageJSON: data)
        let decoded = try #require(snapshot.providers.first { $0.provider == "claude" })
        try #require(decoded.error != nil)
        let share = try ShareSnapshotTests.make(snapshot: snapshot, histories: CostOverviewTests.fixtureHistories())
        let row = try #require(share.subscriptions.first { $0.providerKey == "claude" })
        #expect(row.plan == nil)
    }

    @Test func staleDataKeepsItsOwnDate() throws {
        let stale = try ShareSnapshotTests.date("2026-11-12T18:00:00Z")
        let histories = try CostOverviewTests.fixtureHistories().map { ShareSnapshotTests.rebuilt($0, updatedAt: stale, capturedAt: stale) }
        let share = try ShareSnapshotTests.make(snapshot: nil, histories: histories, now: ShareSnapshotTests.date("2026-11-16T20:00:00Z"))
        #expect(share.dataThroughText == "Nov 12, 2026")
    }

    @Test func staleProviderIsPartial() throws {
        let stale = try ShareSnapshotTests.date("2026-11-10T18:00:00Z")
        let histories = try CostOverviewTests.fixtureHistories().map {
            $0.provider == "codex" ? ShareSnapshotTests.rebuilt($0, updatedAt: stale, capturedAt: stale) : $0
        }
        let share = try ShareSnapshotTests.make(snapshot: ShareSnapshotTests.usage(), histories: histories)
        let codex = try #require(share.subscriptions.first { $0.providerKey == "codex" })
        #expect(codex.isPartial)
        #expect(codex.detail.hasPrefix("~"))
        #expect(share.isPartial)
        #expect(share.spendText.hasPrefix("~"))
        #expect(share.dataThroughDay == "2026-11-16")
    }

    @Test func staleCleanProviderMakesTheHeroPartial() throws {
        let stale = try ShareSnapshotTests.date("2026-11-10T18:00:00Z")
        let all = try ProviderCostSummaryTests.histories()
        let claude = try #require(all["claude"])
        let cursor = try ShareSnapshotTests.rebuilt(#require(all["cursor"]), updatedAt: stale, capturedAt: stale)
        let share = try ShareSnapshotTests.make(snapshot: nil, histories: [claude, cursor])
        let cursorRow = try #require(share.subscriptions.first { $0.providerKey == "cursor" })
        let claudeRow = try #require(share.subscriptions.first { $0.providerKey == "claude" })
        #expect(cursorRow.isPartial)
        #expect(cursorRow.detail == "~30.0K · ~$1.50")
        #expect(!claudeRow.isPartial)
        #expect(claudeRow.detail == "30.0M · $300.00")
        #expect(share.isPartial)
        #expect(share.spendText == "~$301.50")
        #expect(share.tokensText.hasPrefix("~"))
    }

    @Test func planDropsTheProviderName() throws {
        let usage = try ShareSnapshotTests.identityUsage([
            ("claude", ["loginMethod": "claude"]),
            ("cursor", ["loginMethod": "CURSOR  Pro Plus"]),
            ("codex", ["loginMethod": "Codexian"])
        ])
        let share = try ShareSnapshotTests.make(snapshot: usage, histories: CostOverviewTests.fixtureHistories())
        let plans = Dictionary(uniqueKeysWithValues: share.subscriptions.map { ($0.providerKey, $0.plan) })
        #expect(plans["claude"] == .some(nil))
        let punctuated = try Self.plans([("claude", ["loginMethod": "Claude - Pro"]), ("cursor", ["loginMethod": "Cursor (Team)"])])
        #expect(punctuated["claude"] == "Pro")
        #expect(punctuated["cursor"] == "Team")
        #expect(plans["cursor"] == "Pro Plus")
        #expect(plans["codex"] == "Codexian")
    }

    static func plans(_ entries: [(provider: String, identity: [String: String])]) throws -> [String: String?] {
        let usage = try ShareSnapshotTests.identityUsage(entries)
        let share = try ShareSnapshotTests.make(snapshot: usage, histories: CostOverviewTests.fixtureHistories())
        return Dictionary(uniqueKeysWithValues: share.subscriptions.map { ($0.providerKey, $0.plan) })
    }

    @Test func planNamingItsOwnAccountIsHidden() throws {
        let plans = try Self.plans([
            ("claude", ["accountOrganization": "Acme", "loginMethod": "Acme Team"]),
            ("codex", ["loginMethod": "plus"])
        ])
        #expect(plans["claude"] == .some(nil))
        #expect(plans["codex"] == "plus")
    }

    @Test func planNamingAnotherProvidersAccountIsHidden() throws {
        let plans = try Self.plans([
            ("claude", ["accountOrganization": "Acme", "loginMethod": "Pro"]),
            ("cursor", ["loginMethod": "Acme Team"])
        ])
        #expect(plans["cursor"] == .some(nil))
        #expect(plans["claude"] == "Pro")
    }

    @Test func costOnlyProviderHasNoPlan() throws {
        let share = try ShareSnapshotTests.make(snapshot: nil, histories: CostOverviewTests.fixtureHistories())
        #expect(share.subscriptions.count == 3)
        #expect(share.subscriptions.allSatisfy { $0.plan == nil })
    }

    @Test func nonUSDProviderIsExcludedAndMarked() throws {
        let histories = try CostOverviewTests.fixtureHistories().map {
            $0.provider == "cursor" ? ShareSnapshotTests.rebuilt($0, currencyCode: "EUR") : $0
        }
        let share = try ShareSnapshotTests.make(snapshot: ShareSnapshotTests.usage(), histories: histories)
        let cursor = try #require(share.subscriptions.first { $0.providerKey == "cursor" })
        #expect(cursor.detail == "Not in USD")
        #expect(cursor.plan == "Pro")
        #expect(!cursor.isPartial)
        #expect(cursor.tokens == nil)
        #expect(cursor.cost == nil)
        #expect(abs(share.totalCost - 306) < 1e-9)
        #expect(share.isPartial)
        #expect(abs(share.subscriptions.compactMap(\.cost).reduce(0, +) - share.totalCost) < 1e-9)
        #expect(share.subscriptions.compactMap(\.tokens).reduce(0, +) == share.totalTokens)
    }

    @Test func nothingPrivateLeaks() throws {
        let usage = try Self.poisonedUsage()
        let histories = try Self.poisonedHistories()
        let emails = usage.providers.compactMap { $0.identity?.accountEmail }.filter { !$0.isEmpty }
        let claude = try #require(usage.providers.first { $0.provider == "claude" })
        let codex = try #require(usage.providers.first { $0.provider == "codex" })
        let codexError = try #require(codex.error)
        try #require(!emails.isEmpty)
        try #require(claude.identity?.accountOrganization == Self.orgSentinel)
        try #require(claude.identity?.loginMethod == claude.identity?.accountEmail)
        try #require(!codexError.isEmpty)
        try #require(usage.providers.contains { $0.provider == "user@example.com" })
        let overview = CostOverview(histories: histories, now: ShareSnapshotTests.now)
        try #require(Set(overview.models.prefix(3).map(\.modelName)) == Self.poisonedModels)

        let share = try ShareSnapshotTests.make(snapshot: usage, histories: histories)
        #expect(share.hasHiddenModels)

        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(share))
        let collected = Self.strings(in: json)
        try #require(collected.contains("Claude"))
        let forbidden = emails + [Self.orgSentinel, codexError, Self.piError, ShareSnapshotTests.macName, "/Users/", "@"]
        for text in collected {
            for secret in forbidden {
                #expect(!text.contains(secret), "\(text) leaks \(secret)")
            }
        }
        #expect(share.subscriptions.map(\.providerKey).contains("other"))
        #expect(!share.subscriptions.map(\.providerKey).contains("user@example.com"))
    }
}
