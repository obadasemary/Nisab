import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor
struct ResetFallbackForgetTests {
    @Test func forgetsEveryReminderAndWhatItKnows() async throws {
        let now = Date(timeIntervalSince1970: 1_793_214_000)
        let resetsAt = ISO8601DateFormatter().string(from: now.addingTimeInterval(7_200))
        let json = """
        [{"provider": "claude", "usage": {"primary": {"usedPercent": 95, "resetsAt": "\(resetsAt)", "windowMinutes": 300}}}]
        """
        let defaults = try #require(UserDefaults(suiteName: "ResetFallbackForgetTests-\(UUID())"))
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center, defaults: defaults, now: { now })
        await scheduler.reconcile(snapshot: try UsageSnapshot(generatedAt: now, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8)), settings: .defaults)
        #expect(await center.pending.count == 1)
        #expect(defaults.data(forKey: ResetFallbackScheduler.evidenceKey) != nil)

        await scheduler.forget()
        #expect(await center.pending.isEmpty)
        #expect(defaults.data(forKey: ResetFallbackScheduler.evidenceKey) == nil)
        await scheduler.reconcile(snapshot: nil, settings: .defaults)
        #expect(await center.pending.isEmpty)
    }

    @Test func aCheckThatStartedBeforeBringsNothingBack() async throws {
        let rig = try DeletionRig()
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let resetsAt = ISO8601DateFormatter().string(from: now.addingTimeInterval(7_200))
        let json = """
        [{"provider": "claude", "usage": {"primary": {"usedPercent": 95, "resetsAt": "\(resetsAt)", "windowMinutes": 300}}}]
        """
        let snapshot = try UsageSnapshot(generatedAt: now, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
        let gate = Gate()
        let center = HeldFallbackCenter(gate: gate)
        let scheduler = ResetFallbackScheduler(center: center, defaults: rig.defaults, now: { now })

        let check = Task { await scheduler.reconcile(snapshot: snapshot, alerts: rig.app.alerts) }
        await gate.waitUntilReached()
        var isForgetting = false
        let forgetting = Task {
            isForgetting = true
            await scheduler.forget()
        }
        while !isForgetting { await Task.yield() }
        await gate.open()
        await check.value
        await forgetting.value

        #expect(await center.pending.isEmpty)
        #expect(rig.defaults.data(forKey: ResetFallbackScheduler.evidenceKey) == nil)
        await scheduler.reconcile(snapshot: snapshot, alerts: rig.app.alerts)
        #expect(await center.pending.count == 1)
    }
}

private let forgottenAt = Date(timeIntervalSince1970: 1_793_214_000)

extension ResetFallbackForgetTests {
    private static func thresholdPush(firedAt: Date?) -> AlertPush {
        let resetsAt = forgottenAt.addingTimeInterval(7_200)
        let key = AlertKey.make(provider: "claude", window: "session", rule: .sessionThreshold, threshold: 80, resetsAt: resetsAt)
        return AlertPush(
            recordName: CloudRecords.Alert.prefix + key, provider: "claude", kind: .sessionThreshold,
            windowResetsAt: resetsAt, threshold: 80, firedAt: firedAt
        )
    }

    @Test(arguments: [false, true])
    func anAlertSentBeforeBringsNoReminderBack(reopens: Bool) async throws {
        let defaults = try #require(UserDefaults(suiteName: "ResetFallbackForgetTests-\(UUID())"))
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center, defaults: defaults) { forgottenAt }
        await scheduler.forget()

        let later = forgottenAt.addingTimeInterval(60)
        let receiver = reopens ? ResetFallbackScheduler(center: center, defaults: defaults) { later } : scheduler
        await receiver.handle(Self.thresholdPush(firedAt: forgottenAt - 30), settings: .defaults, primaryLabel: nil)
        #expect(await center.added.isEmpty)
    }

    @Test(arguments: [30, nil] as [TimeInterval?])
    func anAlertSentAfterStillSetsAReminder(delay: TimeInterval?) async throws {
        let defaults = try #require(UserDefaults(suiteName: "ResetFallbackForgetTests-\(UUID())"))
        let center = FakeFallbackCenter()
        await ResetFallbackScheduler(center: center, defaults: defaults) { forgottenAt }.forget()

        let scheduler = ResetFallbackScheduler(center: center, defaults: defaults) { forgottenAt.addingTimeInterval(60) }
        await scheduler.handle(Self.thresholdPush(firedAt: delay.map(forgottenAt.addingTimeInterval)), settings: .defaults, primaryLabel: nil)
        #expect(await center.added.count == 1)
    }
}

private actor HeldFallbackCenter: FallbackNotificationCenter {
    private(set) var pending: [String: FallbackReminder] = [:]
    private let gate: Gate

    init(gate: Gate) {
        self.gate = gate
    }

    func pendingReminders() async -> [FallbackReminder] {
        await gate.pass()
        return Array(pending.values)
    }

    func add(_ reminder: FallbackReminder) async throws {
        pending[reminder.identifier] = reminder
    }

    func remove(identifiers: [String]) async {
        for identifier in identifiers { pending[identifier] = nil }
    }
}
