import CloudKit
import Foundation
import NisabCore
import SwiftData
import Synchronization
import Testing
@testable import Nisab

private final class HistoryBundleToken {}

final class TestClock: Sendable {
    private let value: Mutex<Date>

    init(_ date: Date) {
        value = Mutex(date)
    }

    var now: Date { value.withLock { $0 } }

    func set(_ date: Date) {
        value.withLock { $0 = date }
    }
}

@MainActor
struct HistoryFixture {
    let container: ModelContainer
    let store = FakeCloudStore()
    let t0 = HistoryFixture.date("2026-10-28T18:00:00Z")
    let clock: TestClock

    init() throws {
        container = try ModelContainer(
            for: CachedHistory.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        clock = TestClock(t0)
    }

    var context: ModelContext { container.mainContext }

    func repository() -> HistoryRepository {
        let clock = clock
        return HistoryRepository(store: store, context: context, now: { clock.now })
    }

    func rowCount() throws -> Int {
        try context.fetchCount(FetchDescriptor<CachedHistory>())
    }

    static func date(_ iso: String) -> Date {
        ISO8601DateFormatter().date(from: iso) ?? .distantPast
    }

    static func claude() throws -> ProviderUsage {
        try fixtureUsage("claude")
    }

    static func fixtureUsage(_ provider: String) throws -> ProviderUsage {
        let bundle = Bundle(for: HistoryBundleToken.self)
        let url = try #require(bundle.url(forResource: "usage-2026-10-28", withExtension: "json"))
        let usage = try #require(CodexBarUsageDecoder.decode(Data(contentsOf: url)).first { $0.provider == provider })
        try #require(usage.error == nil)
        return usage
    }

    static func sessionOnly(resetsAt: String = "2026-10-28T19:10:00Z") throws -> ProviderUsage {
        let json = #"[{"provider": "claude", "usage": {"primary": {"usedPercent": 36, "resetsAt": "\#(resetsAt)", "windowMinutes": 300}}}]"#
        let usage = try #require(CodexBarUsageDecoder.decode(Data(json.utf8)).first)
        try #require(usage.error == nil)
        return usage
    }

    static func point(_ iso: String, provider: String = "claude", session: Double = 10) -> HistoryPoint {
        HistoryPoint(provider: provider, capturedAt: date(iso), sessionUsed: session, weeklyUsed: 20)
    }

    func seed(_ isos: String...) {
        for iso in isos { store.seed(CloudRecords.record(Self.point(iso))) }
    }
}

@MainActor
@Suite struct HistoryRepositoryTests {
    private let fixture: HistoryFixture

    init() throws {
        fixture = try HistoryFixture()
    }

    @Test func refreshMirrorsWindowHistory() async throws {
        let usage = try HistoryFixture.claude()
        let start = try #require(QuotaPace.historyStart(for: usage))
        #expect(start == HistoryFixture.date("2026-10-27T10:00:00Z"))
        fixture.seed("2026-10-28T15:00:00Z", "2026-10-27T12:00:00Z", "2026-10-28T09:00:00Z", "2026-10-26T10:00:00Z")
        let repository = fixture.repository()

        await repository.refresh(usages: [usage])

        let expected = ["2026-10-27T12:00:00Z", "2026-10-28T09:00:00Z", "2026-10-28T15:00:00Z"].map(HistoryFixture.date)
        #expect(repository.points["claude"]?.map(\.capturedAt) == expected)
        #expect(repository.lastFetchAt == fixture.t0)
        #expect(fixture.store.historyCalls == [.init(provider: "claude", newerThan: start.addingTimeInterval(-1))])
        let reloaded = fixture.repository()
        #expect(reloaded.points["claude"]?.map(\.capturedAt) == expected)
    }

    @Test func secondRefreshFetchesOnlyNewerPoints() async throws {
        let usage = try HistoryFixture.claude()
        fixture.seed("2026-10-27T12:00:00Z", "2026-10-28T09:00:00Z", "2026-10-28T15:00:00Z")
        let repository = fixture.repository()
        await repository.refresh(usages: [usage])

        fixture.seed("2026-10-28T17:00:00Z")
        await repository.refresh(usages: [usage], force: true)

        let lastCached = HistoryFixture.date("2026-10-28T15:00:00Z")
        #expect(fixture.store.historyCalls.last == .init(provider: "claude", newerThan: lastCached.addingTimeInterval(-7200)))
        let captures = try #require(repository.points["claude"]).map(\.capturedAt)
        #expect(captures.count == 4)
        #expect(Set(captures).count == 4)
        #expect(captures.last == HistoryFixture.date("2026-10-28T17:00:00Z"))
    }

    @Test func grownWindowRefetchesWholeWindow() async throws {
        let session = try HistoryFixture.sessionOnly()
        let weekly = try HistoryFixture.claude()
        let sessionStart = try #require(QuotaPace.historyStart(for: session))
        let weeklyStart = try #require(QuotaPace.historyStart(for: weekly))
        #expect(sessionStart == HistoryFixture.date("2026-10-28T14:10:00Z"))
        fixture.seed("2026-10-27T12:00:00Z", "2026-10-28T15:00:00Z")
        let repository = fixture.repository()

        await repository.refresh(usages: [session])
        #expect(repository.points["claude"]?.map(\.capturedAt) == [HistoryFixture.date("2026-10-28T15:00:00Z")])

        await repository.refresh(usages: [weekly], force: true)

        #expect(fixture.store.historyCalls.last == .init(provider: "claude", newerThan: weeklyStart.addingTimeInterval(-1)))
        #expect(repository.points["claude"]?.map(\.capturedAt) == ["2026-10-27T12:00:00Z", "2026-10-28T15:00:00Z"].map(HistoryFixture.date))
    }

    @Test func narrowedThenWidenedWindowRefetchesWholeWindow() async throws {
        let weekly = try HistoryFixture.claude()
        let session = try HistoryFixture.sessionOnly()
        let weeklyStart = try #require(QuotaPace.historyStart(for: weekly))
        fixture.seed("2026-10-27T12:00:00Z", "2026-10-28T15:00:00Z")
        let repository = fixture.repository()

        await repository.refresh(usages: [weekly])
        await repository.refresh(usages: [session], force: true)
        #expect(repository.points["claude"]?.count == 1)
        await repository.refresh(usages: [weekly], force: true)

        #expect(fixture.store.historyCalls.last == .init(provider: "claude", newerThan: weeklyStart.addingTimeInterval(-1)))
        #expect(repository.points["claude"]?.map(\.capturedAt) == ["2026-10-27T12:00:00Z", "2026-10-28T15:00:00Z"].map(HistoryFixture.date))
    }

    @Test func smallBackwardJitterStaysIncremental() async throws {
        let session = try HistoryFixture.sessionOnly()
        let jittered = try HistoryFixture.sessionOnly(resetsAt: "2026-10-28T19:00:00Z")
        #expect(QuotaPace.historyStart(for: jittered) == HistoryFixture.date("2026-10-28T14:00:00Z"))
        fixture.seed("2026-10-28T15:00:00Z")
        let repository = fixture.repository()

        await repository.refresh(usages: [session])
        await repository.refresh(usages: [jittered], force: true)

        let lastCached = HistoryFixture.date("2026-10-28T15:00:00Z")
        #expect(fixture.store.historyCalls.last == .init(provider: "claude", newerThan: lastCached.addingTimeInterval(-7200)))
        #expect(repository.points["claude"]?.map(\.capturedAt) == [lastCached])
    }

    @Test func oneProviderFailingKeepsOthersAndLastFetch() async throws {
        fixture.seed("2026-10-28T15:00:00Z")
        fixture.store.failHistory(provider: "codex", with: CKError(.networkUnavailable))
        let repository = fixture.repository()

        await repository.refresh(usages: [try HistoryFixture.claude(), try HistoryFixture.fixtureUsage("codex")])

        #expect(repository.points["claude"]?.count == 1)
        #expect(repository.points["codex"] == nil)
        #expect(repository.lastFetchAt == nil)
        #expect(try fixture.rowCount() == 1)
    }

    @Test func unmappableAndForeignRecordsAreSkipped() async throws {
        let missingCapture = CKRecord(recordType: CloudRecords.History.type, recordID: CKRecord.ID(recordName: "history-claude-2026102811"))
        missingCapture["provider"] = "claude"
        let foreign = CloudRecords.record(HistoryFixture.point("2026-10-28T12:00:00Z", provider: "codex"))
        let tooOld = CloudRecords.record(HistoryFixture.point("2026-10-26T12:00:00Z"))
        let kept = CloudRecords.record(HistoryFixture.point("2026-10-28T13:00:00Z"))
        fixture.store.historyResponse(provider: "claude", records: [missingCapture, foreign, tooOld, kept])
        let repository = fixture.repository()

        await repository.refresh(usages: [try HistoryFixture.claude()])

        #expect(repository.points["claude"]?.map(\.capturedAt) == [HistoryFixture.date("2026-10-28T13:00:00Z")])
        #expect(repository.points["codex"] == nil)
        #expect(repository.lastFetchAt == fixture.t0)
    }

    @Test func throttleSkipsRecentRefresh() async throws {
        let usage = try HistoryFixture.claude()
        let repository = fixture.repository()

        await repository.refresh(usages: [usage])
        fixture.clock.set(fixture.t0.addingTimeInterval(899))
        await repository.refresh(usages: [usage])

        #expect(fixture.store.historyCalls.count == 1)
    }

    @Test func failureKeepsCacheAndAllowsRetry() async throws {
        let usage = try HistoryFixture.claude()
        fixture.seed("2026-10-28T09:00:00Z", "2026-10-28T15:00:00Z")
        let repository = fixture.repository()
        await repository.refresh(usages: [usage])
        let cached = repository.points["claude"]
        #expect(cached?.count == 2)

        fixture.store.failHistory(with: CKError(.networkUnavailable))
        fixture.clock.set(fixture.t0.addingTimeInterval(10))
        await repository.refresh(usages: [usage], force: true)
        #expect(repository.lastFetchAt == fixture.t0)
        #expect(repository.points["claude"] == cached)

        fixture.clock.set(fixture.t0.addingTimeInterval(901))
        await repository.refresh(usages: [usage])
        #expect(fixture.store.historyCalls.count == 3)
        #expect(repository.points["claude"] == cached)
        #expect(repository.lastFetchAt == fixture.t0)
        #expect(try fixture.rowCount() == 1)

        fixture.store.failHistory(with: nil)
        await repository.refresh(usages: [usage])
        #expect(fixture.store.historyCalls.count == 4)
        #expect(repository.lastFetchAt == fixture.t0.addingTimeInterval(901))
    }

    @Test func notAuthenticatedKeepsCacheAndCancellationIsIgnored() async throws {
        let usage = try HistoryFixture.claude()
        fixture.seed("2026-10-28T15:00:00Z")
        let repository = fixture.repository()
        await repository.refresh(usages: [usage])

        for error: any Error in [CKError(.notAuthenticated), CancellationError(), CKError(.operationCancelled)] {
            fixture.store.failHistory(with: error)
            await repository.refresh(usages: [usage], force: true)
            #expect(repository.points["claude"]?.count == 1)
            #expect(repository.lastFetchAt == fixture.t0)
        }
    }

    @Test func providersMissingFromUsagesKeepTheirCache() async throws {
        fixture.context.insert(try CachedHistory(
            provider: "codex",
            coveredFrom: HistoryFixture.date("2026-10-27T00:00:00Z"),
            points: [HistoryFixture.point("2026-10-28T12:00:00Z", provider: "codex")]
        ))
        try fixture.context.save()
        let repository = fixture.repository()

        await repository.refresh(usages: [try HistoryFixture.claude()])

        #expect(repository.points["codex"]?.count == 1)
        #expect(fixture.store.historyCalls.map(\.provider) == ["claude"])
    }

    @Test func unreadableCachedRowIsSkipped() throws {
        let row = try CachedHistory(provider: "claude", coveredFrom: fixture.t0, points: [HistoryFixture.point("2026-10-28T12:00:00Z")])
        row.payload = Data("not json".utf8)
        fixture.context.insert(row)
        try fixture.context.save()

        #expect(fixture.repository().points.isEmpty)
    }

    @Test func emptyRefreshDoesNotThrottle() async throws {
        let repository = fixture.repository()

        await repository.refresh(usages: [], force: true)

        #expect(repository.lastFetchAt == nil)
        #expect(fixture.store.historyCalls.isEmpty)
    }
}

@MainActor
@Suite struct HistoryRepositoryClearTests {
    private let fixture: HistoryFixture

    init() throws {
        fixture = try HistoryFixture()
    }

    @Test func clearCacheDropsHistoryAndOfflineStaysEmpty() async throws {
        let usage = try HistoryFixture.claude()
        fixture.seed("2026-10-28T15:00:00Z")
        let repository = fixture.repository()
        await repository.refresh(usages: [usage])
        #expect(repository.points["claude"]?.count == 1)

        repository.clearCache()
        #expect(repository.points.isEmpty)
        #expect(repository.lastFetchAt == nil)
        #expect(try fixture.rowCount() == 0)

        fixture.store.failHistory(with: CKError(.networkUnavailable))
        await repository.refresh(usages: [usage])
        #expect(repository.points.isEmpty)
        #expect(try fixture.rowCount() == 0)

        fixture.store.failHistory(with: nil)
        await repository.refresh(usages: [usage])
        #expect(repository.points["claude"]?.count == 1)
        #expect(try fixture.rowCount() == 1)
    }

    @Test(arguments: [false, true])
    func clearDuringInFlightFetchWritesNothing(failing: Bool) async throws {
        let usage = try HistoryFixture.claude()
        fixture.seed("2026-10-28T15:00:00Z")
        fixture.store.holdFetches()
        let repository = fixture.repository()

        let refresh = Task { await repository.refresh(usages: [usage], force: true) }
        while fixture.store.historyCalls.isEmpty { await Task.yield() }
        repository.clearCache()
        if failing { fixture.store.failHistory(with: CKError(.networkUnavailable)) }
        fixture.store.releaseFetches()
        await refresh.value

        #expect(repository.points.isEmpty)
        #expect(repository.lastFetchAt == nil)
        #expect(try fixture.rowCount() == 0)
    }

    @Test func forcedRefreshQueuedBehindClearRuns() async throws {
        let usage = try HistoryFixture.claude()
        fixture.seed("2026-10-28T15:00:00Z")
        fixture.store.holdFetches()
        let repository = fixture.repository()

        let refresh = Task { await repository.refresh(usages: [usage], force: true) }
        while fixture.store.historyCalls.isEmpty { await Task.yield() }
        repository.clearCache()
        await repository.refresh(usages: [usage], force: true)
        fixture.store.releaseFetches()
        await refresh.value

        #expect(fixture.store.historyCalls.count == 2)
        #expect(repository.points["claude"]?.count == 1)
        #expect(try fixture.rowCount() == 1)
        #expect(repository.lastFetchAt == fixture.t0)
    }

    @Test func nonForcedRefreshDuringFetchIsThrottledAfterIt() async throws {
        let usage = try HistoryFixture.claude()
        fixture.store.holdFetches()
        let repository = fixture.repository()

        let refresh = Task { await repository.refresh(usages: [usage], force: true) }
        while fixture.store.historyCalls.isEmpty { await Task.yield() }
        await repository.refresh(usages: [usage])
        fixture.store.releaseFetches()
        await refresh.value

        #expect(fixture.store.historyCalls.count == 1)
    }

    @Test func forcedRefreshDuringFetchRunsAfterIt() async throws {
        let usage = try HistoryFixture.claude()
        fixture.store.holdFetches()
        let repository = fixture.repository()

        let refresh = Task { await repository.refresh(usages: [usage], force: true) }
        while fixture.store.historyCalls.isEmpty { await Task.yield() }
        await repository.refresh(usages: [usage], force: true)
        fixture.store.releaseFetches()
        await refresh.value

        #expect(fixture.store.historyCalls.count == 2)
    }
}
