import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@Suite @MainActor
struct WidgetIntegrationTests {
    @Test func providerLinkRoundTrips() throws {
        let url = try #require(WidgetLink.url(provider: "codex"))
        #expect(url.absoluteString == "nisab://provider/codex")
        #expect(WidgetLink(url: url)?.provider == "codex")
        #expect(WidgetLink(url: try #require(URL(string: "https://provider/codex"))) == nil)
    }

    @Test(arguments: [
        "nisab://provider", "nisab://provider/", "nisab://provider/codex/extra", "nisab://provider/co%2Fdex",
        "nisab://provider/codex?x=1", "nisab://provider/codex#fragment", "nisab://user@provider/codex",
        "nisab://provider:1/codex", "nisab://other/codex", "nisab://provider/%2E%2E",
    ])
    func malformedLinkFallsBackToLimits(_ string: String) throws {
        let url = try #require(URL(string: string))
        let link = try #require(WidgetLink(url: url))
        #expect(link.provider == nil)
    }

    @Test func linkLeavesDemoAndRoutesUsingLiveProviders() async throws {
        let fixture = try Fixture()
        let mode = fixture.mode
        mode.start()
        #expect(mode.isOn)
        mode.router.selection = .settings

        await mode.openWidget(try #require(URL(string: "nisab://provider/codex")))

        #expect(!mode.isOn)
        #expect(mode.router.selection == .limits)
        #expect(mode.router.limitsPath == ["codex"])

        mode.router.selection = .settings
        await mode.openWidget(try #require(URL(string: "nisab://provider/missing")))

        #expect(mode.router.selection == .limits)
        #expect(mode.router.limitsPath.isEmpty)
    }

    @Test func linkCanOpenProviderFromWidgetFile() async throws {
        let fixture = try Fixture()
        let reading = try UsageSnapshot(
            generatedAt: fixture.cached.generatedAt.addingTimeInterval(60),
            cliVersion: "test",
            macName: "Example",
            usageJSON: Data(#"[{"provider":"gemini","usage":{"primary":{"usedPercent":32}}}]"#.utf8)
        )
        try fixture.file.save(reading)

        await fixture.mode.openWidget(try #require(URL(string: "nisab://provider/gemini")))

        #expect(fixture.mode.router.limitsPath == ["gemini"])
        #expect(fixture.mode.live.repository.snapshot == reading)
        #expect(try ModelContext(fixture.mode.live.container).fetch(FetchDescriptor<CachedProviderReading>()).contains { $0.provider == "gemini" })
        #expect(fixture.reloads.count == 0)
    }

    @Test func refreshReloadsWidgetsOnlyAfterChanges() async throws {
        let fixture = try Fixture()
        let repository = fixture.mode.live.repository
        fixture.cloud.seed(CloudRecords.record(fixture.cached))
        await repository.refresh()
        await fixture.publisher.finishPendingWork()
        #expect(fixture.file.load() == fixture.cached)
        #expect(fixture.reloads.count == 1)

        await repository.refresh()
        await fixture.publisher.finishPendingWork()
        #expect(fixture.reloads.count == 1)

        let older = try WidgetTestData.snapshot(at: fixture.cached.generatedAt.addingTimeInterval(-60))
        fixture.cloud.seed(CloudRecords.record(older))
        await repository.refresh()
        await fixture.publisher.finishPendingWork()
        #expect(repository.snapshot == older)
        let stored = try fixture.mode.live.container.mainContext.fetch(FetchDescriptor<CachedSnapshot>())
        #expect(stored.map(\.generatedAt) == [older.generatedAt])
        #expect(fixture.file.load() == older)
        #expect(fixture.reloads.count == 2)
    }

    @Test func clearingTheCacheFetchesTheWidgetReadingAgain() async throws {
        let fixture = try Fixture()
        try fixture.file.save(fixture.cached)
        let newer = try WidgetTestData.snapshot(at: fixture.cached.generatedAt.addingTimeInterval(60))
        fixture.cloud.seed(CloudRecords.record(newer))

        await fixture.mode.live.repository.clearCache()
        await fixture.publisher.finishPendingWork()

        #expect(fixture.mode.live.repository.snapshot == newer)
        #expect(fixture.file.load() == newer)
    }

    @Test func clearingTheCacheDropsAFetchAlreadyRunning() async throws {
        let fixture = try Fixture()
        try fixture.file.save(fixture.cached)
        let repository = fixture.mode.live.repository
        fixture.cloud.seed(CloudRecords.record(fixture.cached))
        fixture.cloud.holdFetches()
        let refresh = Task { await repository.refresh() }
        while fixture.cloud.fetchCount < 2 { await Task.yield() }
        let clear = Task { await repository.clearCache() }
        while fixture.cloud.fetchCount < 4 { await Task.yield() }
        fixture.cloud.failFetches(with: CKError(.networkUnavailable))
        fixture.cloud.releaseFetches()
        _ = await refresh.value
        await clear.value
        await fixture.publisher.finishPendingWork()

        #expect(repository.snapshot == nil)
        #expect(fixture.file.load() == nil)
    }

    @Test func clearedReadingStaysClearedWhenDemoStarts() async throws {
        let fixture = try Fixture()
        fixture.publisher.save(fixture.cached)
        fixture.publisher.remove()
        fixture.mode.start()
        await fixture.publisher.finishPendingWork()
        #expect(fixture.file.load() == nil)
    }

    @Test func signingOutDuringDemoRemovesTheWidgetReading() async throws {
        let fixture = try Fixture()
        try fixture.file.save(fixture.cached)
        fixture.mode.start()
        let repository = fixture.mode.live.repository
        fixture.cloud.seed(CloudRecords.record(try WidgetTestData.snapshot(at: fixture.cached.generatedAt.addingTimeInterval(60))))
        await repository.refresh()
        fixture.cloud.failFetches(with: CKError(.notAuthenticated))
        await repository.refresh()
        await fixture.publisher.finishPendingWork()
        #expect(fixture.mode.isOn)
        #expect(fixture.file.load() == nil)

        fixture.mode.stop()
        await fixture.publisher.finishPendingWork()
        #expect(fixture.file.load() == nil)
    }

    @Test func missingReadingIsRemovedEvenWhenTheHeartbeatFails() async throws {
        let fixture = try Fixture()
        try fixture.file.save(fixture.cached)
        fixture.cloud.failFetch(recordName: CloudRecords.Heartbeat.recordName, with: CKError(.networkUnavailable))
        await fixture.mode.live.repository.refresh()
        await fixture.publisher.finishPendingWork()
        #expect(fixture.file.load() == nil)
    }

    @Test func slowerEarlierRefreshCannotReplaceALaterOne() async throws {
        let fixture = try Fixture()
        let later = try WidgetTestData.snapshot(at: fixture.cached.generatedAt.addingTimeInterval(-60))
        let store = SlowFirstStore(first: CloudRecords.record(fixture.cached), later: CloudRecords.record(later))
        let repository = SnapshotRepository(store: store, context: fixture.mode.live.container.mainContext, widgetPublisher: fixture.publisher)

        let earlier = Task { await repository.refresh() }
        await store.waitForFirstRequest()
        await repository.refresh()
        await store.releaseFirstHeartbeat()
        _ = await earlier.value
        await fixture.publisher.finishPendingWork()

        #expect(repository.snapshot == later)
        #expect(fixture.file.load() == later)
    }

    @Test func slowerEarlierRefreshCannotUndoASignOut() async throws {
        let fixture = try Fixture()
        try fixture.file.save(fixture.cached)
        let store = SlowFirstStore(first: CloudRecords.record(fixture.cached), later: nil)
        let repository = SnapshotRepository(store: store, context: fixture.mode.live.container.mainContext, widgetPublisher: fixture.publisher)

        let earlier = Task { await repository.refresh() }
        await store.waitForFirstRequest()
        await repository.refresh()
        await store.releaseFirstHeartbeat()
        _ = await earlier.value
        await fixture.publisher.finishPendingWork()

        #expect(repository.state == .error(SnapshotRepository.notAuthenticatedMessage))
        #expect(fixture.file.load() == nil)
    }

    @Test(arguments: [true, false])
    func otherAccountRemovesTheWidgetReading(signedOut: Bool) async throws {
        let fixture = try Fixture()
        try fixture.file.save(fixture.cached)
        if signedOut { fixture.cloud.failFetches(with: CKError(.notAuthenticated)) }

        await fixture.mode.live.repository.refresh()
        await fixture.publisher.finishPendingWork()

        #expect(fixture.file.load() == nil)
        #expect(fixture.reloads.count == 1)
    }

    @Test func openingTheSameProviderAgainStartsAFreshPager() async throws {
        let router = try Fixture().mode.router
        router.openLimits(provider: "claude")
        let first = router.openCount
        router.openLimits(provider: "claude")
        #expect(router.openCount != first)
        #expect(router.limitsPath == ["claude"])
        let second = router.openCount
        router.open(provider: "claude")
        #expect(router.openCount != second)
        #expect(router.alertsPath == ["claude"])
    }

    @Test func demoRefreshAndClearLeaveWidgetFileAlone() async throws {
        let fixture = try Fixture()
        try fixture.file.save(fixture.cached)
        fixture.mode.start()
        #expect(fixture.mode.isOn)
        let newer = try WidgetTestData.snapshot(at: fixture.cached.generatedAt.addingTimeInterval(60))
        fixture.cloud.seed(CloudRecords.record(newer))

        await fixture.mode.activeSession.repository.refresh()
        await fixture.mode.activeSession.clearCache()
        await fixture.mode.live.repository.refresh()
        await fixture.publisher.finishPendingWork()

        #expect(fixture.file.load() == fixture.cached)
        #expect(fixture.reloads.count == 0)

        fixture.mode.stop()
        await fixture.publisher.finishPendingWork()
        #expect(fixture.file.load() == newer)
        #expect(fixture.reloads.count == 1)
    }

    @Test func failedWriteLeavesRefreshSuccessful() async throws {
        let fixture = try Fixture()
        try FileManager.default.createDirectory(at: fixture.file.url, withIntermediateDirectories: true)
        let newer = try WidgetTestData.snapshot(at: fixture.cached.generatedAt.addingTimeInterval(60))
        fixture.cloud.seed(CloudRecords.record(newer))
        await fixture.mode.live.repository.refresh()
        await fixture.publisher.finishPendingWork()
        #expect(fixture.mode.live.repository.state == .loaded)
        #expect(fixture.mode.live.repository.snapshot == newer)
        #expect(fixture.file.load() == nil)
        #expect(fixture.reloads.count == 0)
    }

    @Test func embeddedWidgetVersionMatchesHost() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let widget = try #require(Bundle(url: plugIns.appending(path: "NisabWidgets.appex")))
        #expect(try widget.bundleIdentifier == #require(Bundle.main.bundleIdentifier) + ".Widgets")
        for key in ["CFBundleShortVersionString", "CFBundleVersion"] {
            let appValue = try #require(Bundle.main.object(forInfoDictionaryKey: key) as? String)
            #expect(widget.object(forInfoDictionaryKey: key) as? String == appValue)
        }
    }

    @MainActor private final class Fixture {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let file: SnapshotFileStore
        let cached: UsageSnapshot
        let cloud = FakeCloudStore()
        let reloads = CallCounter()
        let publisher: WidgetSnapshotPublisher
        let mode: DemoMode

        init() throws {
            file = SnapshotFileStore(url: directory.appending(path: "snapshot.json"))
            let reloads = reloads
            publisher = WidgetSnapshotPublisher(store: file, reload: { reloads.count += 1 })
            cached = try WidgetTestData.snapshot()
            let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
            let container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
            let context = container.mainContext
            context.insert(CachedSnapshot(cached))
            try context.save()
            let repository = SnapshotRepository(store: cloud, context: context, widgetPublisher: publisher)
            let session = AppSession(
                container: container, repository: repository,
                costs: CostRepository(store: cloud, context: context),
                history: HistoryRepository(store: cloud, context: context),
                alerts: AlertsRepository(store: FakeAlertStore(), context: context, defaults: nil),
                budget: BudgetStore(monthlyBudget: 0), permission: NotificationPermission(),
                remote: RemoteRepository(store: nil, snapshots: repository, defaults: nil),
                follow: .sample(client: FakeActivityClient()), sampleDate: nil
            )
            mode = DemoMode(live: session, router: AppRouter())
        }

        deinit {
            try? FileManager.default.removeItem(at: directory)
        }
    }
}

private actor SlowFirstStore: CloudStore {
    private var first: CKRecord?
    private let later: CKRecord?
    private var heartbeats = 0
    private var release: CheckedContinuation<Void, Never>?

    init(first: CKRecord, later: CKRecord?) {
        self.first = first
        self.later = later
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        if recordName == CloudRecords.Snapshot.recordName {
            defer { first = nil }
            guard let record = first ?? later else { throw CKError(.notAuthenticated) }
            return record
        }
        heartbeats += 1
        if heartbeats == 1 {
            await withCheckedContinuation { release = $0 }
        }
        return nil
    }

    func waitForFirstRequest() async {
        while release == nil || first != nil { await Task.yield() }
    }

    func releaseFirstHeartbeat() {
        release?.resume()
        release = nil
    }

    func save(_ records: [CKRecord]) async throws {}
    func fetchHistory(provider: String, newerThan: Date) async throws -> [CKRecord] { [] }
    func historyRecordNames(olderThan: Date) async throws -> [String] { [] }
    func delete(recordNames: [String]) async throws {}
}
