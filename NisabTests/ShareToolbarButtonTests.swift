import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

private final class ShareToolbarBundleToken {}

@Suite @MainActor struct ShareToolbarButtonTests {
    private let container: ModelContainer
    private let now = Date(timeIntervalSince1970: 1_794_859_200)
    private let capture = Date(timeIntervalSince1970: 1_794_852_000)
    private let utc = TimeZone(identifier: "UTC") ?? .gmt

    init() throws {
        container = try ModelContainer(
            for: CachedSnapshot.self, CachedHeartbeat.self, CachedCostHistory.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private var context: ModelContext { container.mainContext }
    private var bundle: Bundle { Bundle(for: ShareToolbarBundleToken.self) }

    private func seededCosts(_ providers: Set<String> = ["claude", "codex", "cursor"]) throws -> CostRepository {
        let url = try #require(bundle.url(forResource: "cost-synthetic-365", withExtension: "json"))
        let costs = try CodexBarCostDecoder.decode(Data(contentsOf: url))
        for cost in costs where providers.contains(cost.provider) {
            context.insert(try CachedCostHistory(CostHistory(cost: cost, capturedAt: capture, timeZone: utc)))
        }
        try context.save()
        return CostRepository(store: FakeCloudStore(), context: context)
    }

    private func claudeOnlyUsage(copies: Int = 1) throws -> UsageSnapshot {
        let url = try #require(bundle.url(forResource: "usage-2026-10-28", withExtension: "json"))
        let entries = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [[String: Any]])
        let claude = entries.filter { $0["provider"] as? String == "claude" }
        #expect(claude.count == 1)
        let json = try JSONSerialization.data(withJSONObject: Array(repeating: claude, count: copies).flatMap { $0 })
        return try UsageSnapshot(generatedAt: capture, cliVersion: "0.0.0", macName: "Example-Mac", usageJSON: json)
    }

    @Test func nothingToShareWithoutCostData() {
        let costs = CostRepository(store: FakeCloudStore(), context: context)

        #expect(ShareToolbarButton.shareSnapshot(snapshot: nil, costs: costs, now: now) == nil)
    }

    @Test func sharesCachedCostData() throws {
        let costs = try seededCosts()

        let share = try #require(ShareToolbarButton.shareSnapshot(snapshot: nil, costs: costs, now: now))

        #expect(share.subscriptions.count == 3)
    }

    @Test func matchesTheCostTabSelection() throws {
        let costs = try seededCosts()
        let usage = try claudeOnlyUsage()

        let share = try #require(ShareToolbarButton.shareSnapshot(snapshot: usage, costs: costs, now: now))

        #expect(share.subscriptions.map(\.providerKey) == ["claude"])
        #expect(share.totalCost == costs.overview(order: ["claude"], now: now).totalCost)
    }

    @Test func disabledWhenSnapshotProvidersHaveNoCosts() throws {
        let costs = try seededCosts(["codex", "cursor"])
        let usage = try claudeOnlyUsage()

        #expect(costs.histories.count == 2)
        #expect(ShareToolbarButton.shareSnapshot(snapshot: usage, costs: costs, now: now) == nil)
    }

    @Test func duplicatedProviderCountsOnce() throws {
        let costs = try seededCosts()
        let usage = try claudeOnlyUsage(copies: 2)

        let share = try #require(ShareToolbarButton.shareSnapshot(snapshot: usage, costs: costs, now: now))

        let row = try #require(share.subscriptions.first)
        let cost = try #require(row.cost)
        #expect(share.subscriptions.count == 1)
        #expect(abs(share.totalCost - cost) < 1e-9)
        #expect(share.totalTokens == row.tokens)
    }

    @Test(.comparesWithEnglish, arguments: CostRange.allCases)
    func shareUsesSelectedRange(range: CostRange) throws {
        let costs = try seededCosts()
        let share = try #require(ShareToolbarButton.shareSnapshot(snapshot: nil, costs: costs, now: now, range: range))
        let histories = costs.histories(order: [])
        let overview = CostOverview(histories: histories, now: now, days: range.effective(histories: histories).days)
        #expect(share.totalCost == overview.totalCost)
        #expect(share.totalTokens == overview.totalTokens)
        if range == .today { #expect(share.rangeText == "Today") }
    }

    @Test(.comparesWithEnglish) func sharesTheSampleWithItsMark() throws {
        let session = try AppSession.demo(now: now)

        let image = try #require(ShareToolbarButton.shareImage(session: session, date: now.addingTimeInterval(86_400), range: .month, colorScheme: .light))

        #expect(image.isSample)
        #expect(image.snapshot.subscriptions.map(\.providerKey).sorted() == ["claude", "codex", "cursor"])
        #expect(image.snapshot == ShareToolbarButton.shareSnapshot(snapshot: session.repository.snapshot, costs: session.costs, now: now))
        #expect(image.previewTitle == "Sample data")
    }

    @Test func sharesRealDataWithoutTheMark() throws {
        let sample = try AppSession.demo(now: now)
        let live = AppSession(
            container: sample.container, repository: sample.repository, costs: sample.costs, history: sample.history,
            alerts: sample.alerts, budget: sample.budget, permission: sample.permission, remote: sample.remote, follow: sample.follow,
            sampleDate: nil
        )

        let image = try #require(ShareToolbarButton.shareImage(session: live, date: now, range: .month, colorScheme: .light))

        #expect(!image.isSample)
        #expect(image.previewTitle == image.snapshot.previewTitle)
    }
}
