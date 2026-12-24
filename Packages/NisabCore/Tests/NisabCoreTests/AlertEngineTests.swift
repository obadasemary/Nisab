#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

enum AlertScenario {
    static let fixtureTime = Date(timeIntervalSince1970: 1_793_214_000)
    static let resetTime = fixtureTime
    static let claudeWeeklyResetsAt = "2026-11-03T10:00:00Z"
    static let observation85 = SessionObservation(
        usedPercent: 85,
        resetsAt: resetTime,
        windowMinutes: 300,
        observedAt: resetTime.addingTimeInterval(-600)
    )

    static func iso(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    static func fixture(shiftingClaudeWeeklyBy shift: TimeInterval = 0) throws -> UsageSnapshot {
        var json = try #require(String(bytes: Fixture.data("usage-2026-10-28.json"), encoding: .utf8))
        let original = try #require(ISO8601DateFormatter().date(from: claudeWeeklyResetsAt))
        json = json.replacingOccurrences(of: claudeWeeklyResetsAt, with: iso(original.addingTimeInterval(shift)))
        return try UsageSnapshot(generatedAt: fixtureTime, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
    }

    static func session(used: Double, resetsAt: Date, at: Date) throws -> UsageSnapshot {
        let json = """
        [{"provider": "claude", "usage": {"primary": {"usedPercent": \(used), "resetsAt": "\(iso(resetsAt))", "windowMinutes": 300}}}]
        """
        return try UsageSnapshot(generatedAt: at, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
    }

    static func at85() throws -> UsageSnapshot {
        try session(used: 85, resetsAt: resetTime, at: resetTime.addingTimeInterval(-600))
    }

    static func fresh() throws -> UsageSnapshot {
        try session(used: 2, resetsAt: resetTime.addingTimeInterval(5 * 3600), at: resetTime.addingTimeInterval(180))
    }

    static func full() throws -> UsageSnapshot {
        try session(used: 100, resetsAt: fixtureTime.addingTimeInterval(3600), at: fixtureTime)
    }

    static let resetKey = "claude.session.session.reset.2026102819"

    static func engine(
        _ store: FakeAlertStore,
        storage: FakeObservationStorage? = FakeObservationStorage(),
        clock: TestClock = TestClock(fixtureTime)
    ) -> AlertEngine {
        AlertEngine(store: store, observationStorage: storage, now: { clock.now })
    }

    static func events(_ snapshot: UsageSnapshot, previous: [String: SessionObservation] = [:]) -> [AlertEvent] {
        AlertRules.evaluate(snapshot, previous: previous, settings: .defaults).filter(\.notifies).map(\.event)
    }

    static func settingsRecord(_ change: (inout AlertSettings) -> Void) -> CKRecord {
        var settings = AlertSettings.defaults
        change(&settings)
        return CloudRecords.record(settings)
    }
}

struct AlertEngineTests {
    @Test func firesOnceAlertBeforeState() async throws {
        let store = FakeAlertStore()
        let engine = AlertScenario.engine(store)
        let snapshot = try AlertScenario.fixture()

        let first = await engine.evaluate(snapshot)

        let expected = AlertScenario.events(snapshot)
        #expect(expected.map(\.key) == [
            "claude.weekly.weekly.deficit.2026110310",
            "claude.weekly.weekly.runsOut.2026110310",
            "codex.weekly.weekly.runsOut.2026110408",
        ])
        #expect(first == .evaluated(fired: expected))
        try #require(store.saveCalls.count == 2)
        #expect(store.saveCalls[0] == expected.map { "alert-" + $0.key })
        #expect(store.saveCalls[1] == expected.map { "state-" + $0.key })
        #expect(await engine.lastFired == expected.last)

        let second = await engine.evaluate(snapshot)

        #expect(second == .evaluated(fired: []))
        try #require(store.saveCalls.count == 2)
    }

    @Test func jitteredWindowDoesNotRefire() async throws {
        let store = FakeAlertStore()
        let engine = AlertScenario.engine(store)
        _ = await engine.evaluate(try AlertScenario.fixture())

        #expect(await engine.evaluate(try AlertScenario.fixture(shiftingClaudeWeeklyBy: 1)) == .evaluated(fired: []))
        try #require(store.saveCalls.count == 2)

        #expect(await engine.evaluate(try AlertScenario.fixture(shiftingClaudeWeeklyBy: 35 * 60)) == .evaluated(fired: []))
        try #require(store.saveCalls.count == 3)
        #expect(store.saveCalls.last == [
            "state-claude.weekly.weekly.deficit.2026110311",
            "state-claude.weekly.weekly.runsOut.2026110311",
        ])

        #expect(await engine.evaluate(try AlertScenario.fixture(shiftingClaudeWeeklyBy: 95 * 60)) == .evaluated(fired: []))
        try #require(store.saveCalls.count == 4)
        #expect(store.saveCalls.last == [
            "state-claude.weekly.weekly.deficit.2026110312",
            "state-claude.weekly.weekly.runsOut.2026110312",
        ])
        #expect(store.created.filter { $0.hasPrefix("alert-") }.count == 3)
    }

    @Test func restartDoesNotRefire() async throws {
        let store = FakeAlertStore()
        let snapshot = try AlertScenario.fixture()
        _ = await AlertScenario.engine(store).evaluate(snapshot)

        let restarted = AlertScenario.engine(store)
        await restarted.prime()

        #expect(await restarted.evaluate(snapshot) == .evaluated(fired: []))
        try #require(store.saveCalls.count == 2)
    }

    @Test func lookupFailureFiresNothing() async throws {
        let store = FakeAlertStore()
        store.failLookups(with: FakeStoreError(description: "offline for user@example.com"))
        let storage = FakeObservationStorage(["claude": AlertScenario.observation85])
        let engine = AlertScenario.engine(store, storage: storage)
        await engine.prime()

        let outcome = await engine.evaluate(try AlertScenario.fixture())

        #expect(outcome == .failed("offline for <redacted>"))
        #expect(store.saveCalls.isEmpty)
        #expect(await engine.observations == ["claude": AlertScenario.observation85])
        #expect(storage.observations == ["claude": AlertScenario.observation85])
        #expect(await engine.lastFired == nil)
    }

    @Test func settingsReadEachEvaluation() async throws {
        let store = FakeAlertStore()
        store.seed(AlertScenario.settingsRecord { $0.weeklyDeficitPoints = 50 })
        let engine = AlertScenario.engine(store)
        let snapshot = try AlertScenario.fixture()

        let first = await engine.evaluate(snapshot)

        guard case .evaluated(let fired) = first else { Issue.record("expected evaluated, got \(first)"); return }
        #expect(fired.map(\.kind) == [.weeklyRunsOut, .weeklyRunsOut])

        store.failSettingsFetch()

        #expect(await engine.evaluate(snapshot) == .evaluated(fired: []))
        #expect(!store.records.keys.contains { $0.hasPrefix("alert-claude.weekly.weekly.deficit") })
    }

    @Test func settingsFailureBeforeAnyReadFails() async throws {
        let store = FakeAlertStore()
        store.failSettingsFetch(with: FakeStoreError(description: "settings offline for user@example.com"))
        let storage = FakeObservationStorage(["claude": AlertScenario.observation85])
        let engine = AlertScenario.engine(store, storage: storage)
        await engine.prime()

        let outcome = await engine.evaluate(try AlertScenario.fixture())

        #expect(outcome == .failed("settings offline for <redacted>"))
        #expect(store.saveCalls.isEmpty)
        #expect(await engine.observations == ["claude": AlertScenario.observation85])
        #expect(storage.observations == ["claude": AlertScenario.observation85])
        #expect(await engine.lastFired == nil)
    }

    @Test func missingSettingsRecordMeansDefaults() async throws {
        let store = FakeAlertStore()
        let engine = AlertScenario.engine(store)
        let snapshot = try AlertScenario.fixture()

        #expect(await engine.evaluate(snapshot) == .evaluated(fired: AlertScenario.events(snapshot)))
    }

    @Test func lowerThresholdRecordedSilently() async throws {
        let store = FakeAlertStore()
        let engine = AlertScenario.engine(store)

        let outcome = await engine.evaluate(try AlertScenario.full())

        guard case .evaluated(let fired) = outcome else { Issue.record("expected evaluated, got \(outcome)"); return }
        #expect(fired.map(\.key) == ["claude.session.session.threshold.100.2026102820"])
        try #require(store.saveCalls.count == 2)
        #expect(store.saveCalls[0] == ["alert-claude.session.session.threshold.100.2026102820"])
        #expect(Set(store.saveCalls[1]) == [
            "state-claude.session.session.threshold.100.2026102820",
            "state-claude.session.session.threshold.80.2026102820",
        ])
    }

    @Test func busyEvaluationIsSkipped() async throws {
        let store = FakeAlertStore()
        let engine = AlertScenario.engine(store)
        let snapshot = try AlertScenario.fixture()
        store.suspendLookups()

        let first = Task { await engine.evaluate(snapshot) }
        await store.waitUntilLookupStarted()

        #expect(await engine.evaluate(snapshot) == .skippedBusy)

        store.resumeLookups()
        #expect(await first.value == .evaluated(fired: AlertScenario.events(snapshot)))
        #expect(await engine.evaluate(snapshot) == .evaluated(fired: []))
    }

    @Test func pruneDeletesAlertsAndStatesOlderThan90Days() async throws {
        let store = FakeAlertStore()
        let clock = TestClock(AlertScenario.fixtureTime)
        let engine = AlertScenario.engine(store, clock: clock)
        let old = clock.now.addingTimeInterval(-91 * 86_400)
        let recent = clock.now.addingTimeInterval(-89 * 86_400)
        func alert(_ key: String, at date: Date) -> CKRecord {
            CloudRecords.record(AlertEvent(
                key: key,
                firedAt: date,
                provider: "claude",
                kind: .weeklyDeficit,
                threshold: 5,
                title: "Claude weekly",
                body: "13% ahead of pace",
                windowResetsAt: date
            ))
        }
        store.seed(alert("claude.weekly.weekly.deficit.2026072910", at: old))
        store.seed(CloudRecords.stateRecord(key: "claude.weekly.weekly.deficit.2026072910", firedAt: old))
        store.seed(alert("claude.weekly.weekly.deficit.2026073110", at: recent))
        store.seed(CloudRecords.stateRecord(key: "claude.weekly.weekly.deficit.2026073110", firedAt: recent))
        store.seed(CloudRecords.record(AlertSettings.defaults))

        #expect(AlertEngine.retention == 90 * 86_400)
        #expect(await engine.prune() == .deleted(2))
        #expect(Set(store.deleted) == [
            "alert-claude.weekly.weekly.deficit.2026072910",
            "state-claude.weekly.weekly.deficit.2026072910",
        ])
        #expect(Set(store.records.keys) == [
            "alert-claude.weekly.weekly.deficit.2026073110",
            "state-claude.weekly.weekly.deficit.2026073110",
            CloudRecords.AlertSettings.recordName,
        ])
        #expect(await engine.prune() == .nothingToDelete)
    }

    @Test func observationsMergeKeepingProvidersMissingFromSnapshot() async throws {
        let store = FakeAlertStore()
        let codex = SessionObservation(
            usedPercent: 40,
            resetsAt: AlertScenario.fixtureTime,
            windowMinutes: 300,
            observedAt: AlertScenario.fixtureTime.addingTimeInterval(-600)
        )
        let storage = FakeObservationStorage(["codex": codex])
        let engine = AlertScenario.engine(store, storage: storage)
        await engine.prime()
        let snapshot = try AlertScenario.at85()

        _ = await engine.evaluate(snapshot)

        let expected = ["codex": codex, "claude": AlertScenario.observation85]
        #expect(await engine.observations == expected)
        #expect(storage.observations == expected)
    }

    @Test func noCandidatesStillAdvancesObservations() async throws {
        let store = FakeAlertStore()
        let storage = FakeObservationStorage()
        let engine = AlertScenario.engine(store, storage: storage)
        let snapshot = try AlertScenario.session(used: 30, resetsAt: AlertScenario.resetTime, at: AlertScenario.fixtureTime)

        #expect(await engine.evaluate(snapshot) == .evaluated(fired: []))
        #expect(store.saveCalls.isEmpty)
        #expect(storage.observations == AlertRules.observations(in: snapshot))
    }
}
#endif
