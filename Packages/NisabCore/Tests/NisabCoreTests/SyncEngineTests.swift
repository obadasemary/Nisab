#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func makeEngine(cli: FakeCLI, store: FakeCloudStore, clock: TestClock) -> SyncEngine {
    SyncEngine(
        cli: cli,
        store: store,
        config: SyncEngineConfig(macName: "mbp", helperVersion: "1.0.0", cliVersion: "0.82.0"),
        now: { clock.now }
    )
}

private func historyRecords(in store: FakeCloudStore) -> [CKRecord] {
    store.records.values.filter { $0.recordType == CloudRecords.History.type }
}

@Test func successfulCyclePublishesSnapshotHistoryAndHeartbeat() async throws {
    let cli = FakeCLI([.stdout(try Fixture.data("usage-2026-10-28.json"))])
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, clock: TestClock(start))

    let outcome = await engine.runCycle()

    #expect(outcome == .published)
    #expect(store.records[CloudRecords.Snapshot.recordName] != nil)
    let heartbeat = try #require(store.records[CloudRecords.Heartbeat.recordName])
    #expect(heartbeat["lastError"] == nil)
    #expect(historyRecords(in: store).count == 3)
    #expect(store.saveCount == 2)
    #expect(await engine.lastSnapshot?.providers.count == 3)
    #expect(await engine.lastError == nil)
    #expect(await engine.isRunning == false)
}

@Test func secondCycleWithinHistoryIntervalWritesNoHistory() async throws {
    let json = try Fixture.data("usage-2026-10-28.json")
    let cli = FakeCLI([.stdout(json), .stdout(json)])
    let store = FakeCloudStore()
    let clock = TestClock(start)
    let engine = makeEngine(cli: cli, store: store, clock: clock)

    await engine.runCycle()
    clock.advance(by: 5 * 60)
    let outcome = await engine.runCycle()

    #expect(outcome == .published)
    #expect(historyRecords(in: store).count == 3)
    let snapshot = try CloudRecords.snapshot(from: #require(store.records[CloudRecords.Snapshot.recordName]))
    #expect(snapshot.generatedAt == start.addingTimeInterval(5 * 60))
}

@Test func cliFailureWritesHeartbeatErrorAndKeepsSnapshot() async throws {
    let cli = FakeCLI([.stdout(try Fixture.data("usage-2026-10-28.json")), .failure(CLIRunnerError.timedOut)])
    let store = FakeCloudStore()
    let clock = TestClock(start)
    let engine = makeEngine(cli: cli, store: store, clock: clock)

    await engine.runCycle()
    let snapshotBefore = try CloudRecords.snapshot(from: #require(store.records[CloudRecords.Snapshot.recordName]))
    clock.advance(by: 60)
    let outcome = await engine.runCycle()

    #expect(outcome == .failed(CycleFailure(kind: .timedOut, message: "timedOut")))
    let snapshotAfter = try CloudRecords.snapshot(from: #require(store.records[CloudRecords.Snapshot.recordName]))
    #expect(snapshotAfter == snapshotBefore)
    let heartbeat = try CloudRecords.heartbeat(from: #require(store.records[CloudRecords.Heartbeat.recordName]))
    #expect(heartbeat.lastError == "timedOut")
    #expect(heartbeat.lastSeenAt == start.addingTimeInterval(60))
    #expect(await engine.lastSnapshot == snapshotBefore)
    #expect(await engine.lastError == "timedOut")
}

@Test func invalidJSONIsReportedNotPublished() async throws {
    let cli = FakeCLI([.stdout(Data("not json".utf8))])
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, clock: TestClock(start))

    let outcome = await engine.runCycle()

    guard case .failed = outcome else {
        Issue.record("expected failure, got \(outcome)")
        return
    }
    #expect(store.records[CloudRecords.Snapshot.recordName] == nil)
    #expect(historyRecords(in: store).isEmpty)
    let heartbeat = try #require(store.records[CloudRecords.Heartbeat.recordName])
    #expect(heartbeat["lastError"] is String)
    #expect(await engine.lastSnapshot == nil)
}

@Test func concurrentCycleIsSkipped() async throws {
    let cli = FakeCLI([.stdout(try Fixture.data("usage-2026-10-28.json"))])
    await cli.holdNextCall()
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, clock: TestClock(start))

    let first = Task { await engine.runCycle() }
    await cli.waitUntilCalled()
    #expect(await engine.isRunning)

    let second = await engine.runCycle()
    #expect(second == .skippedBusy)
    #expect(store.saveCount == 0)

    await cli.release()
    #expect(await first.value == .published)
    #expect(await cli.callCount == 1)
}

@Test func pruneDeletesOldHistoryOnly() async throws {
    let usage = try #require(CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json")).first)
    let store = FakeCloudStore()
    let clock = TestClock(start)
    let old = HistoryPoint(usage, capturedAt: start.addingTimeInterval(-31 * 24 * 3600))
    let recent = HistoryPoint(usage, capturedAt: start.addingTimeInterval(-24 * 3600))
    store.seed(CloudRecords.record(old))
    store.seed(CloudRecords.record(recent))
    let engine = makeEngine(cli: FakeCLI(), store: store, clock: clock)

    let outcome = await engine.prune()

    #expect(outcome == .deleted(1))
    #expect(store.deleted == [old.recordName])
    #expect(store.records[recent.recordName] != nil)
    #expect(store.records[old.recordName] == nil)
}

private func heartbeat(in store: FakeCloudStore) throws -> Heartbeat {
    try CloudRecords.heartbeat(from: #require(store.records[CloudRecords.Heartbeat.recordName]))
}

private func snapshot(in store: FakeCloudStore) throws -> UsageSnapshot {
    try CloudRecords.snapshot(from: #require(store.records[CloudRecords.Snapshot.recordName]))
}

@Test func nonZeroExitWithUsableStdoutPublishes() async throws {
    let json = try Fixture.data("usage-provider-failure-synthetic.json")
    let cli = FakeCLI([.success(CLIOutput(stdout: json, stderr: "codex: session expired", exitCode: 1))])
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, clock: TestClock(start))

    let outcome = await engine.runCycle()

    #expect(outcome == .published)
    #expect(try snapshot(in: store).providers.map(\.provider) == ["claude", "codex", "cursor"])
    #expect(try snapshot(in: store).providers[1].error == "Codex session expired. Run codex login to sign in again.")
    #expect(try heartbeat(in: store).lastError == nil)
    #expect(await engine.lastError == nil)
}

@Test func nonZeroExitWithOneHealthyAndOneFailedProviderPublishes() async throws {
    let json = #"""
    [{"provider":"claude","error":{"code":1,"message":"Cookie expired","kind":"provider"}},
     {"provider":"codex","usage":{"primary":{"usedPercent":5,"resetsAt":"2026-10-28T22:58:41Z","windowMinutes":300}}}]
    """#
    let cli = FakeCLI([.success(CLIOutput(stdout: Data(json.utf8), stderr: "", exitCode: 1))])
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, clock: TestClock(start))

    #expect(await engine.runCycle() == .published)
    #expect(try snapshot(in: store).providers.map(\.error) == ["Cookie expired", nil])
    #expect(try heartbeat(in: store).lastError == nil)
}

@Test func nonZeroExitWithOnlyErrorCardsFailsAndKeepsSnapshot() async throws {
    let cliError = Data(#"[{"provider":"cli","source":"cli","error":{"code":1,"message":"Config error for bob@example.com","kind":"config"}}]"#.utf8)
    let allFailed = Data(#"[{"provider":"claude","error":"Cookie expired"},{"provider":"codex","error":{"code":1,"message":"Signed out"}}]"#.utf8)
    let cli = FakeCLI([
        .stdout(try Fixture.data("usage-2026-10-28.json")),
        .success(CLIOutput(stdout: cliError, stderr: "", exitCode: 1)),
        .success(CLIOutput(stdout: allFailed, stderr: "two providers failed", exitCode: 2)),
    ])
    let store = FakeCloudStore()
    let clock = TestClock(start)
    let engine = makeEngine(cli: cli, store: store, clock: clock)

    #expect(await engine.runCycle() == .published)
    #expect(await engine.lastCodexReading == .healthy)
    let before = try snapshot(in: store)
    let savesBefore = store.saveCount
    clock.advance(by: 60)
    let cliOutcome = await engine.runCycle()

    #expect(cliOutcome == .failed(CycleFailure(kind: .exit, exitCode: 1, message: "exit 1: Config error for <redacted>")))
    #expect(try snapshot(in: store) == before)
    #expect(try heartbeat(in: store).lastError == "exit 1: Config error for <redacted>")
    #expect(try heartbeat(in: store).lastSeenAt == start.addingTimeInterval(60))
    #expect(store.saveCount == savesBefore + 1)
    #expect(store.records.values.filter { $0.recordType == CloudRecords.Snapshot.type }.count == 1)
    #expect(await engine.lastSnapshot == before)

    #expect(await engine.lastCodexReading == .unknown)

    let allFailedOutcome = await engine.runCycle()

    #expect(await engine.lastCodexReading == .failed)
    #expect(allFailedOutcome == .failed(CycleFailure(kind: .exit, exitCode: 2, message: "exit 2: two providers failed")))
    #expect(try snapshot(in: store) == before)
    #expect(await engine.lastSnapshot == before)
}

@Test func nonZeroExitWithUnusableStdoutFailsWithExitCode() async throws {
    let cli = FakeCLI([
        .stdout(try Fixture.data("usage-2026-10-28.json")),
        .success(CLIOutput(stdout: Data("garbage".utf8), stderr: "boom", exitCode: 2)),
        .success(CLIOutput(stdout: Data(), stderr: "", exitCode: 1)),
        .success(CLIOutput(stdout: Data("[]".utf8), stderr: "nothing", exitCode: 1)),
    ])
    let store = FakeCloudStore()
    let clock = TestClock(start)
    let engine = makeEngine(cli: cli, store: store, clock: clock)

    await engine.runCycle()
    let before = try snapshot(in: store)
    clock.advance(by: 60)
    let garbage = await engine.runCycle()
    let empty = await engine.runCycle()
    let emptyList = await engine.runCycle()

    #expect(garbage == .failed(CycleFailure(kind: .exit, exitCode: 2, message: "exit 2: boom")))
    #expect(empty == .failed(CycleFailure(kind: .exit, exitCode: 1, message: "exit 1:")))
    #expect(emptyList == .failed(CycleFailure(kind: .exit, exitCode: 1, message: "exit 1: nothing")))
    #expect(try snapshot(in: store) == before)
    #expect(try heartbeat(in: store).lastError == "exit 1: nothing")
}

@Test(arguments: [#"[]"#, #"[{"usage":{}}]"#])
func exitZeroWithNoProvidersFails(json: String) async throws {
    let cli = FakeCLI([.stdout(try Fixture.data("usage-2026-10-28.json")), .stdout(Data(json.utf8))])
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, clock: TestClock(start))

    await engine.runCycle()
    let before = try snapshot(in: store)
    let outcome = await engine.runCycle()

    #expect(outcome == .failed(CycleFailure(kind: .noProviders, message: "CodexBar returned no providers")))
    #expect(try snapshot(in: store) == before)
    #expect(await engine.lastSnapshot == before)
    #expect(try heartbeat(in: store).lastError == "CodexBar returned no providers")
}

@Test func errorCardProviderWritesNoHistoryPoint() async throws {
    let cli = FakeCLI([.stdout(try Fixture.data("usage-provider-failure-synthetic.json"))])
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, clock: TestClock(start))

    #expect(await engine.runCycle() == .published)

    let providers = historyRecords(in: store).compactMap { $0["provider"] as? String }
    #expect(providers.sorted() == ["claude", "cursor"])
}

@Test func providerWithoutAnyWindowWritesNoHistoryPoint() async throws {
    let json = #"[{"provider":"claude","usage":{"primary":{"usedPercent":5}}},{"provider":"codex","usage":{}}]"#
    let cli = FakeCLI([.stdout(Data(json.utf8))])
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, clock: TestClock(start))

    #expect(await engine.runCycle() == .published)

    #expect(historyRecords(in: store).compactMap { $0["provider"] as? String } == ["claude"])
}

@Test func historyFetchFailureStillSavesSnapshotAndHeartbeat() async throws {
    let cli = FakeCLI([.stdout(try Fixture.data("usage-2026-10-28.json"))])
    let store = FakeCloudStore()
    store.failHistoryFetches(with: FakeStoreError(description: "network"))
    let engine = makeEngine(cli: cli, store: store, clock: TestClock(start))

    let outcome = await engine.runCycle()

    #expect(outcome == .published)
    #expect(try snapshot(in: store).providers.count == 3)
    #expect(try heartbeat(in: store).lastError == nil)
    #expect(historyRecords(in: store).isEmpty)
    #expect(store.saveCount == 2)
}

@Test func stderrIsRedactedAndTruncatedInHeartbeat() async throws {
    let stderr = "Cookie for alice.smith+work@example.co.uk expired\n\n\tretry   later " + String(repeating: "x", count: 400)
    let cli = FakeCLI([.success(CLIOutput(stdout: Data(), stderr: stderr, exitCode: 1))])
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, clock: TestClock(start))

    let outcome = await engine.runCycle()

    let lastError = try #require(try heartbeat(in: store).lastError)
    #expect(lastError.count == 200)
    #expect(lastError.hasPrefix("exit 1: Cookie for <redacted> expired retry later xxx"))
    #expect(!lastError.contains("@"))
    #expect(outcome == .failed(CycleFailure(kind: .exit, exitCode: 1, message: "exit 1: " + stderr)))
    guard case .failed(let failure) = outcome else {
        Issue.record("expected failure, got \(outcome)")
        return
    }
    #expect(failure.message == lastError)
    #expect(await engine.lastError == lastError)
}

@Test func sanitizerCollapsesRedactsAndTruncates() {
    #expect(ErrorText.sanitize("  a\n\n b\t c  ") == "a b c")
    #expect(ErrorText.sanitize("mail bob@example.com and x.y@sub.example.org.") == "mail <redacted> and <redacted>.")
    #expect(ErrorText.sanitize("no email @ here") == "no email @ here")
    #expect(ErrorText.sanitize(String(repeating: "y", count: 250)).count == 200)
}

@Test func pruneWithNothingOldReportsNothingToDelete() async throws {
    let usage = try #require(CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json")).first)
    let store = FakeCloudStore()
    store.seed(CloudRecords.record(HistoryPoint(usage, capturedAt: start.addingTimeInterval(-3600))))
    let engine = makeEngine(cli: FakeCLI(), store: store, clock: TestClock(start))

    #expect(await engine.prune() == .nothingToDelete)
    #expect(store.deleted.isEmpty)
}

@Test func pruneFailureIsReportedSanitised() async throws {
    let store = FakeCloudStore()
    store.failHistoryNames(with: FakeStoreError(description: "denied for owner@example.com\n  retry"))
    let engine = makeEngine(cli: FakeCLI(), store: store, clock: TestClock(start))

    #expect(await engine.prune() == .failed("denied for <redacted> retry"))
    #expect(await engine.lastError == "denied for <redacted> retry")
}
#endif
