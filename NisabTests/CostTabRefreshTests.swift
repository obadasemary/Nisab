import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

private final class CostTabRefreshBundleToken {}

@MainActor
@Suite struct CostTabRefreshTests {
    private let container: ModelContainer
    private let directory: URL
    private let capture = Date(timeIntervalSince1970: 1_793_000_000)

    init() throws {
        container = try ModelContainer(
            for: CachedSnapshot.self, CachedHeartbeat.self, CachedCostHistory.self, CachedProviderReading.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("cost-tab-tests-\(UUID().uuidString)")
    }

    private func fixture(_ name: String) throws -> Data {
        let bundle = Bundle(for: CostTabRefreshBundleToken.self)
        return try Data(contentsOf: try #require(bundle.url(forResource: name, withExtension: "json")))
    }

    @Test func costTabLoadsTheSnapshotItNeeds() async throws {
        let context = container.mainContext
        let snapshot = try UsageSnapshot(generatedAt: capture, cliVersion: "0.14.0", macName: "Studio", usageJSON: fixture("usage-2026-10-28"))
        let cost = try #require(try CodexBarCostDecoder.decode(fixture("cost-synthetic-365")).first { $0.provider == "claude" })
        let history = CostHistory(cost: cost, capturedAt: capture, timeZone: .gmt)
        let store = FakeCloudStore()
        store.seed(CloudRecords.record(snapshot))
        store.seed(CloudRecords.record(history, assetURL: try CloudRecords.writeCostAsset(history, in: directory)))
        let snapshots = SnapshotRepository(store: store, context: context)
        let capture = capture
        let costs = CostRepository(store: store, context: context, now: { capture })
        #expect(snapshots.snapshot == nil)

        await CostTabRefresh.run(snapshots: snapshots, costs: costs, force: false)

        #expect(snapshots.snapshot != nil)
        #expect(costs.histories["claude"] != nil)
    }
}
