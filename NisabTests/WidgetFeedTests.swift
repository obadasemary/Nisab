import CloudKit
import Foundation
import NisabCore
import Synchronization
import Testing
@testable import Nisab

@Suite
struct WidgetFeedTests {
    @Test func fetchSavesAndBuildsTimeline() async throws {
        let snapshot = try WidgetTestData.snapshot()
        let store = Store()
        let feed = WidgetFeed(store: store, timeout: .never, fetch: { snapshot })
        let result = await feed.timeline(providerIdentifiers: ["codex"], maximumProviderCount: 1, now: WidgetTestData.now)
        let schedule = WidgetTimeline(snapshot: snapshot, providerIdentifiers: ["codex"], maximumProviderCount: 1, now: WidgetTestData.now)

        #expect(store.load() == snapshot)
        #expect(store.saves == [snapshot])
        #expect(result.entries.map(\.date) == schedule.dates)
        #expect(result.nextFetchDate == schedule.nextFetchDate)
        #expect(result.entries.first?.content.providers.map(\.identifier) == ["codex"])
    }

    @Test func detailedTimelineCarriesExtraLimits() async throws {
        let snapshot = try UsageSnapshot(generatedAt: WidgetTestData.now, cliVersion: "test", macName: "Example", usageJSON: Data(
            #"[{"provider":"claude","usage":{"primary":{"usedPercent":32},"extraRateWindows":[{"id":"extra","title":"Extra","window":{"usedPercent":10}}]}}]"#.utf8
        ))
        let feed = WidgetFeed(store: Store(), timeout: .never, fetch: { snapshot })
        let detailed = await feed.timeline(providerIdentifiers: [], maximumProviderCount: 6, isDetailed: true, now: WidgetTestData.now)
        #expect(detailed.entries.allSatisfy { $0.content.providers.first?.windows.count == 2 })
        let plain = await feed.timeline(providerIdentifiers: [], maximumProviderCount: 6, now: WidgetTestData.now)
        #expect(plain.entries.allSatisfy { $0.content.providers.first?.windows.count == 1 })
    }

    @Test func failureFallsBackToSavedReading() async throws {
        let cached = try WidgetTestData.snapshot()
        let store = Store(cached)
        for error in [CocoaError(.fileReadUnknown), CKError(.networkUnavailable), CKError(.accountTemporarilyUnavailable)] as [any Error] {
            let feed = WidgetFeed(store: store, timeout: .never, fetch: { throw error })
            #expect(await feed.snapshot() == cached)
        }
        #expect(store.load() == cached)
        #expect(store.saves.isEmpty)
    }

    @Test func accountWithoutAReadingRemovesTheSavedOne() async throws {
        let cached = try WidgetTestData.snapshot()
        let emptyStore = Store(cached)
        #expect(await WidgetFeed(store: emptyStore, timeout: .never, fetch: { nil }).snapshot() == nil)
        #expect(emptyStore.load() == nil)

        let signedOutStore = Store(cached)
        #expect(await WidgetFeed(store: signedOutStore, timeout: .never, fetch: { throw CKError(.notAuthenticated) }).snapshot() == nil)
        #expect(signedOutStore.load() == nil)
    }

    @Test func timerReturnsEvenWhenFetchIgnoresCancellation() async throws {
        let cached = try WidgetTestData.snapshot()
        let store = Store(cached)
        let stalled = FakeCloudStore()
        stalled.holdFetches()
        stalled.seed(CloudRecords.record(try WidgetTestData.snapshot(at: WidgetTestData.now.addingTimeInterval(60))))
        defer { stalled.releaseFetches() }
        let release = Task {
            try await Task.sleep(for: .longerThanTheSuite)
            stalled.releaseFetches()
        }
        defer { release.cancel() }
        let feed = WidgetFeed(store: store, timeout: .milliseconds(30), fetch: {
            try await stalled.fetch(recordName: CloudRecords.Snapshot.recordName).map(CloudRecords.snapshot)
        })

        #expect(await feed.snapshot() == cached)
        #expect(stalled.isHoldingFetches)
        #expect(store.saves.isEmpty)
    }

    @Test func olderFetchReplacesTheSavedReading() async throws {
        let older = try WidgetTestData.snapshot(at: WidgetTestData.now.addingTimeInterval(-3600))
        let store = Store(try WidgetTestData.snapshot())
        let feed = WidgetFeed(store: store, timeout: .never, fetch: { older })

        #expect(await feed.snapshot() == older)
        #expect(store.load() == older)
    }

    @Test func providerOptionsComeFromTheFileAndResolveMissingIdentifiers() async throws {
        let store = Store(try WidgetTestData.snapshot())
        let options = WidgetProviderQuery(store: store)
        #expect(try await options.suggestedEntities().map(\.id) == ["codex", "claude", "cursor"])

        let selected = try await options.entities(for: ["removed", "codex"])
        #expect(selected.map(\.id) == ["removed", "codex"])
        #expect(selected.map(\.isAvailable) == [false, true])

        let content = WidgetContent(snapshot: store.load(), providerIdentifiers: selected.map(\.id), maximumProviderCount: 1, now: WidgetTestData.now)
        #expect(content.providers.map(\.identifier) == ["removed"])
        #expect(content.providers.first?.error == .unavailable)
    }

    private final class Store: WidgetReadingStore {
        private let snapshot: Mutex<UsageSnapshot?>
        private let writes = Mutex<[UsageSnapshot]>([])

        var saves: [UsageSnapshot] { writes.withLock { $0 } }

        init(_ snapshot: UsageSnapshot? = nil) {
            self.snapshot = Mutex(snapshot)
        }

        func load() -> UsageSnapshot? {
            snapshot.withLock { $0 }
        }

        func save(_ snapshot: UsageSnapshot) throws {
            writes.withLock { $0.append(snapshot) }
            self.snapshot.withLock { $0 = snapshot }
        }

        func delete() throws {
            snapshot.withLock { $0 = nil }
        }
    }
}

enum WidgetTestData {
    static let now = Date(timeIntervalSince1970: 1_797_795_720)

    static func snapshot(at date: Date = now) throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: date, cliVersion: "test", macName: "Example", usageJSON: Data("""
            [
                {"provider":"codex","usage":{"primary":{"usedPercent":32},"secondary":{"usedPercent":65}}},
                {"provider":"claude","usage":{"primary":{"usedPercent":75}}},
                {"provider":"cursor","error":{"message":"Unavailable"}}
            ]
            """.utf8))
    }
}
