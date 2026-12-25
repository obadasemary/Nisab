import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

private let t0 = Date(timeIntervalSince1970: 1_798_000_000)

@MainActor
struct CloudDataDeletionTests {
    @Test func clearsICloudAndEveryCopyOnThisDevice() async throws {
        let rig = try Rig()
        #expect(try rig.cachedRows() == 7)

        await rig.app.deletion.run()

        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.erase.names.isEmpty)
        #expect(try rig.cachedRows() == 0)
        #expect(rig.app.snapshots.snapshot == nil)
        #expect(rig.app.snapshots.heartbeat == nil)
        #expect(rig.app.snapshots.lastHealthyReadings.isEmpty)
        #expect(rig.app.costs.histories.isEmpty)
        #expect(rig.app.history.points.isEmpty)
        #expect(rig.app.alerts.days.isEmpty)
        #expect(rig.app.alerts.settings == .defaults)
        #expect(rig.app.remote.availability == .unknown)
        #expect(rig.widgetFile.load() == nil)
        #expect(rig.defaults.data(forKey: AlertSettingsMirror.key) == nil)
        #expect(rig.defaults.dictionary(forKey: DeviceRegistration.key) == nil)
    }

    @Test func nothingUploadsAgainUntilAMacPublishes() async throws {
        let rig = try Rig()
        await rig.app.deletion.run()

        await rig.open(rig.app, at: 7_200)
        await rig.receivePush(rig.app)
        let reopened = rig.makeApp()
        #expect(reopened.deletion.state == .idle)
        await rig.open(reopened, at: 90_000)
        await rig.receivePush(reopened)
        await rig.open(reopened, at: 180_000)

        #expect(rig.alertStore.saveAttempts == 0)
        #expect(await rig.remoteStore.saved.isEmpty)
        #expect(try rig.cachedRows() == 0)
    }

    @Test func setsUpAgainLikeANewInstall() async throws {
        let rig = try Rig()
        await rig.app.deletion.run()
        let app = rig.makeApp()
        await rig.open(app, at: 60)

        rig.cloud.seed(CloudRecords.record(try Rig.snapshot(at: t0 + 100)))
        rig.cloud.seed(CloudRecords.record(Rig.heartbeat(at: t0 + 100)))
        await rig.open(app, at: 120)
        await rig.open(app, at: 180)

        #expect(app.snapshots.snapshot?.generatedAt == t0 + 100)
        #expect(await rig.remoteStore.saved.map(\.recordType) == [CloudRecords.RemoteDevice.type])
        #expect(rig.alertStore.saveAttempts == 0)

        app.alerts.update { $0.weeklyDeficitPoints = 9 }
        await app.alerts.flushPendingSave()
        #expect(rig.alertStore.savedSettings.map(\.weeklyDeficitPoints) == [9])

        await rig.open(rig.makeApp(), at: 7_200)
        #expect(await rig.remoteStore.saved.count == 2)
    }

    @Test func waitsForSettingsAlreadyOnTheirWay() async throws {
        let rig = try Rig()
        rig.alertStore.suspendSaves()
        rig.app.alerts.update { $0.weeklyDeficitPoints = 9 }
        await rig.alertStore.waitUntilSaveSuspended()

        let run = Task { await rig.app.deletion.run() }
        while rig.app.deletion.state != .deleting { await Task.yield() }
        for _ in 0..<50 { await Task.yield() }
        #expect(rig.erase.listCount == 0)

        rig.alertStore.resumeSaves()
        await run.value
        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.alertStore.saveAttempts == 1)
        #expect(try rig.cachedRows() == 0)
    }

    @Test func waitsForADeviceRecordAlreadyOnItsWay() async throws {
        let rig = try Rig()
        await rig.remoteStore.holdSaves()
        let registering = Task { await rig.app.remote.registerDevice(Rig.device(at: 7_200)) }
        while await !rig.remoteStore.isHolding { await Task.yield() }

        let run = Task { await rig.app.deletion.run() }
        while rig.app.deletion.state != .deleting { await Task.yield() }
        for _ in 0..<50 { await Task.yield() }
        #expect(rig.erase.listCount == 0)

        await rig.remoteStore.releaseSaves()
        await run.value
        await registering.value
        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.defaults.dictionary(forKey: DeviceRegistration.key) == nil)
    }

    @Test func anEditWaitingToBeSavedIsNotUploaded() async throws {
        let rig = try Rig(saveDelay: .milliseconds(50))
        rig.app.alerts.update { $0.weeklyDeficitPoints = 9 }
        await rig.app.deletion.run()
        try await Task.sleep(for: .milliseconds(120))
        #expect(rig.alertStore.saveAttempts == 0)
        #expect(!rig.app.alerts.hasUnsavedChanges)
    }

    @Test func aRefreshAlreadyRunningBringsNothingBack() async throws {
        let rig = try Rig()
        rig.alertStore.settingsRecordToReturn = CloudRecords.record(AlertSettings(weeklyDeficitPoints: 20, updatedAt: t0 + 10))
        rig.alertStore.seed(Rig.alert)
        rig.alertStore.suspendFetches()
        let refresh = Task { await rig.app.alerts.refresh() }
        await rig.alertStore.waitUntilFetchSuspended()

        await rig.app.deletion.run()
        rig.alertStore.settingsRecordToReturn = nil
        rig.alertStore.resumeFetches()
        await refresh.value

        #expect(try rig.cachedRows() == 0)
        #expect(rig.app.alerts.settings == .defaults)
        await rig.app.alerts.refresh()
        #expect(rig.alertStore.saveAttempts == 0)
    }

    @Test func blocksEditsAndRequestsWhileDeleting() async throws {
        let rig = try Rig()
        rig.erase.holdDeletes()
        let run = Task { await rig.app.deletion.run() }
        while !rig.erase.isHolding { await Task.yield() }

        await rig.app.alerts.refresh()
        rig.app.alerts.update { $0.weeklyDeficitPoints = 9 }
        await rig.app.alerts.flushPendingSave()
        await rig.app.remote.syncNow()
        await rig.app.remote.registerDevice(Rig.device(at: 7_200))
        await rig.app.deletion.run()
        #expect(rig.app.deletion.state == .deleting)

        rig.erase.releaseDeletes()
        await run.value
        #expect(rig.app.deletion.state == .deleted)
        #expect(rig.alertStore.saveAttempts == 0)
        #expect(await rig.remoteStore.saved.isEmpty)
    }

    @Test func offlineChangesNothing() async throws {
        let rig = try Rig(saveDelay: .seconds(60))
        rig.app.alerts.update { $0.weeklyDeficitPoints = 9 }
        rig.erase.failLists(with: CKError(.networkUnavailable))
        await rig.app.deletion.run()

        #expect(rig.app.deletion.state == .failed(.notStarted))
        #expect(rig.erase.deleted.isEmpty)
        #expect(try rig.cachedRows() == 7)
        await rig.app.alerts.flushPendingSave()
        #expect(rig.alertStore.savedSettings.map(\.weeklyDeficitPoints) == [9])
        await rig.app.remote.registerDevice(Rig.device(at: 7_200))
        #expect(await rig.remoteStore.saved.count == 1)
    }

    @Test func aPartialDeletionSaysSoAndCanBeFinished() async throws {
        let rig = try Rig()
        rig.erase.failDeletes(with: CKError(.networkFailure))
        await rig.app.deletion.run()
        #expect(rig.app.deletion.state == .failed(.unfinished))

        let reopened = rig.makeApp()
        #expect(reopened.deletion.state == .failed(.unfinished))
        await rig.open(reopened, at: 7_200)
        #expect(rig.alertStore.saveAttempts == 0)
        #expect(await rig.remoteStore.saved.isEmpty)

        rig.erase.failLists(with: CKError(.networkUnavailable))
        await reopened.deletion.run()
        #expect(reopened.deletion.state == .failed(.unfinished))

        rig.erase.failLists(with: nil)
        rig.erase.failDeletes(with: nil)
        await reopened.deletion.run()
        #expect(reopened.deletion.state == .deleted)
        #expect(try rig.cachedRows() == 0)
        #expect(rig.makeApp().deletion.state == .idle)
    }

    @Test func aMacStillPublishingIsNotASuccess() async throws {
        let rig = try Rig()
        rig.erase.keepRepublishing()
        await rig.app.deletion.run()
        #expect(rig.app.deletion.state == .failed(.recordsLeft))
    }

    @Test func sampleDataHasNoDeletion() throws {
        #expect(try AppSession.demo(now: t0).deletion == nil)
    }

    @Test func theSetupGuideComesBack() throws {
        let defaults = try #require(UserDefaults(suiteName: "CloudDataDeletionTests-\(UUID())"))
        let progress = SetupProgress(defaults: defaults)
        progress.recordCompletion(if: true)
        progress.reset()
        #expect(!progress.setupCompleted)
        #expect(!SetupProgress(defaults: defaults).setupCompleted)
        progress.recordCompletion(if: true)
        #expect(progress.setupCompleted)
    }
}

@MainActor
private struct Rig {
    struct App {
        let snapshots: SnapshotRepository
        let costs: CostRepository
        let history: HistoryRepository
        let alerts: AlertsRepository
        let remote: RemoteRepository
        let deletion: CloudDataDeletion
    }

    let erase = FakeEraseStore()
    let cloud = FakeCloudStore()
    let alertStore = FakeAlertStore()
    let remoteStore = FakeRemoteStore()
    let defaults: UserDefaults
    let widgetFile: SnapshotFileStore
    let app: App
    private let container: ModelContainer
    private let saveDelay: Duration

    init(saveDelay: Duration = .zero) throws {
        self.saveDelay = saveDelay
        defaults = try #require(UserDefaults(suiteName: "CloudDataDeletionTests-\(UUID())"))
        let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
        let folder = FileManager.default.temporaryDirectory.appending(path: "CloudDataDeletionTests-\(UUID())")
        widgetFile = SnapshotFileStore(url: folder.appending(path: "snapshot.json"))

        let context = container.mainContext
        let snapshot = try Self.snapshot(at: t0)
        context.insert(CachedSnapshot(snapshot))
        context.insert(CachedHeartbeat(Self.heartbeat(at: t0)))
        context.insert(try CachedCostHistory(CostHistory(cost: ProviderCost(provider: "codex", daily: []), capturedAt: t0, timeZone: .gmt)))
        context.insert(try CachedHistory(provider: "codex", coveredFrom: t0, points: []))
        context.insert(CachedAlert(Self.alert))
        context.insert(CachedAlertSettings(AlertSettings(weeklyDeficitPoints: 12, updatedAt: t0), isDirty: false))
        try context.save()
        try widgetFile.save(snapshot)
        DeviceRegistration(Self.device(at: 0)).save(in: defaults)
        app = Self.makeApp(erase, cloud, alertStore, remoteStore, context, defaults, widgetFile, saveDelay)
    }

    func makeApp() -> App {
        Self.makeApp(erase, cloud, alertStore, remoteStore, container.mainContext, defaults, widgetFile, saveDelay)
    }

    private static func makeApp(
        _ erase: FakeEraseStore, _ cloud: FakeCloudStore, _ alertStore: FakeAlertStore, _ remoteStore: FakeRemoteStore,
        _ context: ModelContext, _ defaults: UserDefaults, _ widgetFile: SnapshotFileStore, _ saveDelay: Duration
    ) -> App {
        let publisher = WidgetSnapshotPublisher(store: widgetFile, reload: {})
        let snapshots = SnapshotRepository(store: cloud, context: context, now: { t0 }, widgetPublisher: publisher)
        let costs = CostRepository(store: cloud, context: context, now: { t0 })
        let history = HistoryRepository(store: cloud, context: context, now: { t0 })
        let alerts = AlertsRepository(store: alertStore, context: context, saveDelay: saveDelay, defaults: defaults) { t0 }
        let remote = RemoteRepository(store: remoteStore, snapshots: snapshots, defaults: defaults)
        let deletion = CloudDataDeletion(
            store: erase, snapshots: snapshots, costs: costs, history: history, alerts: alerts, remote: remote, defaults: defaults
        )
        return App(snapshots: snapshots, costs: costs, history: history, alerts: alerts, remote: remote, deletion: deletion)
    }

    func open(_ app: App, at seconds: TimeInterval) async {
        await app.remote.registerDevice(Self.device(at: seconds))
        await receivePush(app)
        await app.remote.refresh()
    }

    func receivePush(_ app: App) async {
        await app.snapshots.refresh()
        await app.alerts.refresh()
        await app.alerts.flushPendingSave()
    }

    func cachedRows() throws -> Int {
        let context = container.mainContext
        return try context.fetchCount(FetchDescriptor<CachedSnapshot>()) + context.fetchCount(FetchDescriptor<CachedHeartbeat>())
            + context.fetchCount(FetchDescriptor<CachedProviderReading>()) + context.fetchCount(FetchDescriptor<CachedCostHistory>())
            + context.fetchCount(FetchDescriptor<CachedHistory>()) + context.fetchCount(FetchDescriptor<CachedAlert>())
            + context.fetchCount(FetchDescriptor<CachedAlertSettings>())
    }

    static let alert = AlertEvent(
        key: "codex", firedAt: t0 - 60, provider: "codex", kind: .sessionReset, threshold: 0, title: "Codex", body: "Reset", windowResetsAt: nil
    )

    static func device(at seconds: TimeInterval) -> RemoteDevice {
        RemoteDevice(id: "A", name: "iPhone", model: "iPhone", system: "iOS 26.3", appVersion: "0.1 (13)", updatedAt: t0 + seconds)
    }

    static func snapshot(at date: Date) throws -> UsageSnapshot {
        let usage = Data(#"[{"provider":"codex","usage":{"primary":{"usedPercent":10}}}]"#.utf8)
        return try UsageSnapshot(generatedAt: date, cliVersion: "0.14.0", macName: "Studio", usageJSON: usage)
    }

    static func heartbeat(at date: Date) -> Heartbeat {
        Heartbeat(lastSeenAt: date, macName: "Studio", helperVersion: "0.1.13", lastError: nil)
    }
}
