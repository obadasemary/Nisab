import Foundation
import NisabCore
import SwiftData
import Testing
import UIKit
import UserNotifications
@testable import Nisab

private actor AddRecorder: FallbackNotificationCenter {
    private(set) var providers: [String] = []

    func pendingReminders() async -> [FallbackReminder] { [] }

    func add(_ reminder: FallbackReminder) async throws {
        providers.append(reminder.provider)
    }

    func remove(identifiers: [String]) async {}
}

@MainActor
struct DelegateWiringTests {
    private static let older = AppDelegateBackgroundTests.firedAt.addingTimeInterval(-600)
    private static let newer = AppDelegateBackgroundTests.firedAt

    private let defaults: UserDefaults
    private let repository: SnapshotRepository
    private let alerts: AlertsRepository
    private let router = AppRouter()
    private let center = FakeFallbackCenter()
    private let delegate = AppDelegate()
    private let wiring: DelegateWiring

    init() throws {
        defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
        let context = container.mainContext
        context.insert(CachedSnapshot(try Self.snapshot(at: Self.older)))
        try context.save()
        let store = FakeCloudStore()
        store.seed(CloudRecords.record(try Self.snapshot(at: Self.newer)))
        repository = SnapshotRepository(store: store, context: context)
        alerts = AlertsRepository(store: FakeAlertStore(), context: context, defaults: defaults)
        let live = AppSession(
            container: container,
            repository: repository,
            costs: CostRepository(store: store, context: context),
            history: HistoryRepository(store: store, context: context),
            alerts: alerts,
            budget: BudgetStore(defaults: defaults),
            permission: NotificationPermission(client: FakeNotificationCenter(status: .authorized)) { true },
            remote: RemoteRepository(store: FakeRemoteStore(), snapshots: repository, defaults: defaults),
            follow: .sample(client: FakeActivityClient()),
            sampleDate: nil
        )
        wiring = DelegateWiring(demoMode: DemoMode(live: live, router: router), setupProgress: SetupProgress(defaults: defaults))
        delegate.settingsDefaults = defaults
        delegate.scheduler = Self.scheduler(center: center)
    }

    private static func snapshot(at date: Date) throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: date, cliVersion: "0.84.0", macName: "Studio", usageJSON: Data("[]".utf8))
    }

    private static func scheduler(center: any FallbackNotificationCenter) -> ResetFallbackScheduler {
        let now = AppDelegateBackgroundTests.firedAt
        return ResetFallbackScheduler(center: center) { now }
    }

    private static func thresholdPush(provider: String) -> AlertPush {
        let resetsAt = AppDelegateBackgroundTests.firedAt.addingTimeInterval(3600)
        let key = AlertKey.make(provider: provider, window: "session", rule: .sessionThreshold, threshold: 80, resetsAt: resetsAt)
        return AlertPush(
            recordName: "alert-" + key, provider: provider, kind: .sessionThreshold,
            windowResetsAt: resetsAt, threshold: 80, firedAt: AppDelegateBackgroundTests.firedAt
        )
    }

    @Test func thresholdPushRefreshesWithoutAWindow() async {
        wiring.connect(delegate)

        let result = await AppDelegateBackgroundTests.deliver(AppDelegateBackgroundTests.thresholdPayload(), to: delegate)

        #expect(result == .newData)
        #expect(repository.snapshot?.generatedAt == Self.newer)
    }

    @Test func thresholdPushWithoutCachedSettingsUsesTheMirror() async {
        AlertSettingsMirror.write(.defaults, to: defaults)
        #expect(!alerts.hasKnownSettings)
        wiring.connect(delegate)

        _ = await AppDelegateBackgroundTests.deliver(AppDelegateBackgroundTests.thresholdPayload(), to: delegate)

        #expect(await center.added.map(\.identifier) == ["session-reset-fallback.claude"])
    }

    @Test func savedResetOptOutSurvivesTheRefreshAfterAPush() async {
        let saved = AlertSettings(sessionResetEnabled: false)
        AlertSettingsMirror.write(saved, to: defaults)
        wiring.connect(delegate)

        for _ in 1...2 {
            _ = await AppDelegateBackgroundTests.deliver(AppDelegateBackgroundTests.thresholdPayload(), to: delegate)
        }

        #expect(alerts.hasKnownSettings)
        #expect(await center.added.isEmpty)
        #expect(AlertSettingsMirror.read(from: defaults) == saved)
    }

    @Test func launchConnectsTheDelegate() {
        let onLaunch = AppDelegate.onLaunch
        let notificationDelegate = UNUserNotificationCenter.current().delegate
        defer {
            AppDelegate.onLaunch = onLaunch
            UNUserNotificationCenter.current().delegate = notificationDelegate
        }
        AppDelegate.onLaunch = wiring.connect

        _ = delegate.application(UIApplication.shared, didFinishLaunchingWithOptions: nil)

        #expect(delegate.onAlertReceived != nil)
    }

    @Test func theAppConnectsTheDelegateAtLaunch() {
        #expect(AppDelegate.onLaunch != nil)
    }

    @Test func connectingTwiceDeliversAPendingPushOnce() async {
        let recorder = AddRecorder()
        delegate.scheduler = Self.scheduler(center: recorder)
        await delegate.receive(Self.thresholdPush(provider: "claude"))
        #expect(await recorder.providers.isEmpty)
        AlertSettingsMirror.write(.defaults, to: defaults)

        wiring.connect(delegate)
        wiring.connect(delegate)
        await Task { _ = await delegate.receive(Self.thresholdPush(provider: "codex")) }.value

        #expect(await recorder.providers == ["claude", "codex"])
    }

    @Test func providerTappedAtLaunchOpensItsPage() {
        wiring.connect(delegate)

        delegate.open("claude")

        #expect(router.selection == .alerts)
        #expect(router.alertsPath == ["claude"])
    }
}
