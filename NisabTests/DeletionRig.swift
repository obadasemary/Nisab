import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

private let t0 = Date(timeIntervalSince1970: 1_798_000_000)

@MainActor
final class Awake {
    var value = false
}

@MainActor
struct DeletionRig {
    struct App {
        let snapshots: SnapshotRepository
        let costs: CostRepository
        let history: HistoryRepository
        let alerts: AlertsRepository
        let remote: RemoteRepository
        let deletion: CloudDataDeletion
        let log: DeletionLog
    }

    let erase: FakeEraseStore
    let otherErase = FakeEraseStore([CloudRecords.Snapshot.recordName, CloudRecords.AlertSettings.recordName, "other-1"])
    let account = FakeAccount()
    let cloud = FakeCloudStore()
    let alertStore = FakeAlertStore()
    let remoteStore = FakeRemoteStore()
    let defaults: UserDefaults
    let widgetFile: SnapshotFileStore
    let awake = Awake()
    private(set) var app: App!
    private let container: ModelContainer
    private let saveDelay: Duration
    private let uploadLimit: Duration

    init(
        names: Set<String> = [CloudRecords.Snapshot.recordName, CloudRecords.AlertSettings.recordName],
        saveDelay: Duration = .zero, uploadLimit: Duration = .never
    ) throws {
        erase = FakeEraseStore(names)
        self.saveDelay = saveDelay
        self.uploadLimit = uploadLimit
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
        app = makeApp()
    }

    func makeApp(readWidget: (@Sendable () async -> UsageSnapshot?)? = nil) -> App {
        let context = container.mainContext
        let publisher = WidgetSnapshotPublisher(store: widgetFile, read: readWidget, reload: {})
        let snapshots = SnapshotRepository(store: cloud, context: context, now: { t0 }, widgetPublisher: publisher)
        let costs = CostRepository(store: cloud, context: context, now: { t0 })
        let history = HistoryRepository(store: cloud, context: context, now: { t0 })
        let log = DeletionLog(defaults: defaults) { [account] in try await account.answer() }
        let alerts = AlertsRepository(
            store: alertStore, context: context, saveDelay: saveDelay, retryDelay: .never, defaults: defaults, deletions: log
        ) { t0 }
        let remote = RemoteRepository(store: remoteStore, snapshots: snapshots, defaults: defaults, deletions: log, answerLimit: .never)
        let signedIn = SignedInEraseStore(account: account, stores: ["A": erase, "B": otherErase])
        let deletion = CloudDataDeletion(
            store: { _ in signedIn }, log: log, snapshots: snapshots, costs: costs, history: history, alerts: alerts, remote: remote,
            uploadLimit: uploadLimit, keepAwake: { awake.value = $0 }
        )
        return App(snapshots: snapshots, costs: costs, history: history, alerts: alerts, remote: remote, deletion: deletion, log: log)
    }

    func open(_ app: App, at seconds: TimeInterval) async {
        await app.deletion.checkAccount()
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

extension CloudDataDeletion {
    func confirmAndRun() async {
        guard await confirm() else { return }
        await run()
    }
}
