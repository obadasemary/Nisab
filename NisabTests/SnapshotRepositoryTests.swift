import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

struct ArabicReadingDateTests {
    private let locale = DisplayLocale.make(language: "ar", base: Locale(identifier: "ar_SA@calendar=islamic-umalqura"))
    private let october3 = Date(timeIntervalSince1970: 1_791_028_800)
    private let earlierThisYear = Date(timeIntervalSince1970: 1_768_478_400)
    private let nextYear = Date(timeIntervalSince1970: 1_800_014_400)

    @Test func readingTimestampIsGregorianInArabic() throws {
        let sameYear = try #require(ReadingTimestamp(october3, now: earlierThisYear, locale: locale).day)
        let otherYear = try #require(ReadingTimestamp(october3, now: nextYear, locale: locale).day)

        #expect(sameYear.contains("أكتوبر"))
        #expect(!sameYear.contains("هـ"))
        #expect(!sameYear.contains("2026"))
        #expect(otherYear.contains("2026"))
    }

    @Test func widgetReadingDateIsGregorianInArabic() {
        let sameYear = WidgetReadingDate.formatted(october3, relativeTo: earlierThisYear, locale: locale)
        let otherYear = WidgetReadingDate.formatted(october3, relativeTo: nextYear, locale: locale)

        #expect(sameYear.contains("أكتوبر"))
        #expect(!sameYear.contains("هـ"))
        #expect(!sameYear.contains("2026"))
        #expect(otherYear.contains("2026"))
    }
}

@MainActor
struct SnapshotRepositoryTests {
    private let container: ModelContainer
    private let older = Date(timeIntervalSince1970: 1_793_000_000)
    private let newer = Date(timeIntervalSince1970: 1_793_000_600)

    init() throws {
        container = try ModelContainer(
            for: CachedSnapshot.self, CachedHeartbeat.self, CachedProviderReading.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private var context: ModelContext { container.mainContext }

    private func snapshot(at date: Date, json: String = "[]") throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: date, cliVersion: "0.14.0", macName: "Studio", usageJSON: Data(json.utf8))
    }

    private func seedCache(at date: Date) throws {
        context.insert(CachedSnapshot(try snapshot(at: date)))
        try context.save()
    }

    @Test func loadsCachedSnapshotBeforeNetwork() async throws {
        try seedCache(at: older)

        let repository = SnapshotRepository(store: FakeCloudStore(), context: context)

        #expect(repository.snapshot?.generatedAt == older)
        #expect(repository.state == .loaded)
    }

    @Test func refreshUpsertsFromCloud() async throws {
        try seedCache(at: older)
        let store = FakeCloudStore()
        store.seed(CloudRecords.record(try snapshot(at: newer)))
        store.seed(CloudRecords.record(Heartbeat(lastSeenAt: newer, macName: "Studio", helperVersion: "0.1", lastError: nil)))
        let repository = SnapshotRepository(store: store, context: context)

        await repository.refresh()

        #expect(repository.snapshot?.generatedAt == newer)
        #expect(repository.heartbeat?.lastSeenAt == newer)
        #expect(repository.lastFetchAt != nil)
        #expect(repository.state == .loaded)
        #expect(try context.fetchCount(FetchDescriptor<CachedSnapshot>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<CachedHeartbeat>()) == 1)
        #expect(try context.fetch(FetchDescriptor<CachedSnapshot>()).first?.generatedAt == newer)
    }

    @Test func emptyContainerShowsEmptyState() async throws {
        let repository = SnapshotRepository(store: FakeCloudStore(), context: context)

        await repository.refresh()

        #expect(repository.state == .empty)
        #expect(repository.snapshot == nil)
    }

    @Test func providerCacheSurvivesErrorsAndOlderSnapshots() async throws {
        let store = FakeCloudStore()
        let repository = SnapshotRepository(store: store, context: context)
        let initial = #"[{"provider":"cursor","usage":{"primary":{"usedPercent":10}}}]"#
        let updated = #"[{"provider":"cursor","usage":{"primary":{"usedPercent":42}}}]"#
        store.seed(CloudRecords.record(try snapshot(at: older, json: initial)))
        await repository.refresh()
        store.seed(CloudRecords.record(try snapshot(at: newer, json: updated)))
        await repository.refresh()
        store.seed(CloudRecords.record(try snapshot(at: older, json: initial)))
        await repository.refresh()
        let failed = #"[{"provider":"cursor","error":"No session found"},{"provider":"codex","error":"Timed out"}]"#
        store.seed(CloudRecords.record(try snapshot(at: newer.addingTimeInterval(600), json: failed)))
        await repository.refresh()

        let reloaded = SnapshotRepository(store: store, context: ModelContext(container))
        #expect(reloaded.snapshot?.providers.first?.error == "No session found")
        #expect(reloaded.lastHealthyReadings.keys.sorted() == ["cursor"])
        #expect(reloaded.lastHealthyReadings["cursor"]?.observedAt == newer)
        #expect(reloaded.lastHealthyReadings["cursor"]?.usage.primary?.usedPercent == 42)
        #expect(repository.lastHealthyReadings == reloaded.lastHealthyReadings)
    }

    @Test func aFutureReadingIsReplaced() async throws {
        let now = newer
        let ahead = #"[{"provider":"cursor","usage":{"primary":{"usedPercent":10}}}]"#
        let current = #"[{"provider":"cursor","usage":{"primary":{"usedPercent":42}}}]"#
        context.insert(CachedSnapshot(try snapshot(at: now.addingTimeInterval(7200), json: ahead)))
        try context.save()
        let store = FakeCloudStore()
        store.seed(CloudRecords.record(try snapshot(at: now, json: current)))
        let repository = SnapshotRepository(store: store, context: context, now: { now })
        #expect(repository.lastHealthyReadings["cursor"]?.observedAt == now.addingTimeInterval(7200))

        await repository.refresh()

        #expect(repository.lastHealthyReadings["cursor"]?.observedAt == now)
        #expect(repository.lastHealthyReadings["cursor"]?.usage.primary?.usedPercent == 42)
        let reloaded = SnapshotRepository(store: store, context: ModelContext(container), now: { now })
        #expect(reloaded.lastHealthyReadings == repository.lastHealthyReadings)
    }

    @Test(.comparesWithEnglish) func notAuthenticatedKeepsCacheAndExplains() async throws {
        try seedCache(at: older)
        let store = FakeCloudStore()
        store.failFetches(with: CKError(.notAuthenticated))
        let repository = SnapshotRepository(store: store, context: context)

        await repository.refresh()

        #expect(repository.snapshot?.generatedAt == older)
        #expect(repository.state == .error("Sign in to iCloud in Settings to sync from your Mac"))
        #expect(repository.lastFetchAt == nil)
    }

    @Test func clearCacheRemovesRowsAndState() async throws {
        let json = #"[{"provider":"cursor","usage":{"primary":{"usedPercent":42}}}]"#
        context.insert(CachedSnapshot(try snapshot(at: older, json: json)))
        try context.save()
        let repository = SnapshotRepository(store: FakeCloudStore(), context: context)
        #expect(repository.lastHealthyReadings["cursor"] != nil)

        await repository.clearCache()

        #expect(repository.snapshot == nil)
        #expect(repository.heartbeat == nil)
        #expect(repository.state == .empty)
        #expect(try context.fetchCount(FetchDescriptor<CachedSnapshot>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<CachedHeartbeat>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<CachedProviderReading>()) == 0)
        #expect(repository.lastHealthyReadings.isEmpty)
    }

    @Test func cancelledRefreshKeepsTheState() async throws {
        try seedCache(at: older)
        let store = FakeCloudStore()
        let repository = SnapshotRepository(store: store, context: context)
        let state = repository.state

        for error: any Error in [CancellationError(), CKError(.operationCancelled)] {
            store.failFetches(with: error)
            await repository.refresh()
            #expect(repository.state == state)
        }
    }

    @Test func refreshReportsWhetherICloudAnswered() async throws {
        let store = FakeCloudStore()
        let repository = SnapshotRepository(store: store, context: context)

        #expect(await repository.refresh() == .answered)

        for error: any Error in [CKError(.networkUnavailable), CKError(.notAuthenticated), CKError(.operationCancelled), CancellationError()] {
            store.failFetches(with: error)
            #expect(await repository.refresh() == .failed)
        }
    }

    @Test func refreshReportsWhatItFetched() async throws {
        let store = FakeCloudStore()
        let repository = SnapshotRepository(store: store, context: context)
        var outcomes: [SnapshotRepository.FetchOutcome] = []
        repository.onFetched = { outcome, _ in outcomes.append(outcome) }

        await repository.refresh()
        store.seed(CloudRecords.record(try snapshot(at: newer)))
        await repository.refresh()
        #expect(outcomes == [.noRecord, .readings])

        let unreadable = CloudRecords.record(try snapshot(at: newer))
        unreadable["schemaVersion"] = CloudRecords.schemaVersion + 1
        store.seed(unreadable)
        await repository.refresh()
        #expect(outcomes.count == 2)
        #expect(repository.lastOutcome == nil)

        store.failFetches(with: CKError(.networkUnavailable))
        await repository.refresh()
        #expect(outcomes.count == 2)

        store.failFetches(with: CKError(.notAuthenticated))
        await repository.refresh()
        #expect(outcomes == [.noRecord, .readings, .signedOut])
    }

    @Test func overlappingRefreshIsNotAFailure() async throws {
        let store = FakeCloudStore()
        let repository = SnapshotRepository(store: store, context: context)
        store.holdFetches()
        let earlier = Task { await repository.refresh() }
        while store.fetchCount < 2 { await Task.yield() }
        let clear = Task { await repository.clearCache() }
        while store.fetchCount < 4 { await Task.yield() }
        store.releaseFetches()
        #expect(await earlier.value != .failed)
        await clear.value
    }

    @Test(.comparesWithEnglish) func newerSchemaVersionExplainsAndStillUpdatesHeartbeat() async throws {
        try seedCache(at: older)
        let store = FakeCloudStore()
        let record = CloudRecords.record(try snapshot(at: newer))
        record["schemaVersion"] = CloudRecords.schemaVersion + 1
        store.seed(record)
        store.seed(CloudRecords.record(Heartbeat(lastSeenAt: newer, macName: "Studio", helperVersion: "0.2", lastError: nil)))
        let repository = SnapshotRepository(store: store, context: context)

        await repository.refresh()

        #expect(repository.state == .error("Update Nisab on this device to read data from this Mac."))
        #expect(repository.snapshot?.generatedAt == older)
        #expect(repository.heartbeat?.lastSeenAt == newer)
        #expect(repository.heartbeat?.helperVersion == "0.2")
        #expect(try context.fetch(FetchDescriptor<CachedHeartbeat>()).first?.lastSeenAt == newer)
        #expect(try context.fetch(FetchDescriptor<CachedSnapshot>()).first?.generatedAt == older)
    }

    @Test func heartbeatCompatibilityFieldsAreCached() async throws {
        let store = FakeCloudStore()
        let full = Heartbeat(
            lastSeenAt: newer, macName: "Studio", helperVersion: "0.2", lastError: nil,
            cliVersion: "0.85.0", previousCliVersion: "0.84.0", cliUpdatedAt: older,
            compatibility: .degraded, compatibilityIssues: ["Cursor: unreadable"]
        )
        store.seed(CloudRecords.record(full))
        await SnapshotRepository(store: store, context: context).refresh()

        let reloaded = SnapshotRepository(store: FakeCloudStore(), context: context)

        #expect(reloaded.heartbeat == full)
    }

    @Test func olderHeartbeatClearsCompatibilityFields() async throws {
        let store = FakeCloudStore()
        store.seed(CloudRecords.record(Heartbeat(
            lastSeenAt: older, macName: "Studio", helperVersion: "0.2", lastError: nil,
            cliVersion: "0.85.0", previousCliVersion: "0.84.0", cliUpdatedAt: older,
            compatibility: .unreadable, compatibilityIssues: ["Cursor: unreadable"]
        )))
        await SnapshotRepository(store: store, context: context).refresh()
        store.seed(CloudRecords.record(Heartbeat(lastSeenAt: newer, macName: "Studio", helperVersion: "0.1", lastError: nil)))
        await SnapshotRepository(store: store, context: context).refresh()

        let reloaded = SnapshotRepository(store: FakeCloudStore(), context: context).heartbeat

        #expect(reloaded?.lastSeenAt == newer)
        #expect(reloaded?.cliVersion == nil)
        #expect(reloaded?.previousCliVersion == nil)
        #expect(reloaded?.cliUpdatedAt == nil)
        #expect(reloaded?.compatibility == nil)
        #expect(reloaded?.compatibilityIssues == [])
    }

    @Test(.comparesWithEnglish) func staleMessageOnlyWhenStale() async throws {
        let capturedAt = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 18)))
        try seedCache(at: capturedAt)

        let fresh = SnapshotRepository(store: FakeCloudStore(), context: context) { capturedAt.addingTimeInterval(660) }
        let stale = SnapshotRepository(store: FakeCloudStore(), context: context) { capturedAt.addingTimeInterval(661) }

        #expect(fresh.staleMessage == nil)
        #expect(stale.staleMessage == "Last data from the Mac at \(capturedAt.formatted(.dateTime.hour().minute()))")
    }

    @Test(.comparesWithEnglish) func staleMessageIncludesEarlierDay() throws {
        let capturedAt = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 18)))
        let now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 18)))
        try seedCache(at: capturedAt)
        let repository = SnapshotRepository(store: FakeCloudStore(), context: context) { now }

        let date = capturedAt.formatted(.dateTime.month(.abbreviated).day())
        let time = capturedAt.formatted(.dateTime.hour().minute())
        #expect(repository.staleMessage == "Last data from the Mac on \(date) at \(time)")
    }

    @Test(.comparesWithEnglish) func staleMessageIncludesDifferentYear() throws {
        let capturedAt = try #require(Calendar.current.date(from: DateComponents(year: 2025, month: 12, day: 18, hour: 18)))
        let now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 18)))
        try seedCache(at: capturedAt)
        let repository = SnapshotRepository(store: FakeCloudStore(), context: context) { now }

        let date = capturedAt.formatted(.dateTime.year().month(.abbreviated).day())
        let time = capturedAt.formatted(.dateTime.hour().minute())
        #expect(repository.staleMessage == "Last data from the Mac on \(date) at \(time)")
    }

    @Test(.comparesWithEnglish) func staleMessageIncludesYesterdayJustAfterMidnight() throws {
        let capturedAt = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 23, minute: 50)))
        let now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 19, hour: 0, minute: 5)))
        try seedCache(at: capturedAt)
        let repository = SnapshotRepository(store: FakeCloudStore(), context: context) { now }

        let date = capturedAt.formatted(.dateTime.month(.abbreviated).day())
        let time = capturedAt.formatted(.dateTime.hour().minute())
        #expect(repository.staleMessage == "Last data from the Mac on \(date) at \(time)")
    }

    @Test func staleFollowsFreshness() async throws {
        try seedCache(at: older)

        let repository = SnapshotRepository(store: FakeCloudStore(), context: context) { [older] in
            older.addingTimeInterval(661)
        }

        #expect(repository.isStale)
    }
}
