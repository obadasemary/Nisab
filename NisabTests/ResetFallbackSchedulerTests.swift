import Foundation
import NisabCore
import Testing
@testable import Nisab

actor FakeFallbackCenter: FallbackNotificationCenter {
    private(set) var pending: [String: FallbackReminder] = [:]
    private(set) var added: [FallbackReminder] = []
    private(set) var removed: [String] = []

    init(pending: [FallbackReminder] = []) {
        for reminder in pending {
            self.pending[reminder.identifier] = reminder
        }
    }

    func pendingReminders() async -> [FallbackReminder] {
        Array(pending.values)
    }

    func add(_ reminder: FallbackReminder) async throws {
        added.append(reminder)
        pending[reminder.identifier] = reminder
    }

    func remove(identifiers: [String]) async {
        removed.append(contentsOf: identifiers)
        for identifier in identifiers {
            pending[identifier] = nil
        }
    }
}

private let baseTime = Date(timeIntervalSince1970: 1_793_214_000)
private let r1 = baseTime.addingTimeInterval(2 * 3600)
private let identifier = "session-reset-fallback.claude"

private func snapshot(used: Double, resetsAt: Date, at: Date) throws -> UsageSnapshot {
    let json = """
    [{"provider": "claude", "usage": {"primary": {"usedPercent": \(used), "resetsAt": "\(ISO8601DateFormatter().string(from: resetsAt))", "windowMinutes": 300}}}]
    """
    return try UsageSnapshot(generatedAt: at, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
}

private func reminder(resetsAt: Date = r1, observedAt: Date = baseTime) -> FallbackReminder {
    FallbackReminder(
        provider: "claude",
        resetsAt: resetsAt,
        observedAt: observedAt,
        fireDate: resetsAt.addingTimeInterval(SessionResetFallback.fireDelay),
        title: "Claude session",
        body: "Reset — 5 hours available"
    )
}

private func resetKey(_ resetsAt: Date) -> String {
    AlertKey.make(provider: "claude", window: "session", rule: .sessionReset, threshold: nil, resetsAt: resetsAt)
}

private func resetEvent(_ resetsAt: Date) -> AlertEvent {
    AlertEvent(
        key: resetKey(resetsAt),
        firedAt: resetsAt.addingTimeInterval(300),
        provider: "claude",
        kind: .sessionReset,
        threshold: 0,
        title: "Claude session",
        body: "Reset — 5 hours available",
        windowResetsAt: resetsAt
    )
}

private func thresholdPush(threshold: Double = 80, resetsAt: Date, firedAt: Date?) -> AlertPush {
    AlertPush(
        recordName: "alert-" + AlertKey.make(provider: "claude", window: "session", rule: .sessionThreshold, threshold: Int(threshold), resetsAt: resetsAt),
        provider: "claude",
        kind: .sessionThreshold,
        windowResetsAt: resetsAt,
        threshold: threshold,
        firedAt: firedAt
    )
}

@MainActor
struct ResetFallbackSchedulerTests {
    @Test func reconcileAddsReminderForHighSession() async throws {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { baseTime }

        await scheduler.reconcile(snapshot: try snapshot(used: 85, resetsAt: r1, at: baseTime), settings: .defaults)

        let added = await center.added
        #expect(added.map(\.identifier) == [identifier])
        #expect(added.first?.fireDate == r1.addingTimeInterval(1200))
        #expect(await center.removed.isEmpty)
    }

    @Test func reconcileRemovesAfterReset() async throws {
        let center = FakeFallbackCenter(pending: [reminder()])
        let seen = r1.addingTimeInterval(300)
        let scheduler = ResetFallbackScheduler(center: center) { seen }

        await scheduler.reconcile(snapshot: try snapshot(used: 2, resetsAt: r1.addingTimeInterval(5 * 3600), at: seen), settings: .defaults)

        #expect(await center.removed == [identifier])
        #expect(await center.added.isEmpty)
    }

    @Test func resetPushCancelsPending() async {
        let center = FakeFallbackCenter(pending: [reminder()])
        let scheduler = ResetFallbackScheduler(center: center) { r1.addingTimeInterval(300) }
        let push = AlertPush(
            recordName: "alert-" + resetKey(r1),
            provider: "claude",
            kind: .sessionReset,
            windowResetsAt: nil,
            threshold: nil,
            firedAt: nil
        )

        await scheduler.handle(push, settings: .defaults, primaryLabel: nil)

        #expect(await center.removed == [identifier])
        #expect(await center.pending.isEmpty)
    }

    @Test func thresholdPushSchedulesReminder() async {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { baseTime }
        let resetsAt = baseTime.addingTimeInterval(3600)

        await scheduler.handle(thresholdPush(resetsAt: resetsAt, firedAt: baseTime), settings: .defaults, primaryLabel: nil)

        let added = await center.added
        #expect(added.count == 1)
        #expect(added.first?.identifier == identifier)
        #expect(added.first?.fireDate == resetsAt.addingTimeInterval(1200))
        #expect(added.first?.title == "Claude session")
    }

    @Test func thresholdPushBelowLowestIgnored() async {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { baseTime }
        var settings = AlertSettings.defaults
        settings.sessionThresholds = [90, 100]

        await scheduler.handle(thresholdPush(resetsAt: baseTime.addingTimeInterval(3600), firedAt: baseTime), settings: settings, primaryLabel: nil)

        #expect(await center.added.isEmpty)
    }

    @Test func mirroredResetAlertCancels() async {
        let center = FakeFallbackCenter(pending: [reminder()])
        let scheduler = ResetFallbackScheduler(center: center) { r1.addingTimeInterval(300) }

        await scheduler.cancel(forAlerts: [resetEvent(r1)])

        #expect(await center.removed == [identifier])
    }

    @Test func olderThresholdPushDoesNotReplace() async {
        let t1 = baseTime
        let t2 = baseTime.addingTimeInterval(600)
        let t3 = baseTime.addingTimeInterval(1200)
        let r2 = baseTime.addingTimeInterval(2 * 3600)
        let older = r2.addingTimeInterval(-1800)
        let center = FakeFallbackCenter(pending: [reminder(resetsAt: r2, observedAt: t2)])
        let clock = TestClock(t2)
        let scheduler = ResetFallbackScheduler(center: center) { clock.now }
        clock.set(t3)

        await scheduler.handle(thresholdPush(resetsAt: older, firedAt: t1), settings: .defaults, primaryLabel: nil)

        #expect(await center.added.isEmpty)
        #expect(await center.pending[identifier]?.resetsAt == r2)
    }

    @Test func thresholdPushAfterKnownResetIgnored() async {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { baseTime }

        await scheduler.cancel(forAlerts: [resetEvent(r1)])
        await scheduler.handle(thresholdPush(resetsAt: r1, firedAt: baseTime), settings: .defaults, primaryLabel: nil)

        #expect(await center.added.isEmpty)
    }

    @Test func resetSurvivesSchedulerRecreation() async throws {
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let reset = AlertPush(recordName: "alert-" + resetKey(r1), provider: "claude", kind: .sessionReset, windowResetsAt: nil, threshold: nil, firedAt: nil)
        let first = ResetFallbackScheduler(center: FakeFallbackCenter(), defaults: defaults) { r1.addingTimeInterval(300) }
        await first.handle(reset, settings: .defaults, primaryLabel: nil)

        let center = FakeFallbackCenter()
        let relaunched = ResetFallbackScheduler(center: center, defaults: defaults) { r1.addingTimeInterval(600) }
        await relaunched.handle(thresholdPush(resetsAt: r1, firedAt: baseTime), settings: .defaults, primaryLabel: nil)

        #expect(await center.added.isEmpty)
    }

    @Test func olderThresholdPushAfterDropIgnored() async throws {
        let dropAt = baseTime.addingTimeInterval(600)
        let center = FakeFallbackCenter(pending: [reminder()])
        let clock = TestClock(dropAt)
        let scheduler = ResetFallbackScheduler(center: center) { clock.now }

        await scheduler.reconcile(snapshot: try snapshot(used: 79, resetsAt: r1, at: dropAt), settings: .defaults)
        #expect(await center.pending.isEmpty)

        clock.set(dropAt.addingTimeInterval(300))
        await scheduler.handle(thresholdPush(resetsAt: r1, firedAt: baseTime), settings: .defaults, primaryLabel: nil)
        #expect(await center.added.isEmpty)

        await scheduler.handle(thresholdPush(resetsAt: r1, firedAt: dropAt.addingTimeInterval(60)), settings: .defaults, primaryLabel: nil)
        #expect(await center.added.count == 1)
    }

    @Test func repeatedThresholdPushAddsOnce() async {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { baseTime }
        let push = thresholdPush(resetsAt: r1, firedAt: baseTime)

        await scheduler.handle(push, settings: .defaults, primaryLabel: "Session")
        await scheduler.handle(push, settings: .defaults, primaryLabel: "Session")

        #expect(await center.added.count == 1)
    }

    @Test func millisecondResetTimeSchedulesNothing() async throws {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { baseTime }
        let resetsAt = baseTime.addingTimeInterval(3600)
        let wrongUnit = AlertPush(
            recordName: "alert-claude.session.session.threshold.80.2026102823",
            provider: "claude",
            kind: .sessionThreshold,
            windowResetsAt: Date(timeIntervalSince1970: resetsAt.timeIntervalSince1970 * 1000),
            threshold: 80,
            firedAt: baseTime
        )
        let bothWrong = AlertPush(
            recordName: wrongUnit.recordName,
            provider: "claude",
            kind: .sessionThreshold,
            windowResetsAt: wrongUnit.windowResetsAt,
            threshold: 80,
            firedAt: Date(timeIntervalSince1970: baseTime.timeIntervalSince1970 * 1000)
        )

        await scheduler.handle(wrongUnit, settings: .defaults, primaryLabel: nil)
        await scheduler.handle(bothWrong, settings: .defaults, primaryLabel: nil)

        #expect(await center.added.isEmpty)
    }

    @Test func parsedMillisecondPushSchedulesAtResetTime() async throws {
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center) { baseTime }
        let resetsAt = baseTime.addingTimeInterval(3600)
        let payload: [AnyHashable: Any] = [
            "ck": [
                "ce": 2,
                "cid": "iCloud.com.SamuraiStudios.Nisab",
                "nid": "00000000-0000-0000-0000-000000000003",
                "qry": [
                    "dbs": 2,
                    "fo": 1,
                    "rid": "alert-claude.session.session.threshold.80.2026102823",
                    "sid": "alert-created",
                    "zid": "_defaultZone",
                    "zoid": "_defaultOwner",
                    "af": [
                        "provider": "claude",
                        "kind": "session.threshold",
                        "threshold": NSNumber(value: 80),
                        "windowResetsAt": NSNumber(value: resetsAt.timeIntervalSince1970 * 1000),
                        "firedAt": NSNumber(value: baseTime.timeIntervalSince1970),
                    ] as [String: Any],
                ] as [String: Any],
            ] as [String: Any],
            "aps": ["content-available": 1],
        ]
        let push = try #require(AlertNotification.push(from: payload))

        await scheduler.handle(push, settings: .defaults, primaryLabel: nil)

        let added = await center.added
        #expect(added.count == 1)
        #expect(added.first?.resetsAt == resetsAt)
        #expect(added.first?.fireDate == resetsAt.addingTimeInterval(1200))
    }

    @Test(.timeLimit(.minutes(1))) func resetDuringThresholdAddRemovesReminder() async {
        let (entered, enteredContinuation) = AsyncStream.makeStream(of: Void.self)
        let center = GatedFallbackCenter(entered: enteredContinuation)
        let scheduler = ResetFallbackScheduler(center: center) { baseTime }
        let reset = AlertPush(recordName: "alert-" + resetKey(r1), provider: "claude", kind: .sessionReset, windowResetsAt: nil, threshold: nil, firedAt: nil)

        let adding = Task {
            await scheduler.handle(thresholdPush(resetsAt: r1, firedAt: baseTime), settings: .defaults, primaryLabel: nil)
        }
        for await _ in entered { break }
        let (started, startedContinuation) = AsyncStream.makeStream(of: Void.self)
        let resetting = Task {
            startedContinuation.yield()
            await scheduler.handle(reset, settings: .defaults, primaryLabel: nil)
        }
        for await _ in started { break }
        await center.release()
        await adding.value
        await resetting.value

        #expect(await center.pending.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func reconcileQueuedBehindBlockedAddSeesItsReminder() async throws {
        let (entered, enteredContinuation) = AsyncStream.makeStream(of: Void.self)
        let center = GatedFallbackCenter(entered: enteredContinuation)
        let scheduler = ResetFallbackScheduler(center: center) { baseTime }
        let high = try snapshot(used: 85, resetsAt: r1, at: baseTime)
        var disabled = AlertSettings.defaults
        disabled.sessionResetEnabled = false

        let adding = Task {
            await scheduler.reconcile(snapshot: high, settings: .defaults)
        }
        for await _ in entered { break }
        let (started, startedContinuation) = AsyncStream.makeStream(of: Void.self)
        let disabling = Task {
            startedContinuation.yield()
            await scheduler.reconcile(snapshot: high, settings: disabled)
        }
        for await _ in started { break }
        await center.release()
        await adding.value
        await disabling.value

        #expect(await center.pending.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func queuedWorkSurvivesCallerCancellation() async throws {
        let (entered, enteredContinuation) = AsyncStream.makeStream(of: Void.self)
        let center = GatedFallbackCenter(entered: enteredContinuation)
        let scheduler = ResetFallbackScheduler(center: center) { baseTime }
        let high = try snapshot(used: 85, resetsAt: r1, at: baseTime)
        var disabled = AlertSettings.defaults
        disabled.sessionResetEnabled = false

        let adding = Task {
            await scheduler.reconcile(snapshot: high, settings: .defaults)
        }
        for await _ in entered { break }
        let (started, startedContinuation) = AsyncStream.makeStream(of: Void.self)
        let disabling = Task {
            startedContinuation.yield()
            await scheduler.reconcile(snapshot: high, settings: disabled)
        }
        for await _ in started { break }
        disabling.cancel()
        await center.release()
        await adding.value
        await disabling.value

        #expect(await center.pending.isEmpty)
    }
}

actor GatedFallbackCenter: FallbackNotificationCenter {
    private(set) var pending: [String: FallbackReminder] = [:]
    private var gate: CheckedContinuation<Void, Never>?
    private let entered: AsyncStream<Void>.Continuation

    init(entered: AsyncStream<Void>.Continuation) {
        self.entered = entered
    }

    func pendingReminders() async -> [FallbackReminder] {
        Array(pending.values)
    }

    func add(_ reminder: FallbackReminder) async throws {
        await withCheckedContinuation { continuation in
            gate = continuation
            entered.yield()
        }
        pending[reminder.identifier] = reminder
    }

    func remove(identifiers: [String]) async {
        for identifier in identifiers {
            pending[identifier] = nil
        }
    }

    func release() {
        gate?.resume()
        gate = nil
    }
}
