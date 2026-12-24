import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

private let now = Date(timeIntervalSince1970: 1_793_214_000)
private let resetsAt = now.addingTimeInterval(3600)

@MainActor
struct ConnectedAlertPushTests {
    private let container: ModelContainer
    private let defaults: UserDefaults

    init() throws {
        container = try ModelContainer(
            for: Schema([CachedAlert.self, CachedAlertSettings.self]),
            configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        )
        defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
    }

    private func alerts() -> AlertsRepository {
        AlertsRepository(store: FakeAlertStore(), context: container.mainContext, saveDelay: .seconds(60), defaults: defaults) { now }
    }

    private static func push(_ rule: AlertRule, threshold: Int?, window: String = "session") -> AlertPush {
        AlertPush(
            recordName: "alert-" + AlertKey.make(provider: "claude", window: window, rule: rule, threshold: threshold, resetsAt: resetsAt),
            provider: "claude",
            kind: rule,
            windowResetsAt: resetsAt,
            threshold: threshold.map(Double.init),
            firedAt: now
        )
    }

    private static let threshold = push(.sessionThreshold, threshold: 80)
    private static let reset = push(.sessionReset, threshold: nil)

    @Test func thresholdPushForAnExtraWindowSchedulesNothing() async {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { now }

        await scheduler.handle(Self.push(.sessionThreshold, threshold: 80, window: "extra-5h"), settings: .defaults, primaryLabel: nil)
        #expect(await center.added.isEmpty)

        await scheduler.handle(Self.threshold, settings: .defaults, primaryLabel: nil)
        #expect(await center.added.count == 1)
    }

    @Test func resetPushForAnExtraWindowKeepsTheMainReminder() async {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { now }
        await scheduler.handle(Self.threshold, settings: .defaults, primaryLabel: nil)

        await scheduler.handle(Self.push(.sessionReset, threshold: nil, window: "extra-5h"), settings: .defaults, primaryLabel: nil)
        #expect(await center.removed.isEmpty)

        await scheduler.handle(Self.reset, settings: .defaults, primaryLabel: nil)
        #expect(await center.removed.count == 1)
    }

    @Test func thresholdPushBeforeSettingsAreKnownAddsNothing() async {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { now }

        await scheduler.handle(Self.threshold, from: alerts(), primaryLabel: nil)

        #expect(await center.added.isEmpty)
    }

    @Test func thresholdPushAfterRefreshSchedules() async {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { now }
        let alerts = alerts()
        await alerts.refresh()

        await scheduler.handle(Self.threshold, from: alerts, primaryLabel: nil)

        #expect(await center.added.map(\.resetsAt) == [resetsAt])
    }

    private static func highSnapshot() throws -> UsageSnapshot {
        let json = """
        [{"provider": "claude", "usage": {"primary": {"usedPercent": 85, "resetsAt": "\(ISO8601DateFormatter().string(from: resetsAt))", "windowMinutes": 300}}}]
        """
        return try UsageSnapshot(generatedAt: now, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
    }

    @Test func reconcileBeforeSettingsAreKnownAddsNothing() async throws {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { now }
        let alerts = alerts()

        await scheduler.reconcile(snapshot: try Self.highSnapshot(), alerts: alerts)
        #expect(await center.added.isEmpty)

        await alerts.refresh()
        await scheduler.reconcile(snapshot: try Self.highSnapshot(), alerts: alerts)
        #expect(await center.added.map(\.resetsAt) == [resetsAt])
    }

    @Test func resetPushBeforeSettingsAreKnownStillCancels() async {
        let pending = FallbackReminder(
            provider: "claude",
            resetsAt: resetsAt,
            observedAt: now,
            fireDate: resetsAt.addingTimeInterval(SessionResetFallback.fireDelay),
            title: "Claude session",
            body: "Reset — 5 hours available"
        )
        let center = FakeFallbackCenter(pending: [pending])
        let scheduler = ResetFallbackScheduler(center: center) { now }

        await scheduler.handle(Self.reset, from: alerts(), primaryLabel: nil)

        #expect(await center.removed == [pending.identifier])
    }
}
