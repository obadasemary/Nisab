import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor
struct AlertsRepositoryTests {
    private let container: ModelContainer
    private let now: Date
    private let day: TimeInterval = 86_400
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        container = try ModelContainer(
            for: Self.schema,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 17, hour: 12)))
    }

    private static let schema = Schema([CachedSnapshot.self, CachedHeartbeat.self, CachedAlert.self, CachedAlertSettings.self])

    private var context: ModelContext { container.mainContext }

    private func repository(
        _ store: FakeAlertStore,
        context: ModelContext? = nil,
        saveDelay: Duration = .zero
    ) -> AlertsRepository {
        AlertsRepository(store: store, context: context ?? self.context, saveDelay: saveDelay, retryDelay: .seconds(60), defaults: defaults) { [now] in now }
    }

    private func seedEditableCache(in context: ModelContext? = nil) throws {
        let context = context ?? self.context
        context.insert(CachedAlertSettings(settings(deficit: 5, updatedAt: now.addingTimeInterval(-7200)), isDirty: false))
        try context.save()
    }

    private func event(_ key: String, firedAt: Date) -> AlertEvent {
        AlertEvent(
            key: key,
            firedAt: firedAt,
            provider: "claude",
            kind: .sessionThreshold,
            threshold: 80,
            title: "Claude session",
            body: "80% used — resets in 34m",
            windowResetsAt: firedAt.addingTimeInterval(3600)
        )
    }

    private func settings(deficit: Int, updatedAt: Date) -> AlertSettings {
        AlertSettings(weeklyDeficitPoints: deficit, updatedAt: updatedAt)
    }

    private func cachedSettings(in context: ModelContext) throws -> CachedAlertSettings? {
        try context.fetch(FetchDescriptor<CachedAlertSettings>()).first
    }

    @Test func loadsCachedSettingsAndHistoryBeforeNetwork() throws {
        context.insert(CachedAlertSettings(settings(deficit: 12, updatedAt: now), isDirty: false))
        context.insert(CachedAlert(event("a", firedAt: now.addingTimeInterval(-3600))))
        try context.save()

        let repository = repository(FakeAlertStore())

        #expect(repository.settings.weeklyDeficitPoints == 12)
        #expect(repository.days.flatMap(\.events).map(\.key) == ["a"])
        #expect(repository.hasUnsavedChanges == false)
    }

    @Test func refreshMirrorsAlertsGroupedByDay() async throws {
        context.insert(CachedAlert(event("old", firedAt: now.addingTimeInterval(-91 * day))))
        context.insert(CachedAlert(event("kept", firedAt: now.addingTimeInterval(-10 * day))))
        try context.save()
        let store = FakeAlertStore()
        store.seed(event("one", firedAt: now.addingTimeInterval(-3600)))
        store.seed(event("two", firedAt: now.addingTimeInterval(-7200)))
        store.seed(event("three", firedAt: now.addingTimeInterval(-2 * day)))
        let repository = repository(store)

        await repository.refresh()

        #expect(repository.days.count == 3)
        #expect(repository.days.first?.events.map(\.key) == ["one", "two"])
        #expect(repository.days.map { $0.events.map(\.key) } == [["one", "two"], ["three"], ["kept"]])
        let keys = Set(try context.fetch(FetchDescriptor<CachedAlert>()).map(\.key))
        #expect(keys == ["one", "two", "three", "kept"])
        #expect(try context.fetchCount(FetchDescriptor<CachedAlert>(predicate: #Predicate { $0.key == "one" || $0.key == "two" || $0.key == "three" })) == 3)
        #expect(repository.lastError == nil)
    }

    @Test func refreshAdoptsNewerCloudSettings() async throws {
        context.insert(CachedAlertSettings(settings(deficit: 7, updatedAt: now.addingTimeInterval(-600)), isDirty: false))
        try context.save()
        let store = FakeAlertStore()
        store.settingsRecordToReturn = CloudRecords.record(settings(deficit: 15, updatedAt: now))
        let repository = repository(store)

        await repository.refresh()

        #expect(repository.settings.weeklyDeficitPoints == 15)
        #expect(try cachedSettings(in: context)?.settings?.weeklyDeficitPoints == 15)
        #expect(try cachedSettings(in: context)?.isDirty == false)
        #expect(store.saveAttempts == 0)
    }

    @Test func refreshKeepsNewerLocalSettings() async throws {
        context.insert(CachedAlertSettings(settings(deficit: 7, updatedAt: now), isDirty: false))
        try context.save()
        let store = FakeAlertStore()
        store.settingsRecordToReturn = CloudRecords.record(settings(deficit: 15, updatedAt: now.addingTimeInterval(-600)))
        let repository = repository(store)

        await repository.refresh()

        #expect(repository.settings.weeklyDeficitPoints == 7)
        #expect(try cachedSettings(in: context)?.settings?.weeklyDeficitPoints == 7)
    }

    @Test func editSurvivesRefreshWhilePending() async throws {
        try seedEditableCache()
        let store = FakeAlertStore()
        store.settingsRecordToReturn = CloudRecords.record(settings(deficit: 5, updatedAt: now.addingTimeInterval(3600)))
        let repository = repository(store, saveDelay: .seconds(60))

        repository.update { $0.weeklyDeficitPoints = 9 }
        await repository.refresh()

        #expect(repository.settings.weeklyDeficitPoints == 9)
        #expect(store.savedSettings.map(\.weeklyDeficitPoints) == [9])
        #expect(repository.hasUnsavedChanges == false)
    }

    @Test func updateSavesOnceAfterDelay() async throws {
        try seedEditableCache()
        let store = FakeAlertStore()
        let repository = repository(store)

        repository.update { $0.weeklyDeficitPoints = 6 }
        repository.update { $0.weeklyDeficitPoints = 7 }
        repository.update { $0.weeklyDeficitPoints = 8 }
        #expect(repository.hasUnsavedChanges)
        #expect(try cachedSettings(in: context)?.isDirty == true)
        await repository.flushPendingSave()

        #expect(store.savedSettings.map(\.weeklyDeficitPoints) == [8])
        #expect(store.savedSettings.first?.updatedAt == now)
        #expect(repository.hasUnsavedChanges == false)
        #expect(try cachedSettings(in: context)?.isDirty == false)
        #expect(try cachedSettings(in: context)?.settings?.weeklyDeficitPoints == 8)
    }

    @Test func dirtyEditSurvivesRestart() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appending(path: "Alerts.store")
        let store = FakeAlertStore()
        store.settingsRecordToReturn = CloudRecords.record(settings(deficit: 5, updatedAt: now.addingTimeInterval(3600)))

        do {
            let first = try ModelContainer(for: Self.schema, configurations: ModelConfiguration(schema: Self.schema, url: url, cloudKitDatabase: .none))
            try seedEditableCache(in: first.mainContext)
            let repository = repository(store, context: first.mainContext, saveDelay: .seconds(60))
            repository.update { $0.weeklyDeficitPoints = 9 }
            #expect(store.saveAttempts == 0)
        }

        let second = try ModelContainer(for: Self.schema, configurations: ModelConfiguration(schema: Self.schema, url: url, cloudKitDatabase: .none))
        let restarted = repository(store, context: second.mainContext, saveDelay: .seconds(60))

        #expect(restarted.settings.weeklyDeficitPoints == 9)
        #expect(restarted.hasUnsavedChanges)

        await restarted.refresh()

        #expect(store.savedSettings.map(\.weeklyDeficitPoints) == [9])
        #expect(restarted.settings.weeklyDeficitPoints == 9)
        #expect(restarted.hasUnsavedChanges == false)
        #expect(try cachedSettings(in: second.mainContext)?.settings?.weeklyDeficitPoints == 9)
    }

    @Test func refreshDuringEditKeepsEdit() async throws {
        try seedEditableCache()
        let store = FakeAlertStore()
        store.settingsRecordToReturn = CloudRecords.record(settings(deficit: 5, updatedAt: now.addingTimeInterval(3600)))
        store.suspendFetches()
        let repository = repository(store, saveDelay: .seconds(60))

        let refreshing = Task { await repository.refresh() }
        await store.waitUntilFetchSuspended()
        repository.update { $0.weeklyDeficitPoints = 9 }
        store.resumeFetches()
        await refreshing.value

        #expect(repository.settings.weeklyDeficitPoints == 9)
        #expect(repository.hasUnsavedChanges)
        await repository.flushPendingSave()
        #expect(store.savedSettings.map(\.weeklyDeficitPoints) == [9])
    }

    @Test func failedSaveStaysDirty() async throws {
        try seedEditableCache()
        let store = FakeAlertStore()
        store.failSaves(with: FakeAlertStoreError(message: "save failed"))
        let repository = repository(store)

        repository.update { $0.weeklyDeficitPoints = 9 }
        await repository.flushPendingSave()

        #expect(repository.hasUnsavedChanges)
        #expect(repository.lastError == "save failed")
        #expect(try cachedSettings(in: context)?.isDirty == true)
        #expect(store.savedSettings.isEmpty)

        store.stopFailingSaves()
        await repository.refresh()

        #expect(store.savedSettings.map(\.weeklyDeficitPoints) == [9])
        #expect(repository.hasUnsavedChanges == false)
        #expect(repository.lastError == nil)
        #expect(try cachedSettings(in: context)?.isDirty == false)
    }

    @Test func editDuringInFlightSaveSavesNewestLast() async throws {
        try seedEditableCache()
        let store = FakeAlertStore()
        store.suspendSaves()
        let repository = repository(store)

        repository.update { $0.weeklyDeficitPoints = 6 }
        let flushing = Task { await repository.flushPendingSave() }
        await store.waitUntilSaveSuspended()
        repository.update { $0.weeklyDeficitPoints = 7 }
        store.resumeSaves()
        await flushing.value
        await repository.flushPendingSave()

        #expect(store.savedSettings.map(\.weeklyDeficitPoints) == [6, 7])
        #expect(repository.hasUnsavedChanges == false)
        #expect(try cachedSettings(in: context)?.isDirty == false)
        #expect(try cachedSettings(in: context)?.settings?.weeklyDeficitPoints == 7)
    }

    @Test func refreshFailureKeepsCacheAndReportsError() async throws {
        context.insert(CachedAlertSettings(settings(deficit: 12, updatedAt: now), isDirty: false))
        context.insert(CachedAlert(event("a", firedAt: now.addingTimeInterval(-3600))))
        try context.save()
        let store = FakeAlertStore()
        store.failFetches(with: FakeAlertStoreError(message: "offline"))
        let repository = repository(store)

        await repository.refresh()

        #expect(repository.lastError == "offline")
        #expect(repository.settings.weeklyDeficitPoints == 12)
        #expect(repository.days.flatMap(\.events).map(\.key) == ["a"])
        #expect(try context.fetchCount(FetchDescriptor<CachedAlert>()) == 1)
    }

    @Test func cancelledRefreshLeavesNoError() async {
        for error: any Error in [CancellationError(), CKError(.operationCancelled)] {
            let store = FakeAlertStore()
            store.failFetches(with: error)
            let repository = repository(store)

            await repository.refresh()

            #expect(repository.lastError == nil)
        }
    }

    @Test func clearHistoryCacheKeepsSettings() async throws {
        context.insert(CachedAlertSettings(settings(deficit: 12, updatedAt: now.addingTimeInterval(-600)), isDirty: false))
        context.insert(CachedAlert(event("stale", firedAt: now.addingTimeInterval(-3600))))
        try context.save()
        let store = FakeAlertStore()
        store.seed(event("fresh", firedAt: now.addingTimeInterval(-60)))
        store.settingsRecordToReturn = CloudRecords.record(settings(deficit: 30, updatedAt: now))
        let repository = repository(store)

        await repository.clearHistoryCache()

        #expect(try context.fetch(FetchDescriptor<CachedAlert>()).map(\.key) == ["fresh"])
        #expect(repository.days.flatMap(\.events).map(\.key) == ["fresh"])
        #expect(repository.settings.weeklyDeficitPoints == 12)
        #expect(try cachedSettings(in: context)?.settings?.weeklyDeficitPoints == 12)
        #expect(try context.fetchCount(FetchDescriptor<CachedAlertSettings>()) == 1)
    }
}
