#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func makeEngine(cli: FakeCLI, store: FakeCloudStore, storage: FakeCompatibilityStorage, clock: TestClock, helperBuild: String? = nil) -> SyncEngine {
    SyncEngine(
        cli: cli,
        store: store,
        config: SyncEngineConfig(macName: "mbp", helperVersion: "1.0.0", cliVersion: "0.82.0", helperBuild: helperBuild),
        compatibilityStorage: storage,
        now: { clock.now }
    )
}

private func version(_ value: String) -> Result<CLIOutput, any Error> {
    .stdout(Data("CodexBar \(value)\n".utf8))
}

private func heartbeat(in store: FakeCloudStore) throws -> Heartbeat {
    try CloudRecords.heartbeat(from: #require(store.records[CloudRecords.Heartbeat.recordName]))
}

private func snapshot(in store: FakeCloudStore) throws -> UsageSnapshot {
    try CloudRecords.snapshot(from: #require(store.records[CloudRecords.Snapshot.recordName]))
}

private func degradedJSON() -> Data {
    Data(#"[{"provider":"claude","usage":{"primary":{"usedPercent":5,"windowMinutes":300}}},{"provider":"cursor","usage":{"primary":{"usedPercent":"high"}}}]"#.utf8)
}

private func fixture084(editing edit: (inout [[String: Any]]) -> Void = { _ in }) throws -> Data {
    var elements = try #require(try JSONSerialization.jsonObject(with: Fixture.data("usage-2026-11-10-v0.84.json")) as? [[String: Any]])
    edit(&elements)
    return try JSONSerialization.data(withJSONObject: elements)
}

private func removeSecondary(of provider: String, in elements: inout [[String: Any]]) {
    guard let index = elements.firstIndex(where: { $0["provider"] as? String == provider }) else { return }
    var usage = elements[index]["usage"] as? [String: Any] ?? [:]
    usage["secondary"] = nil
    elements[index]["usage"] = usage
}

@Test func versionIsReadEveryCycle() async throws {
    let json = try Fixture.data("usage-2026-10-28.json")
    let cli = FakeCLI([.stdout(json), .stdout(json)])
    let store = FakeCloudStore()
    let clock = TestClock(start)
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: clock)

    #expect(await engine.runCycle() == .published)
    await cli.setVersion(version("0.84.0"))
    clock.advance(by: 300)
    #expect(await engine.runCycle() == .published)

    #expect(try snapshot(in: store).cliVersion == "0.84.0")
    let beat = try heartbeat(in: store)
    #expect(beat.cliVersion == "0.84.0")
    #expect(beat.previousCliVersion == "0.82.0")
    #expect(beat.cliUpdatedAt == start.addingTimeInterval(300))
}

@Test func versionFailureKeepsLastVersion() async throws {
    let json = try Fixture.data("usage-2026-10-28.json")
    let cli = FakeCLI([.stdout(json), .stdout(json), .stdout(json), .stdout(json)])
    await cli.setVersion(version("0.84.0"))
    let store = FakeCloudStore()
    let clock = TestClock(start)
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: clock)

    #expect(await engine.runCycle() == .published)
    #expect(await engine.lastVersionError == nil)

    await cli.setVersion(.failure(CLIRunnerError.timedOut))
    clock.advance(by: 60)
    #expect(await engine.runCycle() == .published)
    #expect(try snapshot(in: store).cliVersion == "0.84.0")
    #expect(try heartbeat(in: store).cliVersion == "0.84.0")
    #expect(await engine.lastVersionError != nil)

    await cli.setVersion(.success(CLIOutput(stdout: Data("CodexBar 0.85.0\n".utf8), stderr: "broken", exitCode: 1)))
    clock.advance(by: 60)
    #expect(await engine.runCycle() == .published)
    #expect(try snapshot(in: store).cliVersion == "0.84.0")
    #expect(try heartbeat(in: store).cliVersion == "0.84.0")
    #expect(try heartbeat(in: store).previousCliVersion == nil)
    #expect(await engine.lastVersionError != nil)

    await cli.setVersion(version("0.84.0"))
    #expect(await engine.runCycle() == .published)
    #expect(await engine.lastVersionError == nil)
}

@Test(arguments: ["", "   \n", "CodexBar ../../etc", "CodexBar 0.85.0/x"])
func unusableVersionOutputIsAFailedRead(output: String) async throws {
    let json = try Fixture.data("usage-2026-10-28.json")
    let cli = FakeCLI([.stdout(json), .stdout(json)])
    await cli.setVersion(version("0.84.0"))
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: TestClock(start))

    await engine.runCycle()
    await cli.setVersion(.stdout(Data(output.utf8)))
    #expect(await engine.runCycle() == .published)

    #expect(try heartbeat(in: store).cliVersion == "0.84.0")
    #expect(await engine.lastVersionError != nil)
}

@Test func unknownToKnownIsNotAnUpdate() async throws {
    let json = try Fixture.data("usage-2026-10-28.json")
    let cli = FakeCLI([.stdout(json), .stdout(json)])
    await cli.setVersion(.failure(CLIRunnerError.timedOut))
    let store = FakeCloudStore()
    let clock = TestClock(start)
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: clock)

    #expect(await engine.runCycle() == .published)
    #expect(try heartbeat(in: store).cliVersion == "0.82.0")
    await cli.setVersion(version("0.84.0"))
    clock.advance(by: 60)
    #expect(await engine.runCycle() == .published)

    let beat = try heartbeat(in: store)
    #expect(beat.cliVersion == "0.84.0")
    #expect(beat.previousCliVersion == nil)
    #expect(beat.cliUpdatedAt == nil)
}

@Test func okCycleSetsBaselineAndVerdict() async throws {
    let cli = FakeCLI([.stdout(try Fixture.data("usage-2026-10-28.json"))])
    let store = FakeCloudStore()
    let storage = FakeCompatibilityStorage()
    let engine = makeEngine(cli: cli, store: store, storage: storage, clock: TestClock(start))

    #expect(await engine.runCycle() == .published)

    #expect(try heartbeat(in: store).compatibility == .ok)
    let baseline = try #require(storage.state?.baseline)
    #expect(baseline.helperBuild == "1.0.0")
    #expect(baseline.providers.map(\.provider) == ["claude", "codex", "cursor"])
    #expect(baseline.providers.allSatisfy { $0.cliVersion == "0.82.0" })
    #expect(storage.state?.verdict == .ok)
    #expect(storage.sampleCalls.isEmpty)
    #expect(await engine.lastReport?.verdict == .ok)
}

@Test func degradedCycleWritesSampleAndPublishes() async throws {
    let cli = FakeCLI([.stdout(degradedJSON()), .stdout(degradedJSON())])
    let store = FakeCloudStore()
    let storage = FakeCompatibilityStorage()
    let engine = makeEngine(cli: cli, store: store, storage: storage, clock: TestClock(start))

    #expect(await engine.runCycle() == .published)

    let beat = try heartbeat(in: store)
    #expect(beat.compatibility == .degraded)
    #expect(beat.compatibilityIssues == ["Cursor: unreadable"])
    #expect(try snapshot(in: store).providers.map(\.provider) == ["claude", "cursor"])
    let call = try #require(storage.sampleCalls.first)
    #expect(storage.sampleCalls.count == 1)
    #expect(call.name == "usage-2027-01-15-v0.82.0-degraded")
    #expect(call.json == degradedJSON())
    #expect(call.notes.contains("Cursor: unreadable"))
    #expect(call.notes.contains("- Version: 0.82.0") && call.notes.contains("no baseline"))

    #expect(await engine.runCycle() == .published)
    #expect(storage.sampleCalls.map(\.name) == ["usage-2027-01-15-v0.82.0-degraded", "usage-2027-01-15-v0.82.0-degraded"])
}

@Test func undecodableOutputIsUnreadable() async throws {
    let json = Data(#"{"not":"an array"}"#.utf8)
    let cli = FakeCLI([.stdout(json)])
    let store = FakeCloudStore()
    let storage = FakeCompatibilityStorage()
    let engine = makeEngine(cli: cli, store: store, storage: storage, clock: TestClock(start))

    let outcome = await engine.runCycle()

    guard case .failed = outcome else {
        Issue.record("expected failure, got \(outcome)")
        return
    }
    let beat = try heartbeat(in: store)
    #expect(beat.compatibility == .unreadable)
    #expect(beat.compatibilityIssues == ["CodexBar output could not be read"])
    #expect(beat.lastError != nil)
    #expect(storage.sampleCalls.map(\.name) == ["usage-2027-01-15-v0.82.0-unreadable"])
    #expect(storage.sampleCalls.first?.json == json)
}

@Test func allElementsDroppedIsUnreadable() async throws {
    let cli = FakeCLI([.stdout(Data("[]".utf8)), .stdout(Data(#"[{"usage":{}}]"#.utf8))])
    let store = FakeCloudStore()
    let storage = FakeCompatibilityStorage()
    let engine = makeEngine(cli: cli, store: store, storage: storage, clock: TestClock(start))
    let noProviders = CycleOutcome.failed(CycleFailure(kind: .noProviders, message: HelperError.noProviders.wireText))

    #expect(await engine.runCycle() == noProviders)
    #expect(try heartbeat(in: store).compatibility == nil)
    #expect(storage.sampleCalls.isEmpty)
    #expect(await engine.lastReport == nil)

    #expect(await engine.runCycle() == noProviders)
    #expect(try heartbeat(in: store).compatibility == .unreadable)
    #expect(storage.sampleCalls.map(\.name) == ["usage-2027-01-15-v0.82.0-unreadable"])
}

@Test func timeoutCarriesVerdictForward() async throws {
    let cli = FakeCLI([.stdout(degradedJSON()), .failure(CLIRunnerError.timedOut)])
    let store = FakeCloudStore()
    let clock = TestClock(start)
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: clock)

    #expect(await engine.runCycle() == .published)
    clock.advance(by: 60)
    #expect(await engine.runCycle() == .failed(CycleFailure(kind: .timedOut, message: "timedOut")))

    let beat = try heartbeat(in: store)
    #expect(beat.compatibility == .degraded)
    #expect(beat.compatibilityIssues == ["Cursor: unreadable"])
    #expect(beat.lastError == "timedOut")
    #expect(beat.cliVersion == "0.82.0")
}

@Test func warningClearsOnFirstOkCycle() async throws {
    let cli = FakeCLI([.stdout(degradedJSON()), .stdout(try Fixture.data("usage-2026-10-28.json"))])
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: TestClock(start))

    await engine.runCycle()
    #expect(try heartbeat(in: store).compatibility == .degraded)
    #expect(await engine.runCycle() == .published)

    #expect(try heartbeat(in: store).compatibility == .ok)
    #expect(store.records[CloudRecords.Heartbeat.recordName]?["compatibilityIssues"] == nil)
}

@Test func lostSinceUpdateAcrossVersions() async throws {
    let cli = FakeCLI([
        .stdout(try fixture084()),
        .stdout(try fixture084 { removeSecondary(of: "codex", in: &$0) }),
    ])
    await cli.setVersion(version("0.84.0"))
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: TestClock(start))

    #expect(await engine.runCycle() == .published)
    #expect(try heartbeat(in: store).compatibility == .ok)
    await cli.setVersion(version("0.85.0"))
    #expect(await engine.runCycle() == .published)

    let beat = try heartbeat(in: store)
    #expect(beat.compatibility == .degraded)
    #expect(beat.compatibilityIssues == ["Codex: weekly limit missing in 0.85.0"])
}

@Test func lostAfterErrorCycleAcrossVersions() async throws {
    let claudeError = try fixture084 { elements in
        if let index = elements.firstIndex(where: { $0["provider"] as? String == "claude" }) {
            elements[index] = ["provider": "claude", "error": "Cookie expired"]
        }
    }
    let cli = FakeCLI([
        .stdout(try fixture084()),
        .stdout(claudeError),
        .stdout(try fixture084 { removeSecondary(of: "claude", in: &$0) }),
    ])
    await cli.setVersion(version("0.84.0"))
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: TestClock(start))

    #expect(await engine.runCycle() == .published)
    await cli.setVersion(version("0.85.0"))
    #expect(await engine.runCycle() == .published)
    #expect(try heartbeat(in: store).compatibility == .ok)
    #expect(await engine.runCycle() == .published)

    let beat = try heartbeat(in: store)
    #expect(beat.compatibility == .degraded)
    #expect(beat.compatibilityIssues == ["Claude: weekly limit missing in 0.85.0"])
}

@Test func newHelperBuildDiscardsBaseline() async throws {
    let storage = FakeCompatibilityStorage()
    let first = FakeCLI([.stdout(try fixture084())])
    await first.setVersion(version("0.84.0"))
    let engine = makeEngine(cli: first, store: FakeCloudStore(), storage: storage, clock: TestClock(start), helperBuild: "b1")
    #expect(await engine.runCycle() == .published)
    #expect(storage.state?.baseline?.helperBuild == "b1")

    let second = FakeCLI([.stdout(try fixture084 { removeSecondary(of: "codex", in: &$0) })])
    await second.setVersion(version("0.85.0"))
    let store = FakeCloudStore()
    let restarted = makeEngine(cli: second, store: store, storage: storage, clock: TestClock(start), helperBuild: "b2")
    #expect(await restarted.runCycle() == .published)

    #expect(try heartbeat(in: store).compatibility == .ok)
    #expect(storage.state?.baseline?.helperBuild == "b2")
}

@Test func versionChangeSurvivesTimeoutAndRestart() async throws {
    let storage = FakeCompatibilityStorage()
    let clock = TestClock(start)
    let first = FakeCLI([.stdout(try fixture084()), .failure(CLIRunnerError.timedOut)])
    await first.setVersion(version("0.84.0"))
    let engine = makeEngine(cli: first, store: FakeCloudStore(), storage: storage, clock: clock)
    #expect(await engine.runCycle() == .published)
    await first.setVersion(version("0.85.0"))
    clock.advance(by: 300)
    #expect(await engine.runCycle() == .failed(CycleFailure(kind: .timedOut, message: "timedOut")))

    let second = FakeCLI([.stdout(try fixture084())])
    await second.setVersion(version("0.85.0"))
    let store = FakeCloudStore()
    clock.advance(by: 300)
    let restarted = makeEngine(cli: second, store: store, storage: storage, clock: clock)
    #expect(await restarted.runCycle() == .published)

    let beat = try heartbeat(in: store)
    #expect(beat.cliVersion == "0.85.0")
    #expect(beat.previousCliVersion == "0.84.0")
    #expect(beat.cliUpdatedAt == start.addingTimeInterval(300))
}

@Test func storageFailureDoesNotFailCycle() async throws {
    let cli = FakeCLI([.stdout(degradedJSON())])
    let store = FakeCloudStore()
    let storage = FakeCompatibilityStorage()
    storage.failEverything()
    let engine = makeEngine(cli: cli, store: store, storage: storage, clock: TestClock(start))

    #expect(await engine.runCycle() == .published)

    #expect(try heartbeat(in: store).compatibility == .degraded)
    #expect(storage.sampleCalls.isEmpty)
}

@Test func heartbeatRejectionStillPublishes() async throws {
    let json = try Fixture.data("usage-2026-10-28.json")
    let cli = FakeCLI([.stdout(json), .failure(CLIRunnerError.timedOut), .stdout(json)])
    let store = FakeCloudStore()
    store.failSaves(ofType: CloudRecords.Heartbeat.type, with: FakeStoreError(description: "quota for ops@example.com"))
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: TestClock(start))

    #expect(await engine.runCycle() == .published)

    #expect(store.records[CloudRecords.Snapshot.recordName] != nil)
    #expect(store.records.values.filter { $0.recordType == CloudRecords.History.type }.count == 3)
    #expect(store.records[CloudRecords.Heartbeat.recordName] == nil)
    #expect(await engine.lastHeartbeatSaveError == "quota for <redacted>")
    #expect(await engine.lastError == nil)

    #expect(await engine.runCycle() == .failed(CycleFailure(kind: .timedOut, message: "timedOut")))
    #expect(await engine.lastHeartbeatSaveError != nil)

    store.allowSaves(ofType: CloudRecords.Heartbeat.type)
    #expect(await engine.runCycle() == .published)
    #expect(await engine.lastHeartbeatSaveError == nil)
    #expect(store.records[CloudRecords.Heartbeat.recordName] != nil)
}

@Test func snapshotSaveFailureFails() async throws {
    let cli = FakeCLI([.stdout(try Fixture.data("usage-2026-10-28.json"))])
    let store = FakeCloudStore()
    store.failSaves(ofType: CloudRecords.Snapshot.type, with: FakeStoreError(description: "rejected"))
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: TestClock(start))

    #expect(await engine.runCycle() == .failed(CycleFailure(kind: .other, message: "rejected")))

    #expect(store.records[CloudRecords.Snapshot.recordName] == nil)
    #expect(try heartbeat(in: store).lastError == "rejected")
    #expect(try heartbeat(in: store).compatibility == .ok)
    #expect(await engine.lastSnapshot == nil)
}

@Test func samplePruningRunsDaily() async throws {
    let json = try Fixture.data("usage-2026-10-28.json")
    let cli = FakeCLI([.stdout(json), .stdout(json), .failure(CLIRunnerError.timedOut)])
    let store = FakeCloudStore()
    store.failHistoryFetches(with: FakeStoreError(description: "network"))
    let storage = FakeCompatibilityStorage()
    let clock = TestClock(start)
    let engine = makeEngine(cli: cli, store: store, storage: storage, clock: clock)
    let month: TimeInterval = 30 * 24 * 3600

    #expect(await engine.runCycle() == .published)
    clock.advance(by: 3600)
    #expect(await engine.runCycle() == .published)
    clock.advance(by: 24 * 3600)
    #expect(await engine.runCycle() == .failed(CycleFailure(kind: .timedOut, message: "timedOut")))

    #expect(storage.pruneCutoffs == [start.addingTimeInterval(-month), start.addingTimeInterval(25 * 3600 - month)])
}
#endif
