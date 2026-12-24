#if os(macOS)
import CloudKit
import Foundation
import Synchronization
import Testing
@testable import NisabCore

struct AlertEngineRecoveryTests {
    @Test func primeFromSnapshotWhenNoObservationFile() async throws {
        let store = FakeAlertStore()
        store.seed(CloudRecords.record(try AlertScenario.at85()))
        let storage = FakeObservationStorage()
        let engine = AlertScenario.engine(store, storage: storage)

        await engine.prime()
        let outcome = await engine.evaluate(try AlertScenario.fresh())

        guard case .evaluated(let fired) = outcome else { Issue.record("expected evaluated, got \(outcome)"); return }
        #expect(fired.map(\.key) == [AlertScenario.resetKey])
        #expect(fired.first?.kind == .sessionReset)
    }

    @Test func primedBaselineIsPersisted() async throws {
        let store = FakeAlertStore()
        store.seed(CloudRecords.record(try AlertScenario.at85()))
        let storage = FakeObservationStorage()

        await AlertScenario.engine(store, storage: storage).prime()

        #expect(storage.observations == ["claude": AlertScenario.observation85])

        store.seed(CloudRecords.record(try AlertScenario.fresh()))
        let restarted = AlertScenario.engine(store, storage: storage)
        await restarted.prime()

        #expect(await restarted.evaluate(try AlertScenario.fresh()) == .evaluated(fired: AlertScenario.events(
            try AlertScenario.fresh(),
            previous: ["claude": AlertScenario.observation85]
        )))
        #expect(store.created.contains("alert-" + AlertScenario.resetKey))
    }

    @Test func observationsSurviveCrashAfterPublish() async throws {
        let store = FakeAlertStore()
        let storage = FakeObservationStorage()
        _ = await AlertScenario.engine(store, storage: storage).evaluate(try AlertScenario.at85())
        #expect(storage.observations == ["claude": AlertScenario.observation85])

        store.seed(CloudRecords.record(try AlertScenario.fresh()))
        let restarted = AlertScenario.engine(store, storage: storage)
        await restarted.prime()
        let outcome = await restarted.evaluate(try AlertScenario.fresh())

        guard case .evaluated(let fired) = outcome else { Issue.record("expected evaluated, got \(outcome)"); return }
        #expect(fired.map(\.key) == [AlertScenario.resetKey])
    }

    @Test func primeRunsOnceAndIgnoresLaterStorage() async throws {
        let store = FakeAlertStore()
        let storage = FakeObservationStorage(["claude": AlertScenario.observation85])
        let engine = AlertScenario.engine(store, storage: storage)
        await engine.prime()
        try storage.save([:])

        await engine.prime()

        #expect(await engine.observations == ["claude": AlertScenario.observation85])
    }

    @Test func primeIgnoresMissingOrBadSnapshot() async throws {
        let empty = AlertScenario.engine(FakeAlertStore())
        await empty.prime()
        #expect(await empty.observations.isEmpty)

        let store = FakeAlertStore()
        let bad = CloudRecords.record(try AlertScenario.at85())
        bad["schemaVersion"] = 99
        store.seed(bad)
        let storage = FakeObservationStorage()
        let engine = AlertScenario.engine(store, storage: storage)
        await engine.prime()
        #expect(await engine.observations.isEmpty)
        #expect(storage.observations == nil)
    }

    @Test func primeReportsAThrownFetchAndRetries() async throws {
        let store = FakeAlertStore()
        store.seed(CloudRecords.record(try AlertScenario.at85()))
        store.failNextFetch(of: CloudRecords.Snapshot.recordName)
        let storage = FakeObservationStorage()
        let engine = AlertScenario.engine(store, storage: storage)

        #expect(await engine.prime() == false)
        #expect(await engine.observations.isEmpty)
        #expect(await engine.prime())
        #expect(await engine.observations == ["claude": AlertScenario.observation85])
        #expect(storage.observations == ["claude": AlertScenario.observation85])
    }

    @Test func primeSucceedsWithoutASnapshot() async throws {
        let store = FakeAlertStore()
        let engine = AlertScenario.engine(store)

        #expect(await engine.prime())
        store.seed(CloudRecords.record(try AlertScenario.at85()))
        #expect(await engine.prime())
        #expect(await engine.observations.isEmpty)
    }

    @Test func corruptObservationFilePrimesFromSnapshot() async throws {
        let store = FakeAlertStore()
        store.seed(CloudRecords.record(try AlertScenario.at85()))
        let storage = CorruptObservationStorage()
        let corrupt = AlertEngine(store: store, observationStorage: storage, now: { AlertScenario.fixtureTime })

        await corrupt.prime()

        #expect(await corrupt.observations == ["claude": AlertScenario.observation85])
        #expect(storage.saved == ["claude": AlertScenario.observation85])
    }

    @Test func unwritableObservationFileStillEvaluates() async throws {
        let store = FakeAlertStore()
        store.seed(CloudRecords.record(try AlertScenario.at85()))
        let engine = AlertEngine(store: store, observationStorage: ThrowingObservationStorage(), now: { AlertScenario.fixtureTime })

        await engine.prime()

        #expect(await engine.observations == ["claude": AlertScenario.observation85])
        let fresh = try AlertScenario.fresh()
        let outcome = await engine.evaluate(fresh)
        guard case .evaluated(let fired) = outcome else { Issue.record("expected evaluated, got \(outcome)"); return }
        #expect(fired.map(\.key) == [AlertScenario.resetKey])
        #expect(await engine.observations == AlertRules.observations(in: fresh))
    }

    @Test func alertSaveFailureRetriesNextCycle() async throws {
        let store = FakeAlertStore()
        let storage = FakeObservationStorage(["claude": AlertScenario.observation85])
        let engine = AlertScenario.engine(store, storage: storage)
        await engine.prime()
        store.failSave(number: 1)

        let failed = await engine.evaluate(try AlertScenario.fresh())

        #expect(failed == .failed("save failed"))
        #expect(!store.records.keys.contains { $0.hasPrefix("state-") })
        try #require(store.saveCalls.count == 1)
        #expect(await engine.observations == ["claude": AlertScenario.observation85])
        #expect(storage.observations == ["claude": AlertScenario.observation85])

        let retried = await engine.evaluate(try AlertScenario.fresh())

        guard case .evaluated(let fired) = retried else { Issue.record("expected evaluated, got \(retried)"); return }
        #expect(fired.map(\.key) == [AlertScenario.resetKey])
        #expect(store.created == ["alert-" + AlertScenario.resetKey, "state-" + AlertScenario.resetKey])
        #expect(await engine.evaluate(try AlertScenario.fresh()) == .evaluated(fired: []))
    }

    @Test func stateSaveFailureIsRepairedWithoutSecondPush() async throws {
        let store = FakeAlertStore()
        let engine = AlertScenario.engine(store)
        let snapshot = try AlertScenario.fixture()
        let keys = AlertScenario.events(snapshot).map(\.key)
        store.failSave(number: 2)

        #expect(await engine.evaluate(snapshot) == .failed("save failed"))
        #expect(store.created == keys.map { "alert-" + $0 })

        #expect(await engine.evaluate(snapshot) == .evaluated(fired: []))
        try #require(store.saveCalls.count == 3)
        #expect(store.saveCalls[2] == keys.map { "state-" + $0 })
        #expect(store.created == keys.map { "alert-" + $0 } + keys.map { "state-" + $0 })
    }

    @Test func stateSaveFailureIsRepairedAfterRestartInNeighbourHour() async throws {
        let store = FakeAlertStore()
        store.failSave(number: 2)
        #expect(await AlertScenario.engine(store).evaluate(try AlertScenario.fixture()) == .failed("save failed"))

        let restarted = AlertScenario.engine(store)
        await restarted.prime()

        #expect(await restarted.evaluate(try AlertScenario.fixture(shiftingClaudeWeeklyBy: 35 * 60)) == .evaluated(fired: []))
        try #require(store.saveCalls.count == 3)
        #expect(store.saveCalls[2] == [
            "state-claude.weekly.weekly.deficit.2026110311",
            "state-claude.weekly.weekly.runsOut.2026110311",
            "state-codex.weekly.weekly.runsOut.2026110408",
        ])
        #expect(store.created.filter { $0.hasPrefix("alert-") }.count == 3)
    }

    @Test(arguments: [1, 2])
    func partialSaveIsRepaired(failing count: Int) async throws {
        let store = FakeAlertStore()
        let engine = AlertScenario.engine(store)
        let snapshot = try AlertScenario.fixture()
        let keys = AlertScenario.events(snapshot).map(\.key)
        let failing = Set(keys.suffix(count).map { "alert-" + $0 })
        store.failRecords(named: failing)

        #expect(await engine.evaluate(snapshot) == .failed("partial failure"))
        #expect(!store.records.keys.contains { $0.hasPrefix("state-") })

        let repaired = await engine.evaluate(snapshot)

        #expect(repaired == .evaluated(fired: Array(AlertScenario.events(snapshot).suffix(count))))
        try #require(store.saveCalls.count == 3)
        #expect(Set(store.saveCalls[1]) == failing)
        #expect(store.saveCalls[2] == keys.map { "state-" + $0 })
        let alertsCreated = store.created.filter { $0.hasPrefix("alert-") }
        #expect(alertsCreated.count == 3)
        #expect(Set(alertsCreated) == Set(keys.map { "alert-" + $0 }))
    }

    @Test func partialStateSaveIsRepaired() async throws {
        let store = FakeAlertStore()
        let engine = AlertScenario.engine(store)
        let snapshot = try AlertScenario.fixture()
        let keys = AlertScenario.events(snapshot).map(\.key)
        store.failRecords(named: ["state-" + keys[1]])

        #expect(await engine.evaluate(snapshot) == .failed("partial failure"))

        #expect(await engine.evaluate(snapshot) == .evaluated(fired: []))
        try #require(store.saveCalls.count == 3)
        #expect(store.saveCalls[2] == ["state-" + keys[1]])
        #expect(store.created.filter { $0.hasPrefix("alert-") } == keys.map { "alert-" + $0 })
    }

    @Test func higherThresholdBlocksLowerAfterSettingsChange() async throws {
        let store = FakeAlertStore()
        let engine = AlertScenario.engine(store)
        store.failSave(number: 2)

        #expect(await engine.evaluate(try AlertScenario.full()) == .failed("save failed"))
        #expect(store.created == ["alert-claude.session.session.threshold.100.2026102820"])

        store.seed(AlertScenario.settingsRecord { $0.sessionThresholds = [80] })

        #expect(await engine.evaluate(try AlertScenario.full()) == .evaluated(fired: []))
        #expect(!store.records.keys.contains { $0.hasPrefix("alert-claude.session.session.threshold.80.") })
        #expect(store.saveCalls.last == ["state-claude.session.session.threshold.80.2026102820"])
    }
}

private final class CorruptObservationStorage: ObservationStorage {
    private let stored = Mutex<[String: SessionObservation]?>(nil)

    var saved: [String: SessionObservation]? { stored.withLock { $0 } }

    func load() throws -> [String: SessionObservation]? {
        throw FakeStoreError(description: "garbage")
    }

    func save(_ observations: [String: SessionObservation]) throws {
        stored.withLock { $0 = observations }
    }
}

private struct ThrowingObservationStorage: ObservationStorage {
    func load() throws -> [String: SessionObservation]? {
        throw FakeStoreError(description: "unreadable")
    }

    func save(_ observations: [String: SessionObservation]) throws {
        throw FakeStoreError(description: "unwritable")
    }
}
#endif
