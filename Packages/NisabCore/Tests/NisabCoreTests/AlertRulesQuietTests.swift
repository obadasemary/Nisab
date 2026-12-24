import Foundation
import Testing
@testable import NisabCore

private let fixtureTime = Date(timeIntervalSince1970: 1_793_214_000)
private let resetTime = fixtureTime

private func iso(_ date: Date) -> String {
    ISO8601DateFormatter().string(from: date)
}

private func quietSettings() -> AlertSettings {
    var settings = AlertSettings.defaults
    settings.quietHoursEnabled = true
    settings.quietStartMinute = 1320
    settings.quietEndMinute = 420
    settings.quietTimeZone = "UTC"
    return settings
}

private func sessionSnapshot(used: Double, resetsAt: Date, at: Date) throws -> UsageSnapshot {
    let json = """
    [{"provider": "claude", "usage": {"primary": {"usedPercent": \(used), "resetsAt": "\(iso(resetsAt))", "windowMinutes": 300}}}]
    """
    return try UsageSnapshot(generatedAt: at, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
}

private func fixtureSnapshot(at: Date) throws -> UsageSnapshot {
    try UsageSnapshot(generatedAt: at, cliVersion: "0.84.0", macName: "mbp", usageJSON: Fixture.data("usage-2026-10-28.json"))
}

private let previous85 = SessionObservation(
    usedPercent: 85,
    resetsAt: resetTime,
    windowMinutes: 300,
    observedAt: resetTime.addingTimeInterval(-600)
)

private func resetCandidate(seenAfter offset: TimeInterval) throws -> AlertCandidate? {
    let at = resetTime.addingTimeInterval(offset)
    let snapshot = try sessionSnapshot(used: 2, resetsAt: resetTime.addingTimeInterval(5 * 3600 + offset), at: at)
    return AlertRules.evaluate(snapshot, previous: ["claude": previous85], settings: .defaults)
        .first { $0.event.kind == .sessionReset }
}

@Suite struct AlertRulesQuietTests {
    @Test func quietHoursReturnNoCandidates() throws {
        let quiet = fixtureTime.addingTimeInterval(4 * 3600)
        let snapshot = try sessionSnapshot(used: 100, resetsAt: quiet.addingTimeInterval(3600), at: quiet)
        #expect(AlertRules.evaluate(snapshot, previous: [:], settings: quietSettings()).isEmpty)
        #expect(!AlertRules.evaluate(snapshot, previous: [:], settings: .defaults).isEmpty)
    }

    @Test func deficitStillTrueAfterQuietHoursFires() throws {
        let settings = quietSettings()
        let before = try fixtureSnapshot(at: fixtureTime.addingTimeInterval(12 * 3600 - 5 * 60))
        let after = try fixtureSnapshot(at: fixtureTime.addingTimeInterval(12 * 3600 + 5 * 60))

        #expect(AlertRules.evaluate(before, previous: [:], settings: settings).isEmpty)
        let fired = AlertRules.evaluate(after, previous: [:], settings: settings).filter { $0.event.kind == .weeklyDeficit }
        #expect(fired.count == 1)
        #expect(fired.first?.notifies == true)
    }

    @Test func observationsIgnoreQuietHours() throws {
        let quiet = fixtureTime.addingTimeInterval(4 * 3600)
        let snapshot = try sessionSnapshot(used: 100, resetsAt: quiet.addingTimeInterval(3600), at: quiet)
        #expect(AlertRules.observations(in: snapshot)["claude"]?.usedPercent == 100)
    }

    @Test func resetSeenWithinWindowNotifies() throws {
        let candidate = try #require(try resetCandidate(seenAfter: 540))
        #expect(candidate.notifies)
    }

    @Test func resetSeenLateIsStateOnly() throws {
        let atWindow = try #require(try resetCandidate(seenAfter: SessionResetFallback.macNotifyWindow))
        #expect(!atWindow.notifies)
        let twoHours = try #require(try resetCandidate(seenAfter: 2 * 3600))
        #expect(!twoHours.notifies)
    }

    @Test func fallbackConstants() {
        #expect(SessionResetFallback.fireDelay == 1200)
        #expect(SessionResetFallback.macNotifyWindow == 600)
    }
}

#if os(macOS)
import CloudKit

extension AlertRulesQuietTests {
    @Test func engineWritesNoStateDuringQuietHours() async throws {
        let store = FakeAlertStore()
        store.seed(AlertScenario.settingsRecord {
            $0.quietHoursEnabled = true
            $0.quietTimeZone = "UTC"
        })
        let quiet = fixtureTime.addingTimeInterval(4 * 3600)
        let engine = AlertScenario.engine(store, clock: TestClock(quiet))
        let snapshot = try sessionSnapshot(used: 100, resetsAt: quiet.addingTimeInterval(3600), at: quiet)

        let outcome = await engine.evaluate(snapshot)

        #expect(outcome == .evaluated(fired: []))
        #expect(store.saveCalls.isEmpty)
    }

    @Test func engineLateResetWritesStateNotAlert() async throws {
        let store = FakeAlertStore()
        let lateTime = resetTime.addingTimeInterval(2 * 3600)
        let storage = FakeObservationStorage(["claude": previous85])
        let engine = AlertScenario.engine(store, storage: storage, clock: TestClock(lateTime))
        let snapshot = try sessionSnapshot(used: 2, resetsAt: lateTime.addingTimeInterval(5 * 3600), at: lateTime)
        await engine.prime()

        let outcome = await engine.evaluate(snapshot)

        #expect(outcome == .evaluated(fired: []))
        let types = store.records.values.map(\.recordType)
        #expect(types.filter { $0 == CloudRecords.AlertState.type }.count == 1)
        #expect(!types.contains(CloudRecords.Alert.type))
    }
}
#endif
