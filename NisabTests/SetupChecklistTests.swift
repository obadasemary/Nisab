import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor
@Suite struct SetupChecklistTests {
    private let healthyJSON = #"[{"provider":"codex","usage":{"primary":{"usedPercent":10}}}]"#
    private let failedJSON = #"[{"provider":"codex","error":{"message":"Signed out"}}]"#

    @Test func checklistHiddenAfterFirstHealthyReading() throws {
        try withDefaults { defaults in
            let progress = SetupProgress(defaults: defaults)
            #expect(screen(progress) == .checklist(PhoneSetup(heartbeat: nil, snapshot: nil)))

            let snapshot = try snapshot(healthyJSON)
            record(progress, snapshot: snapshot)

            #expect(progress.setupCompleted)
            #expect(screen(progress, snapshot: snapshot) == .cards(snapshot))
        }
    }

    @Test func allProvidersFailingLaterKeepsCards() throws {
        try withDefaults { defaults in
            let progress = SetupProgress(defaults: defaults)
            record(progress, snapshot: try snapshot(healthyJSON))

            let failed = try snapshot(failedJSON)
            record(progress, snapshot: failed)
            let screen = screen(progress, snapshot: failed)

            #expect(progress.setupCompleted)
            #expect(screen == .cards(failed))
            #expect(screen.bannerMessages(state: .loaded, heartbeat: nil, staleMessage: "Older data") == [BannerMessage(text: "Older data")])
        }
    }

    @Test func cachedHealthySnapshotCompletesSetupEvenIfCodexBarIsNowMissing() throws {
        try withDefaults { defaults in
            let container = try makeContainer()
            let healthy = try snapshot(healthyJSON)
            container.mainContext.insert(CachedSnapshot(healthy))
            try container.mainContext.save()
            let repository = SnapshotRepository(store: FakeCloudStore(), context: container.mainContext)
            let progress = SetupProgress(defaults: defaults)
            let heartbeat = heartbeat(lastError: HelperError.codexBarMissing.wireText)

            #expect(!PhoneSetup(heartbeat: heartbeat, snapshot: repository.snapshot).firstReading)
            record(progress, snapshot: repository.snapshot)

            #expect(progress.setupCompleted)
            #expect(screen(progress, snapshot: repository.snapshot, heartbeat: heartbeat) == .cards(healthy))
        }
    }

    @Test func storedHistoryCompletesSetupWhenAllProvidersFail() throws {
        try withDefaults { defaults in
            let container = try makeContainer()
            let usage = try #require(snapshot(healthyJSON).providers.first)
            let point = HistoryPoint(usage, capturedAt: .distantPast)
            container.mainContext.insert(try CachedHistory(provider: point.provider, coveredFrom: point.capturedAt, points: [point]))
            try container.mainContext.save()
            let history = HistoryRepository(store: FakeCloudStore(), context: container.mainContext)
            let failed = try snapshot(failedJSON)
            let progress = SetupProgress(defaults: defaults)

            record(progress, snapshot: failed, history: history.points)

            #expect(progress.setupCompleted)
            #expect(screen(progress, snapshot: failed) == .cards(failed))
        }
    }

    @Test func cachedReadingCompletesSetupBeforeAFailingRefresh() async throws {
        let suite = "SetupChecklistTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let container = try makeContainer()
        container.mainContext.insert(CachedSnapshot(try snapshot(healthyJSON)))
        try container.mainContext.save()
        let store = FakeCloudStore()
        store.seed(CloudRecords.record(try snapshot(failedJSON)))
        let repository = SnapshotRepository(store: store, context: container.mainContext)
        let history = HistoryRepository(store: store, context: container.mainContext)
        let progress = SetupProgress(defaults: defaults, cachedSnapshot: repository.snapshot, cachedHistory: history.points)

        await repository.refresh()

        let failed = try #require(repository.snapshot)
        #expect(failed.providers.allSatisfy { $0.error != nil })
        #expect(defaults.bool(forKey: "setupCompleted"))
        #expect(screen(progress, snapshot: failed) == .cards(failed))
    }

    @Test func emptyCacheLeavesSetupUnfinished() throws {
        try withDefaults { defaults in
            #expect(!SetupProgress(defaults: defaults, cachedSnapshot: nil, cachedHistory: [:]).setupCompleted)
        }
    }

    @Test func setupCompletionSurvivesNewInstance() throws {
        try withDefaults { defaults in
            let progress = SetupProgress(defaults: defaults)
            record(progress, snapshot: try snapshot(healthyJSON))
            record(progress, snapshot: nil)

            #expect(defaults.bool(forKey: "setupCompleted"))
            #expect(SetupProgress(defaults: defaults).setupCompleted)
        }
    }

    @Test func failedOnlySnapshotOnNewInstallShowsChecklist() throws {
        try withDefaults { defaults in
            let progress = SetupProgress(defaults: defaults)
            let failed = try snapshot(failedJSON)
            record(progress, snapshot: failed, history: ["codex": []])

            #expect(!progress.setupCompleted)
            #expect(screen(progress, snapshot: failed) == .checklist(PhoneSetup(heartbeat: nil, snapshot: failed)))
        }
    }

    @Test func completedWithoutSnapshotShowsWaiting() throws {
        try withDefaults { defaults in
            let progress = SetupProgress(defaults: defaults)
            record(progress, snapshot: try snapshot(healthyJSON))

            let screen = screen(progress)
            let message = SnapshotRepository.notAuthenticatedMessage
            #expect(screen == .waiting)
            #expect(screen.bannerMessages(state: .error(message), heartbeat: nil, staleMessage: nil) == [BannerMessage(text: message)])
        }
    }

    @Test(.comparesWithEnglish) func rowsShowTheFirstUnfinishedStepInProgress() throws {
        let new = SetupChecklistModel(setup: PhoneSetup(heartbeat: nil, snapshot: nil))
        #expect(new.rows.map(\.state) == [.inProgress, .notYet, .notYet])
        #expect(new.rows.map(\.state.title) == ["In progress", "Not yet", "Not yet"])
        #expect(new.rows.map(\.accessibilityLabel) == ["Mac found, in progress", "CodexBar ready, not yet", "First reading, not yet"])

        let found = SetupChecklistModel(setup: PhoneSetup(heartbeat: heartbeat(), snapshot: nil))
        #expect(found.rows.map(\.state) == [.done, .inProgress, .notYet])
        #expect(found.rows.first?.detail == "Studio")
        #expect(found.rows.first?.accessibilityLabel == "Mac found, done, Studio")

        let failed = try snapshot(failedJSON)
        let waiting = SetupChecklistModel(setup: PhoneSetup(heartbeat: nil, snapshot: failed))
        #expect(waiting.rows.map(\.state) == [.done, .done, .inProgress])
        #expect(waiting.rows.last?.accessibilityLabel == "First reading, in progress")

        let healthy = try snapshot(healthyJSON)
        let complete = SetupChecklistModel(setup: PhoneSetup(heartbeat: nil, snapshot: healthy))
        #expect(complete.rows.map(\.state) == [.done, .done, .done])
        #expect(complete.rows.last?.accessibilityLabel == "First reading, done")
    }

    @Test(.comparesWithEnglish) func checklistRowsHaveStableIDs() {
        let rows = SetupChecklistModel(setup: PhoneSetup(heartbeat: nil, snapshot: nil)).rows
        #expect(rows.map(\.id) == [.mac, .codexBar, .firstReading])
        #expect(rows.map(\.title) == ["Mac found", "CodexBar ready", "First reading"])
    }

    @Test func sendLinkShowsOnlyUntilMacIsFound() throws {
        let new = SetupChecklistModel(setup: PhoneSetup(heartbeat: nil, snapshot: nil))
        let found = SetupChecklistModel(setup: PhoneSetup(heartbeat: heartbeat(), snapshot: nil))
        let fromSnapshot = SetupChecklistModel(setup: PhoneSetup(heartbeat: nil, snapshot: try snapshot(failedJSON)))

        #expect(new.showsSendLink)
        #expect(!found.showsSendLink)
        #expect(!fromSnapshot.showsSendLink)
        #expect(HelperDownload.url.absoluteString == "https://github.com/obadasemary/Nisab/releases/latest/download/NisabBridge.dmg")
    }

    @Test(.comparesWithEnglish) func checklistUsesHintInsteadOfMissingCodexBarBanner() throws {
        let heartbeat = heartbeat(lastError: HelperError.codexBarMissing.wireText, compatibility: .degraded)
        let setup = PhoneSetup(heartbeat: heartbeat, snapshot: nil)
        let message = SnapshotRepository.notAuthenticatedMessage
        let compatibility = try #require(CompatibilityText.banner(heartbeat))
        let checklist = LimitsScreen.checklist(setup)

        #expect(setup.hint == .installCodexBar)
        #expect(checklist.bannerMessages(state: .error(message), heartbeat: heartbeat, staleMessage: nil) == banners(message, compatibility))
        #expect(checklist.bannerMessages(state: .error("Fetch failed"), heartbeat: heartbeat, staleMessage: nil) == banners("Fetch failed", compatibility))
        #expect(LimitsScreen.waiting.bannerMessages(state: .empty, heartbeat: heartbeat, staleMessage: nil) == banners(HelperError.codexBarMissing.wireText, compatibility))
    }

    @Test(.comparesWithEnglish) func unknownHelperErrorStaysInTheBanner() {
        let heartbeat = heartbeat(lastError: "exit 3: boom")
        let checklist = LimitsScreen.checklist(PhoneSetup(heartbeat: heartbeat, snapshot: nil))
        #expect(checklist.bannerMessages(state: .empty, heartbeat: heartbeat, staleMessage: nil) == banners("exit 3: boom"))
        #expect(LimitsScreen.waiting.bannerMessages(state: .empty, heartbeat: heartbeat, staleMessage: nil) == banners("exit 3: boom"))
    }

    @Test func refreshIntervalReturnsToNormalAfterSetup() throws {
        try withDefaults { defaults in
            let progress = SetupProgress(defaults: defaults)
            #expect(screen(progress).refreshInterval == .seconds(10))

            let snapshot = try snapshot(healthyJSON)
            record(progress, snapshot: snapshot)

            #expect(screen(progress, snapshot: snapshot).refreshInterval == .seconds(60))
            #expect(screen(progress).refreshInterval == .seconds(60))
            #expect(LimitsView.refreshInterval == .seconds(60))
        }
    }

    private func banners(_ texts: String...) -> [BannerMessage] {
        texts.map { BannerMessage(text: $0) }
    }

    private func withDefaults(_ run: (UserDefaults) throws -> Void) throws {
        let suite = "SetupChecklistTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        try run(defaults)
    }

    private func snapshot(_ json: String) throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: .distantPast, cliVersion: "1", macName: "Studio", usageJSON: Data(json.utf8))
    }

    private func heartbeat(lastError: String? = nil, compatibility: CompatibilityVerdict? = nil) -> Heartbeat {
        Heartbeat(lastSeenAt: .distantPast, macName: "Studio", helperVersion: "1", lastError: lastError, compatibility: compatibility)
    }

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: CachedSnapshot.self, CachedHeartbeat.self, CachedHistory.self, CachedProviderReading.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
    }

    private func record(_ progress: SetupProgress, snapshot: UsageSnapshot?, history: [String: [HistoryPoint]] = [:]) {
        progress.recordCompletion(if: SetupProgress.hasCompletionEvidence(snapshot: snapshot, history: history))
    }

    private func screen(_ progress: SetupProgress, snapshot: UsageSnapshot? = nil, heartbeat: Heartbeat? = nil) -> LimitsScreen {
        LimitsScreen(snapshot: snapshot, heartbeat: heartbeat, setupCompleted: progress.setupCompleted)
    }
}
