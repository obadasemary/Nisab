import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor
struct AlertsRepositorySyncTests {
    private let container: ModelContainer
    private let now: Date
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
        saveDelay: Duration = .zero,
        retryDelay: Duration = .seconds(60)
    ) -> AlertsRepository {
        AlertsRepository(store: store, context: context, saveDelay: saveDelay, retryDelay: retryDelay, defaults: defaults) { [now] in now }
    }

    private func seedCache(deficit: Int = 5, isDirty: Bool = false) throws {
        context.insert(CachedAlertSettings(AlertSettings(weeklyDeficitPoints: deficit, updatedAt: now.addingTimeInterval(-600)), isDirty: isDirty))
        try context.save()
    }

    private func cachedRow() throws -> CachedAlertSettings? {
        try context.fetch(FetchDescriptor<CachedAlertSettings>()).first
    }

    @Test func uploadFailureDuringRefreshKeepsBothBanners() async throws {
        try seedCache()
        let store = FakeAlertStore()
        store.failSaves(with: FakeAlertStoreError(message: "save failed"))
        store.suspendFetches()
        let repository = repository(store)

        let refreshing = Task { await repository.refresh() }
        await store.waitUntilFetchSuspended()
        repository.update { $0.weeklyDeficitPoints = 9 }
        await repository.flushPendingSave()
        #expect(repository.lastError == "save failed")
        store.resumeFetches()
        await refreshing.value

        #expect(repository.lastError == "save failed")
        #expect(repository.hasUnsavedChanges)
        #expect(repository.settings.weeklyDeficitPoints == 9)
    }

    @Test func clearHistoryCacheKeepsUploadError() async throws {
        try seedCache()
        let store = FakeAlertStore()
        store.failSaves(with: FakeAlertStoreError(message: "save failed"))
        let repository = repository(store)

        repository.update { $0.weeklyDeficitPoints = 9 }
        await repository.flushPendingSave()
        await repository.clearHistoryCache()

        #expect(repository.lastError == "save failed")
        #expect(repository.hasUnsavedChanges)
    }

    @Test func missingCloudRecordUploadsCleanCachedSettings() async throws {
        try seedCache(deficit: 12)
        let store = FakeAlertStore()
        let repository = repository(store)

        await repository.refresh()

        #expect(store.savedSettings.map(\.weeklyDeficitPoints) == [12])
        #expect(repository.settings.weeklyDeficitPoints == 12)
        #expect(repository.hasUnsavedChanges == false)
        #expect(try cachedRow()?.isDirty == false)
        #expect(repository.lastError == nil)
    }

    @Test func flushUploadsAPendingEditAtOnce() async throws {
        try seedCache()
        let store = FakeAlertStore()
        let repository = repository(store, saveDelay: .seconds(60))

        repository.update { $0.weeklyDeficitPoints = 9 }
        await repository.flushPendingSave()

        #expect(store.savedSettings.map(\.weeklyDeficitPoints) == [9])
        #expect(repository.hasUnsavedChanges == false)
    }

    @Test func cachedSettingsOfTheOtherEnvironmentAreIgnored() throws {
        let row = CachedAlertSettings(AlertSettings(weeklyDeficitPoints: 12, updatedAt: now), isDirty: true)
        row.id = CachedAlertSettings.currentID == "latest-Development" ? "latest-Production" : "latest-Development"
        context.insert(row)
        try context.save()

        let repository = repository(FakeAlertStore())

        #expect(CachedAlertSettings.currentID == "latest-Development")
        #expect(repository.settings == .defaults)
        #expect(repository.hasUnsavedChanges == false)
        #expect(repository.canEdit == false)
    }

    @Test func editsWaitForTheFirstCloudRead() async throws {
        let store = FakeAlertStore()
        store.settingsRecordToReturn = CloudRecords.record(AlertSettings(weeklyDeficitPoints: 9, updatedAt: now.addingTimeInterval(-600)))
        let repository = repository(store)

        #expect(repository.canEdit == false)
        repository.update { $0.weeklyDeficitPoints = 20 }
        await repository.flushPendingSave()

        #expect(repository.settings == .defaults)
        #expect(repository.hasUnsavedChanges == false)
        #expect(store.saveAttempts == 0)
        #expect(try cachedRow() == nil)

        await repository.refresh()

        #expect(repository.canEdit)
        #expect(repository.settings.weeklyDeficitPoints == 9)
        repository.update { $0.weeklyDeficitPoints = 12 }
        await repository.flushPendingSave()
        #expect(store.savedSettings.map(\.weeklyDeficitPoints) == [12])
    }

    @Test func failedRefreshKeepsEditsLocked() async throws {
        let store = FakeAlertStore()
        store.failFetches(with: FakeAlertStoreError(message: "offline"))
        let repository = repository(store)

        await repository.refresh()

        #expect(repository.canEdit == false)
        #expect(repository.lastError == "offline")
    }

    @Test func cachedRowAllowsEditsBeforeRefresh() throws {
        try seedCache()

        #expect(repository(FakeAlertStore()).canEdit)
    }

    @Test func failedSaveIsRetriedAfterDelay() async throws {
        try seedCache()
        let store = FakeAlertStore()
        store.failSaves(with: FakeAlertStoreError(message: "save failed"))
        let repository = repository(store, retryDelay: .milliseconds(50))

        repository.update { $0.weeklyDeficitPoints = 9 }
        await repository.flushPendingSave()
        #expect(store.saveAttempts == 1)
        #expect(repository.hasUnsavedChanges)
        store.stopFailingSaves()

        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while repository.hasUnsavedChanges, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }

        #expect(store.saveAttempts == 2)
        #expect(store.savedSettings.map(\.weeklyDeficitPoints) == [9])
        #expect(repository.hasUnsavedChanges == false)
        #expect(repository.lastError == nil)
        #expect(try cachedRow()?.isDirty == false)
    }

    @Test func failedUploadDuringRefreshKeepsError() async throws {
        try seedCache()
        let store = FakeAlertStore()
        store.failSaves(with: FakeAlertStoreError(message: "save failed"))
        let repository = repository(store, saveDelay: .seconds(60))

        repository.update { $0.weeklyDeficitPoints = 9 }
        await repository.refresh()

        #expect(repository.lastError == "save failed")
        #expect(repository.hasUnsavedChanges)
        #expect(repository.settings.weeklyDeficitPoints == 9)
        #expect(store.saveAttempts == 1)
    }

    @Test func undecodableDirtySettingsAreNotUploaded() async throws {
        let row = CachedAlertSettings(.defaults, isDirty: true)
        row.settingsJSON = Data("not json".utf8)
        context.insert(row)
        try context.save()
        let store = FakeAlertStore()
        let repository = repository(store)

        #expect(repository.settings == .defaults)
        #expect(repository.hasUnsavedChanges == false)

        await repository.refresh()

        #expect(store.saveAttempts == 0)
        #expect(repository.hasUnsavedChanges == false)
    }
}
