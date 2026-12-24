import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor
struct AlertSettingsMirrorTests {
    private let container: ModelContainer
    private let defaults: UserDefaults
    private let now = Date(timeIntervalSince1970: 1_793_214_000)

    init() throws {
        container = try ModelContainer(
            for: Schema([CachedAlert.self, CachedAlertSettings.self]),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
    }

    private func repository() -> AlertsRepository {
        AlertsRepository(store: FakeAlertStore(), context: container.mainContext, saveDelay: .seconds(60), defaults: defaults) { [now] in now }
    }

    @Test func roundTrips() {
        var settings = AlertSettings.defaults
        settings.sessionThresholds = [90]
        settings.updatedAt = now

        AlertSettingsMirror.write(settings, to: defaults)

        #expect(defaults.data(forKey: "alertSettingsMirror") != nil)
        #expect(AlertSettingsMirror.read(from: defaults) == settings)
    }

    @Test func unreadableMirrorIsNil() {
        #expect(AlertSettingsMirror.read(from: defaults) == nil)
        defaults.set(Data("nope".utf8), forKey: "alertSettingsMirror")
        #expect(AlertSettingsMirror.read(from: defaults) == nil)
    }

    @Test func initMirrorsCachedSettings() throws {
        let cached = AlertSettings(weeklyDeficitPoints: 9, updatedAt: now.addingTimeInterval(-600))
        container.mainContext.insert(CachedAlertSettings(cached, isDirty: false))
        try container.mainContext.save()

        _ = repository()

        #expect(AlertSettingsMirror.read(from: defaults) == cached)
    }

    @Test func initWithoutCacheWritesNoMirror() {
        let repository = repository()

        #expect(AlertSettingsMirror.read(from: defaults) == nil)
        #expect(!repository.hasKnownSettings)
    }

    @Test func refreshWithoutRecordMirrorsDefaults() async {
        let repository = repository()

        await repository.refresh()

        #expect(repository.hasKnownSettings)
        #expect(AlertSettingsMirror.read(from: defaults) == .defaults)
    }

    @Test func failedRefreshWithoutCacheWritesNoMirror() async {
        let store = FakeAlertStore()
        store.failFetches(with: FakeAlertStoreError(message: "offline"))
        let repository = AlertsRepository(store: store, context: container.mainContext, saveDelay: .seconds(60), defaults: defaults) { [now] in now }

        await repository.refresh()

        #expect(!repository.hasKnownSettings)
        #expect(AlertSettingsMirror.read(from: defaults) == nil)
    }

    @Test func storingSettingsUpdatesMirror() throws {
        container.mainContext.insert(CachedAlertSettings(AlertSettings(updatedAt: now.addingTimeInterval(-600)), isDirty: false))
        try container.mainContext.save()
        let repository = repository()

        repository.update { $0.sessionThresholds = [95] }

        #expect(AlertSettingsMirror.read(from: defaults)?.sessionThresholds == [95])
        #expect(AlertSettingsMirror.read(from: defaults) == repository.settings)
    }
}
