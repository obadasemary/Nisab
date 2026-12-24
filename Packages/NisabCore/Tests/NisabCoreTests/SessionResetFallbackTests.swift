import Foundation
import Testing
@testable import NisabCore

private let baseTime = Date(timeIntervalSince1970: 1_793_214_000)
private let r1 = baseTime.addingTimeInterval(2 * 3600)

private func iso(_ date: Date) -> String {
    ISO8601DateFormatter().string(from: date)
}

private func snapshot(used: Double, resetsAt: Date, at: Date) throws -> UsageSnapshot {
    let json = """
    [{"provider": "claude", "usage": {"primary": {"usedPercent": \(used), "resetsAt": "\(iso(resetsAt))", "windowMinutes": 300}}}]
    """
    return try UsageSnapshot(generatedAt: at, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
}

private func freshWindow(resetAt reset: Date = r1, seenAfter offset: TimeInterval) throws -> UsageSnapshot {
    try snapshot(used: 2, resetsAt: reset.addingTimeInterval(5 * 3600), at: reset.addingTimeInterval(offset))
}

private func quiet(start: Int, end: Int) -> AlertSettings {
    AlertSettings(quietHoursEnabled: true, quietStartMinute: start, quietEndMinute: end, quietTimeZone: "UTC")
}

private func reminder(
    used: Double = 85,
    resetsAt: Date = r1,
    observedAt: Date = baseTime,
    settings: AlertSettings = .defaults,
    now: Date = baseTime
) throws -> FallbackReminder? {
    let usage = try snapshot(used: used, resetsAt: resetsAt, at: observedAt).providers[0]
    return SessionResetFallback.reminder(for: usage, observedAt: observedAt, settings: settings, now: now)
}

private func pending(resetsAt: Date = r1, observedAt: Date = baseTime, settings: AlertSettings = .defaults) throws -> FallbackReminder {
    try #require(try reminder(resetsAt: resetsAt, observedAt: observedAt, settings: settings, now: observedAt))
}

private func made(observedAt: Date, resetsAt: Date) -> FallbackReminder {
    FallbackReminder(
        provider: "claude",
        resetsAt: resetsAt,
        observedAt: observedAt,
        fireDate: resetsAt.addingTimeInterval(SessionResetFallback.fireDelay),
        title: "Claude session",
        body: "Reset — 5 hours available"
    )
}

private func reconcile(
    _ pending: [FallbackReminder],
    _ snapshot: UsageSnapshot?,
    settings: AlertSettings = .defaults,
    now: Date,
    keys: Set<String> = []
) -> (add: [FallbackReminder], remove: [String]) {
    SessionResetFallback.reconcile(pending: pending, snapshot: snapshot, settings: settings, now: now, resetAlertKeys: keys)
}

@Suite struct SessionResetFallbackTests {
    @Test func aboveThresholdSchedulesAtResetPlusDelay() throws {
        let r = try #require(try reminder())
        #expect(r.fireDate == r1.addingTimeInterval(1200))
        #expect(r.identifier == "session-reset-fallback.claude")
        #expect(r.title == "Claude session")
        #expect(r.body == "Reset — 5 hours available")
        #expect(r.provider == "claude")
        #expect(r.resetsAt == r1)
        #expect(r.observedAt == baseTime)
    }

    @Test func reminderUsesDisplayText() throws {
        let usage = try snapshot(used: 85, resetsAt: r1, at: baseTime).providers[0]
        let r = try #require(SessionResetFallback.reminder(
            for: usage, observedAt: baseTime, settings: .defaults, now: baseTime, locale: Locale(identifier: "en_US")
        ))
        #expect(r.title == "Claude session")
        #expect(r.body == "Reset — 5 hours available")
    }

    @Test func belowLowestThresholdSchedulesNothing() throws {
        #expect(try reminder(used: 79) == nil)
        var settings = AlertSettings.defaults
        settings.sessionThresholds = [90]
        #expect(try reminder(used: 85, settings: settings) == nil)
        #expect(try reminder(used: 90, settings: settings) != nil)
    }

    @Test func disabledRuleOrProviderSchedulesNothing() throws {
        var rule = AlertSettings.defaults
        rule.sessionResetEnabled = false
        #expect(try reminder(settings: rule) == nil)
        var provider = AlertSettings.defaults
        provider.disabledProviders = ["claude"]
        #expect(try reminder(settings: provider) == nil)
    }

    @Test func errorOrNoSessionWindowSchedulesNothing() throws {
        let failing = ProviderUsage(
            provider: "claude",
            source: nil,
            updatedAt: nil,
            error: "boom",
            primary: RateWindow(usedPercent: 85, resetsAt: r1, windowMinutes: 300),
            secondary: nil,
            extraRateWindows: [],
            primaryLabel: "Session",
            secondaryLabel: "Weekly",
            primaryPace: nil,
            secondaryPace: nil,
            identity: nil,
            subscriptionRenewsAt: nil,
            details: [],
            resetCredits: nil
        )
        #expect(SessionResetFallback.reminder(for: failing, observedAt: baseTime, settings: .defaults, now: baseTime) == nil)

        let json = """
        [{"provider": "cursor", "usage": {"primary": {"usedPercent": 85, "resetsAt": "\(iso(r1))", "windowMinutes": 44640}}}]
        """
        let cursor = try UsageSnapshot(generatedAt: baseTime, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
        #expect(SessionResetFallback.reminder(for: cursor.providers[0], observedAt: baseTime, settings: .defaults, now: baseTime) == nil)
    }

    @Test func pastFireDateSchedulesNothing() throws {
        let late = baseTime.addingTimeInterval(-21 * 60)
        #expect(try reminder(resetsAt: late, observedAt: late.addingTimeInterval(-600)) == nil)
        let exact = baseTime.addingTimeInterval(-20 * 60)
        #expect(try reminder(resetsAt: exact, observedAt: exact.addingTimeInterval(-600)) == nil)
        let recent = baseTime.addingTimeInterval(-19 * 60)
        let r = try #require(try reminder(resetsAt: recent, observedAt: recent.addingTimeInterval(-600)))
        #expect(r.fireDate == baseTime.addingTimeInterval(60))
    }

    @Test func windowObservedAfterItsResetSchedulesNothing() throws {
        #expect(try reminder(resetsAt: baseTime.addingTimeInterval(-300), observedAt: baseTime) == nil)
    }

    @Test func quietFireDateSchedulesNothing() throws {
        #expect(try reminder(settings: quiet(start: 1260, end: 1320)) == nil)
        let r = try #require(try reminder(settings: quiet(start: 1200, end: 1280)))
        #expect(r.fireDate == r1.addingTimeInterval(1200))
    }

    @Test func secondOverloadAppliesSettingsTimeAndQuietChecks() {
        func make(_ settings: AlertSettings = .defaults, resetsAt: Date = r1, observedAt: Date = baseTime) -> FallbackReminder? {
            SessionResetFallback.reminder(
                provider: "claude",
                windowMinutes: 300,
                resetsAt: resetsAt,
                observedAt: observedAt,
                primaryLabel: "Session",
                settings: settings,
                now: baseTime
            )
        }
        #expect(make() == made(observedAt: baseTime, resetsAt: r1))
        var rule = AlertSettings.defaults
        rule.sessionResetEnabled = false
        #expect(make(rule) == nil)
        var provider = AlertSettings.defaults
        provider.disabledProviders = ["claude"]
        #expect(make(provider) == nil)
        #expect(make(quiet(start: 1260, end: 1320)) == nil)
        #expect(make(resetsAt: baseTime.addingTimeInterval(-21 * 60), observedAt: baseTime.addingTimeInterval(-40 * 60)) == nil)
        #expect(make(resetsAt: baseTime.addingTimeInterval(-300)) == nil)
    }

    @Test func userInfoRoundTrips() throws {
        let r = try #require(try reminder(observedAt: baseTime.addingTimeInterval(0.25)))
        let info = Dictionary(uniqueKeysWithValues: r.userInfo.map { (AnyHashable($0.key), $0.value as Any) })
        let back = try #require(FallbackReminder(userInfo: info, fireDate: r.fireDate, title: r.title, body: r.body))
        #expect(back.provider == r.provider)
        #expect(back.resetsAt == r.resetsAt)
        #expect(back.observedAt == r.observedAt)
        #expect(back == r)

        var missing = info
        missing["resetsAt"] = nil
        #expect(FallbackReminder(userInfo: missing, fireDate: r.fireDate, title: r.title, body: r.body) == nil)
        var garbled = info
        garbled["observedAt"] = "yesterday"
        #expect(FallbackReminder(userInfo: garbled, fireDate: r.fireDate, title: r.title, body: r.body) == nil)
        var whole = info
        whole["resetsAt"] = iso(r1)
        #expect(FallbackReminder(userInfo: whole, fireDate: r.fireDate, title: r.title, body: r.body)?.resetsAt == r1)
    }

    @Test func acceptRejectsOlderEvidence() throws {
        let p = try pending()
        #expect(SessionResetFallback.accept(p, over: nil))
        #expect(!SessionResetFallback.accept(made(observedAt: baseTime, resetsAt: r1), over: p))
        #expect(!SessionResetFallback.accept(made(observedAt: baseTime.addingTimeInterval(-60), resetsAt: r1), over: p))
        #expect(!SessionResetFallback.accept(made(observedAt: baseTime.addingTimeInterval(60), resetsAt: r1.addingTimeInterval(-3601)), over: p))
        #expect(SessionResetFallback.accept(made(observedAt: baseTime.addingTimeInterval(60), resetsAt: r1.addingTimeInterval(-3600)), over: p))
    }

    @Test func cancelMatchesNeighbouringHourKey() throws {
        let reset = try #require(ISO8601DateFormatter().date(from: "2026-11-24T10:40:00Z"))
        let r = made(observedAt: reset.addingTimeInterval(-600), resetsAt: reset)
        func key(_ provider: String, _ resetsAt: Date) -> String {
            AlertKey.make(provider: provider, window: "session", rule: .sessionReset, threshold: nil, resetsAt: resetsAt)
        }
        #expect(SessionResetFallback.cancels(r, alertKey: key("claude", reset.addingTimeInterval(25 * 60)), provider: "claude"))
        #expect(!SessionResetFallback.cancels(r, alertKey: key("codex", reset.addingTimeInterval(25 * 60)), provider: "codex"))
        #expect(!SessionResetFallback.cancels(r, alertKey: key("claude", reset.addingTimeInterval(3 * 3600)), provider: "claude"))
    }
}

extension SessionResetFallbackTests {
    @Test func reconcileReplacesMovedWindow() throws {
        let p = try pending()
        let t1 = baseTime.addingTimeInterval(600)
        let r2 = r1.addingTimeInterval(1800)
        let result = reconcile([p], try snapshot(used: 90, resetsAt: r2, at: t1), now: t1)
        #expect(result.remove.isEmpty)
        #expect(result.add.count == 1)
        #expect(result.add.first?.resetsAt == r2)
        #expect(result.add.first?.observedAt == t1)
        #expect(result.add.first?.identifier == p.identifier)
    }

    @Test func reconcileDropsAfterMacSawReset() throws {
        let p = try pending()
        let result = reconcile([p], try freshWindow(seenAfter: 300), now: r1.addingTimeInterval(300))
        #expect(result.remove == [p.identifier])
        #expect(result.add.isEmpty)
    }

    @Test func reconcileKeepsWhenMacSawResetLate() throws {
        let result = reconcile([try pending()], try freshWindow(seenAfter: 720), now: r1.addingTimeInterval(720))
        #expect(result.remove.isEmpty)
        #expect(result.add.isEmpty)
    }

    @Test func reconcileKeepsNearMacNotifyWindowEnd() throws {
        let p = try pending()
        let inside = reconcile([p], try freshWindow(seenAfter: 539), now: r1.addingTimeInterval(539))
        #expect(inside.remove == [p.identifier])
        let margin = reconcile([p], try freshWindow(seenAfter: 597), now: r1.addingTimeInterval(597))
        #expect(margin.remove.isEmpty)
        #expect(margin.add.isEmpty)
    }

    @Test func reconcileKeepsWhenMacWasQuiet() throws {
        let settings = quiet(start: 1260, end: 1270)
        let p = try pending()
        #expect(settings.isQuiet(at: r1.addingTimeInterval(120)))
        #expect(!settings.isQuiet(at: p.fireDate))
        let result = reconcile([p], try freshWindow(seenAfter: 120), settings: settings, now: r1.addingTimeInterval(120))
        #expect(result.remove.isEmpty)
        #expect(result.add.isEmpty)
    }

    @Test func reconcileKeepsAfterQuietThenLoudSnapshot() throws {
        let settings = quiet(start: 1200, end: 1265)
        let p = try pending()
        #expect(!settings.isQuiet(at: r1.addingTimeInterval(420)))
        #expect(!settings.isQuiet(at: p.fireDate))
        let result = reconcile([p], try freshWindow(seenAfter: 420), settings: settings, now: r1.addingTimeInterval(420))
        #expect(result.remove.isEmpty)
        #expect(result.add.isEmpty)
    }

    @Test func reconcileKeepsWhenResetMidMinuteWasQuiet() throws {
        let settings = quiet(start: 1320, end: 420)
        let seven = baseTime.addingTimeInterval(12 * 3600)
        let reset = seven.addingTimeInterval(-30)
        let p = try pending(resetsAt: reset, observedAt: reset.addingTimeInterval(-1800), settings: settings)
        let snap = try freshWindow(resetAt: reset, seenAfter: 40)
        #expect(reconcile([p], snap, settings: settings, now: snap.generatedAt).remove.isEmpty)
        #expect(reconcile([p], snap, now: snap.generatedAt).remove == [p.identifier])

        let laterReset = seven.addingTimeInterval(30)
        let later = try pending(resetsAt: laterReset, observedAt: laterReset.addingTimeInterval(-1800), settings: settings)
        let laterSnap = try freshWindow(resetAt: laterReset, seenAfter: 40)
        #expect(reconcile([later], laterSnap, settings: settings, now: laterSnap.generatedAt).remove == [later.identifier])
    }

    @Test func reconcileKeepsWhenOnlyInteriorMinuteWasQuiet() throws {
        let settings = quiet(start: 1262, end: 1263)
        let p = try pending()
        let snap = try freshWindow(seenAfter: 420)
        #expect(!settings.isQuiet(at: r1))
        #expect(settings.isQuiet(at: r1.addingTimeInterval(150)))
        #expect(!settings.isQuiet(at: snap.generatedAt))
        #expect(!settings.isQuiet(at: p.fireDate))
        #expect(reconcile([p], snap, settings: settings, now: snap.generatedAt).remove.isEmpty)
        #expect(reconcile([p], snap, now: snap.generatedAt).remove == [p.identifier])
    }

    @Test func reconcileKeepsWhenSettingsChangedAroundReset() throws {
        let p = try pending()
        let snap = try freshWindow(seenAfter: 300)
        var settings = AlertSettings.defaults
        settings.updatedAt = r1.addingTimeInterval(-120)
        #expect(reconcile([p], snap, settings: settings, now: snap.generatedAt).remove.isEmpty)
        settings.updatedAt = r1.addingTimeInterval(-600)
        #expect(reconcile([p], snap, settings: settings, now: snap.generatedAt).remove.isEmpty)
        settings.updatedAt = r1.addingTimeInterval(-1800)
        #expect(reconcile([p], snap, settings: settings, now: snap.generatedAt).remove == [p.identifier])
    }

    @Test func reconcileSkipsReminderWithKnownResetAlert() throws {
        let stale = try snapshot(used: 90, resetsAt: r1, at: r1.addingTimeInterval(-600))
        let now = r1.addingTimeInterval(360)
        #expect(SessionResetFallback.reminder(for: stale.providers[0], observedAt: stale.generatedAt, settings: .defaults, now: now) != nil)
        let key = AlertKey.make(provider: "claude", window: "session", rule: .sessionReset, threshold: nil, resetsAt: r1)
        let result = reconcile([], stale, now: now, keys: [key])
        #expect(result.add.isEmpty)
        #expect(result.remove.isEmpty)
        #expect(reconcile([], stale, now: now).add.count == 1)
    }

    @Test func reconcileKeepsWhenWindowUnchangedAfterReset() throws {
        let result = reconcile([try pending()], try snapshot(used: 90, resetsAt: r1, at: r1.addingTimeInterval(300)), now: r1.addingTimeInterval(300))
        #expect(result.remove.isEmpty)
        #expect(result.add.isEmpty)
    }

    @Test func reconcileKeepsNewerPushScheduledReminder() throws {
        let t1 = baseTime.addingTimeInterval(-600)
        let r2 = r1.addingTimeInterval(1800)
        let p = try #require(SessionResetFallback.reminder(
            provider: "claude",
            windowMinutes: 300,
            resetsAt: r2,
            observedAt: baseTime,
            primaryLabel: "Session",
            settings: .defaults,
            now: baseTime
        ))
        let older = try snapshot(used: 90, resetsAt: r1, at: t1)
        #expect(SessionResetFallback.reminder(for: older.providers[0], observedAt: t1, settings: .defaults, now: baseTime) != nil)
        let result = reconcile([p], older, now: baseTime)
        #expect(result.remove.isEmpty)
        #expect(result.add.isEmpty)
        let stale = reconcile([p], try snapshot(used: 50, resetsAt: r1, at: t1), now: baseTime)
        #expect(stale.remove.isEmpty)
        #expect(stale.add.isEmpty)
    }

    @Test func reconcileRemovesWhenSettingsRefuse() throws {
        let p = try pending()
        var rule = AlertSettings.defaults
        rule.sessionResetEnabled = false
        let result = reconcile([p], nil, settings: rule, now: baseTime)
        #expect(result.remove == [p.identifier])
        #expect(result.add.isEmpty)
        var provider = AlertSettings.defaults
        provider.disabledProviders = ["claude"]
        #expect(reconcile([p], nil, settings: provider, now: baseTime).remove == [p.identifier])
        #expect(reconcile([p], nil, settings: quiet(start: 1260, end: 1320), now: baseTime).remove == [p.identifier])
        #expect(reconcile([p], nil, now: baseTime).remove.isEmpty)
    }

    @Test func reconcileRemovesWhenThresholdRaisedAboveUsage() throws {
        let p = try pending()
        var raised = AlertSettings.defaults
        raised.sessionThresholds = [90]
        let same = try snapshot(used: 85, resetsAt: r1, at: baseTime)
        let result = reconcile([p], same, settings: raised, now: baseTime)
        #expect(result.remove == [p.identifier])
        #expect(result.add.isEmpty)
        #expect(reconcile([p], same, now: baseTime).remove.isEmpty)
    }

    @Test func reconcileKeepsRaisedThresholdWithoutFreshEvidence() throws {
        let p = try pending()
        var raised = AlertSettings.defaults
        raised.sessionThresholds = [90]
        let json = """
        [{"provider": "claude", "error": "boom", "usage": {"primary": {"usedPercent": 85, "resetsAt": "\(iso(r1))", "windowMinutes": 300}}}]
        """
        let failing = try UsageSnapshot(generatedAt: baseTime, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
        #expect(reconcile([p], failing, settings: raised, now: baseTime).remove.isEmpty)
        let older = try snapshot(used: 85, resetsAt: r1, at: baseTime.addingTimeInterval(-60))
        #expect(reconcile([p], older, settings: raised, now: baseTime).remove.isEmpty)
    }

    @Test func reconcileAddsReplacementWithoutRemovingIt() throws {
        let p = try pending()
        let seen = r1.addingTimeInterval(300)
        let result = reconcile([p], try snapshot(used: 90, resetsAt: r1.addingTimeInterval(5 * 3600), at: seen), now: seen)
        #expect(result.remove.isEmpty)
        #expect(result.add.map(\.resetsAt) == [r1.addingTimeInterval(5 * 3600)])
    }
}
