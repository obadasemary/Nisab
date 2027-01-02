import CloudKit
import Foundation
import NisabCore
import SwiftData
import Synchronization
import Testing
@testable import Nisab

private final class CostBundleToken {}

@MainActor
@Suite struct CostRepositoryTests {
    private let container: ModelContainer
    private let directory: URL
    private let capture = Date(timeIntervalSince1970: 1_793_000_000)

    init() throws {
        container = try ModelContainer(
            for: CachedSnapshot.self, CachedHeartbeat.self, CachedCostHistory.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("cost-tests-\(UUID().uuidString)")
    }

    private var context: ModelContext { container.mainContext }

    private func history(_ provider: String, at date: Date) throws -> CostHistory {
        let bundle = Bundle(for: CostBundleToken.self)
        let url = try #require(bundle.url(forResource: "cost-synthetic-365", withExtension: "json"))
        let costs = try CodexBarCostDecoder.decode(Data(contentsOf: url))
        let cost = try #require(costs.first { $0.provider == provider })
        return CostHistory(cost: cost, capturedAt: date, timeZone: try #require(TimeZone(identifier: "UTC")))
    }

    private func record(_ history: CostHistory, schemaVersion: Int? = nil) throws -> CKRecord {
        let url = try CloudRecords.writeCostAsset(history, in: directory)
        let record = CloudRecords.record(history, assetURL: url)
        if let schemaVersion { record["schemaVersion"] = schemaVersion }
        return record
    }

    private func seedCache(_ history: CostHistory) throws {
        context.insert(try CachedCostHistory(history))
        try context.save()
    }

    @Test func loadsCacheBeforeNetwork() throws {
        try seedCache(history("claude", at: capture))
        let store = FakeCloudStore()

        let repository = CostRepository(store: store, context: context)

        #expect(repository.histories["claude"]?.capturedAt == capture)
        #expect(store.fetchCount == 0)
    }

    @Test func refreshMirrorsRecords() async throws {
        let store = FakeCloudStore()
        store.seed(try record(history("claude", at: capture)))
        store.seed(try record(history("codex", at: capture)))
        let repository = CostRepository(store: store, context: context, now: { capture })

        await repository.refresh(providers: ["claude", "codex", "cursor"])

        #expect(repository.histories.count == 2)
        #expect(try context.fetchCount(FetchDescriptor<CachedCostHistory>()) == 2)
        #expect(repository.errorMessage == nil)
        #expect(repository.lastFetchAt == capture)
        #expect(repository.histories(order: ["codex", "claude"]).map(\.provider) == ["codex", "claude"])
        #expect(repository.histories(order: []).map(\.provider) == ["claude", "codex"])
    }

    @Test func missingRecordKeepsCache() async throws {
        try seedCache(history("cursor", at: capture))
        let repository = CostRepository(store: FakeCloudStore(), context: context)

        await repository.refresh(providers: ["cursor"])

        #expect(repository.histories["cursor"] != nil)
        #expect(try context.fetchCount(FetchDescriptor<CachedCostHistory>()) == 1)
    }

    @Test func olderRecordDoesNotReplaceNewerCache() async throws {
        try seedCache(history("claude", at: capture))
        let store = FakeCloudStore()
        store.seed(try record(history("claude", at: capture.addingTimeInterval(-3600))))
        let repository = CostRepository(store: store, context: context)

        await repository.refresh(providers: ["claude"])

        #expect(repository.histories["claude"]?.capturedAt == capture)
        #expect(try context.fetch(FetchDescriptor<CachedCostHistory>()).first?.capturedAt == capture)
    }

    @Test func newerRecordReplacesCache() async throws {
        try seedCache(history("claude", at: capture))
        let newer = capture.addingTimeInterval(3600)
        let store = FakeCloudStore()
        store.seed(try record(history("claude", at: newer)))
        let repository = CostRepository(store: store, context: context)

        await repository.refresh(providers: ["claude"])

        #expect(repository.histories["claude"]?.capturedAt == newer)
        #expect(try context.fetchCount(FetchDescriptor<CachedCostHistory>()) == 1)
    }

    @Test func refreshIsThrottled() async throws {
        let store = FakeCloudStore()
        store.seed(try record(history("claude", at: capture)))
        let offset = Mutex<TimeInterval>(0)
        let capture = capture
        let repository = CostRepository(store: store, context: context, now: { capture.addingTimeInterval(offset.withLock { $0 }) })

        await repository.refresh(providers: ["claude"])
        #expect(store.fetchCount == 1)
        offset.withLock { $0 = 299 }
        await repository.refresh(providers: ["claude"])
        #expect(store.fetchCount == 1)
        offset.withLock { $0 = 300 }
        await repository.refresh(providers: ["claude"])
        #expect(store.fetchCount == 2)
        await repository.refresh(providers: ["claude"], force: true)
        #expect(store.fetchCount == 3)
    }

    @Test(.comparesWithEnglish) func unreadableRecordSetsErrorAndKeepsOthers() async throws {
        let store = FakeCloudStore()
        store.seed(try record(history("claude", at: capture)))
        store.seed(try record(history("codex", at: capture), schemaVersion: 99))
        let repository = CostRepository(store: store, context: context)

        await repository.refresh(providers: ["claude", "codex"])

        #expect(repository.errorMessage == "Update Nisab on this device to read data from this Mac.")
        #expect(repository.histories["claude"] != nil)
        #expect(repository.histories["codex"] == nil)
    }

    @Test func notAuthenticatedKeepsCache() async throws {
        try seedCache(history("claude", at: capture))
        let store = FakeCloudStore()
        store.failFetches(with: CKError(.notAuthenticated))
        let repository = CostRepository(store: store, context: context)

        await repository.refresh(providers: ["claude"])

        #expect(repository.histories["claude"] != nil)
        #expect(repository.errorMessage == SnapshotRepository.notAuthenticatedMessage)
        #expect(repository.lastFetchAt == nil)
    }

    @Test func overlappingRefreshFetchesOnce() async throws {
        let store = FakeCloudStore()
        store.seed(try record(history("claude", at: capture)))
        store.holdFetches()
        let repository = CostRepository(store: store, context: context)

        let first = Task { await repository.refresh(providers: ["claude"], force: true) }
        while !repository.isRefreshing { await Task.yield() }
        await repository.refresh(providers: ["claude"], force: true)
        store.releaseFetches()
        await first.value

        #expect(store.fetchCount == 1)
        #expect(repository.isRefreshing == false)
    }

    @Test func staleMessageAfterTwoMissedCycles() throws {
        try seedCache(history("claude", at: capture))
        let repository = CostRepository(store: FakeCloudStore(), context: context)

        #expect(repository.staleMessage(order: ["claude"], now: capture.addingTimeInterval(7801)) != nil)
        #expect(repository.staleMessage(order: ["claude"], now: capture.addingTimeInterval(3600)) == nil)
    }

    @Test func summaryAndOverviewUseCachedHistories() throws {
        try seedCache(history("claude", at: capture))
        let repository = CostRepository(store: FakeCloudStore(), context: context)

        #expect(repository.summary(for: "claude", now: capture)?.provider == "claude")
        #expect(repository.summary(for: "codex", now: capture) == nil)
        #expect(repository.overview(order: ["claude"], now: capture).isEmpty == false)
    }

    @Test func duplicateOrderReturnsEachHistoryOnce() throws {
        try seedCache(history("claude", at: capture))
        try seedCache(history("codex", at: capture))
        let repository = CostRepository(store: FakeCloudStore(), context: context)

        #expect(repository.histories(order: ["claude", "claude"]).map(\.provider) == ["claude"])
        #expect(repository.histories(order: ["codex", "claude", "codex"]).map(\.provider) == ["codex", "claude"])
        #expect(repository.overview(order: ["claude", "claude"], now: capture) == repository.overview(order: ["claude"], now: capture))
    }

    @Test func clearCacheRemovesRows() throws {
        try seedCache(history("claude", at: capture))
        let repository = CostRepository(store: FakeCloudStore(), context: context)

        repository.clearCache()

        #expect(repository.histories.isEmpty)
        #expect(try context.fetchCount(FetchDescriptor<CachedCostHistory>()) == 0)
    }

    @Test func laterFailureAfterSuccessfulFetchStillThrottles() async throws {
        let store = FakeCloudStore()
        store.seed(try record(history("claude", at: capture)))
        store.failFetch(recordName: "cost-codex", with: CKError(.networkFailure))
        let capture = capture
        let repository = CostRepository(store: store, context: context, now: { capture })

        await repository.refresh(providers: ["claude", "codex"])

        #expect(repository.lastFetchAt == capture)
        #expect(repository.errorMessage != nil)
        #expect(repository.histories["claude"] != nil)
        #expect(store.fetchCount == 2)
        await repository.refresh(providers: ["claude", "codex"])
        #expect(store.fetchCount == 2)
    }

    @Test func firstFetchFailureLeavesLastFetchUnchanged() async throws {
        let store = FakeCloudStore()
        store.seed(try record(history("codex", at: capture)))
        store.failFetch(recordName: "cost-claude", with: CKError(.networkFailure))
        let repository = CostRepository(store: store, context: context)

        await repository.refresh(providers: ["claude", "codex"])

        #expect(repository.lastFetchAt == nil)
        #expect(repository.errorMessage != nil)
        #expect(store.fetchCount == 1)
    }

    @Test func cancellationKeepsPreviousMessageAndCache() async throws {
        try seedCache(history("claude", at: capture))
        let store = FakeCloudStore()
        store.failFetches(with: CKError(.notAuthenticated))
        let repository = CostRepository(store: store, context: context)
        await repository.refresh(providers: ["claude"], force: true)
        let previous = repository.errorMessage
        #expect(previous == SnapshotRepository.notAuthenticatedMessage)

        store.failFetches(with: CancellationError())
        await repository.refresh(providers: ["claude"], force: true)

        #expect(repository.errorMessage == previous)
        #expect(repository.histories["claude"] != nil)
        #expect(repository.lastFetchAt == nil)

        store.failFetches(with: CKError(.operationCancelled))
        await repository.refresh(providers: ["claude"], force: true)

        #expect(repository.errorMessage == previous)
        #expect(repository.histories["claude"] != nil)
    }

    @Test func clearCacheDuringRefreshDiscardsTheFetch() async throws {
        let store = FakeCloudStore()
        store.seed(try record(history("claude", at: capture)))
        store.holdFetches()
        let repository = CostRepository(store: store, context: context, now: { capture })

        let refresh = Task { await repository.refresh(providers: ["claude"], force: true) }
        while store.fetchCount == 0 { await Task.yield() }
        repository.clearCache()
        store.releaseFetches()
        await refresh.value

        #expect(repository.histories.isEmpty)
        #expect(repository.lastFetchAt == nil)
        #expect(repository.errorMessage == nil)
        #expect(try context.fetchCount(FetchDescriptor<CachedCostHistory>()) == 0)
        #expect(repository.isRefreshing == false)
    }

    @Test func failedFetchAfterClearCacheLeavesNoError() async throws {
        let store = FakeCloudStore()
        store.holdFetches()
        let repository = CostRepository(store: store, context: context, now: { capture })

        let refresh = Task { await repository.refresh(providers: ["claude"], force: true) }
        while store.fetchCount == 0 { await Task.yield() }
        store.failFetches(with: CKError(.networkFailure))
        repository.clearCache()
        store.releaseFetches()
        await refresh.value

        #expect(repository.errorMessage == nil)
        #expect(repository.lastFetchAt == nil)
    }

    @Test func forcedRefreshAfterClearCacheRunsOnceTheFetchEnds() async throws {
        let store = FakeCloudStore()
        store.seed(try record(history("claude", at: capture)))
        store.holdFetches()
        let repository = CostRepository(store: store, context: context, now: { capture })

        let refresh = Task { await repository.refresh(providers: ["claude"], force: true) }
        while store.fetchCount == 0 { await Task.yield() }
        repository.clearCache()
        await repository.refresh(providers: ["claude"], force: true)
        store.releaseFetches()
        await refresh.value

        #expect(store.fetchCount == 2)
        #expect(repository.histories["claude"] != nil)
        #expect(try context.fetchCount(FetchDescriptor<CachedCostHistory>()) == 1)
        #expect(repository.isRefreshing == false)
    }

    @Test(.comparesWithEnglish) func namedStaleMessageListsOnlyStaleProviders() throws {
        try seedCache(history("cursor", at: capture))
        try seedCache(history("claude", at: capture.addingTimeInterval(7000)))
        let repository = CostRepository(store: FakeCloudStore(), context: context)
        let now = capture.addingTimeInterval(7801)

        let message = try #require(repository.namedStaleMessage(order: ["claude", "cursor"], now: now))

        #expect(message.hasPrefix("Cursor: Cost data from "))
        #expect(repository.namedStaleMessage(order: ["claude"], now: now) == nil)
    }

}

extension CostRepositoryTests {
    @Test func aFutureRecordIsReplaced() async throws {
        try seedCache(history("claude", at: capture.addingTimeInterval(7200)))
        let store = FakeCloudStore()
        store.seed(try record(history("claude", at: capture)))
        let repository = CostRepository(store: store, context: context, now: { capture })

        await repository.refresh(providers: ["claude"])

        #expect(repository.histories["claude"]?.capturedAt == capture)
        let rows = try context.fetch(FetchDescriptor<CachedCostHistory>())
        #expect(rows.map(\.capturedAt) == [capture])
    }
}
