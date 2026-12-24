#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)

private func makeEngine(cli: FakeCLI, store: FakeCloudStore, storage: FakeCompatibilityStorage, clock: TestClock) -> SyncEngine {
    SyncEngine(
        cli: cli,
        store: store,
        config: SyncEngineConfig(macName: "mbp", helperVersion: "1.0.0", cliVersion: "0.82.0"),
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

@Test func failedVersionReadDoesNotMoveBaseline() async throws {
    let missingWeekly = try fixture084 { removeSecondary(of: "codex", in: &$0) }
    let cli = FakeCLI([.stdout(try fixture084()), .stdout(missingWeekly), .stdout(missingWeekly)])
    await cli.setVersion(version("0.84.0"))
    let store = FakeCloudStore()
    let storage = FakeCompatibilityStorage()
    let engine = makeEngine(cli: cli, store: store, storage: storage, clock: TestClock(start))

    #expect(await engine.runCycle() == .published)
    await cli.setVersion(.failure(CLIRunnerError.timedOut))
    #expect(await engine.runCycle() == .published)
    let codex = storage.state?.baseline?.providers.first { $0.provider == "codex" }
    #expect(codex?.hasSecondary == true)

    await cli.setVersion(version("0.85.0"))
    #expect(await engine.runCycle() == .published)

    let beat = try heartbeat(in: store)
    #expect(beat.compatibility == .degraded)
    #expect(beat.compatibilityIssues == ["Codex: weekly limit missing in 0.85.0"])
}

@Test func nonZeroExitStillJudgesCompatibility() async throws {
    let json = Data(#"[{"provider":"claude","error":"Not logged in"},{"provider":"cursor","usage":{"primary":{"usedPercent":"high"}}}]"#.utf8)
    let cli = FakeCLI([.success(CLIOutput(stdout: json, stderr: "", exitCode: 1))])
    let store = FakeCloudStore()
    let storage = FakeCompatibilityStorage()
    let engine = makeEngine(cli: cli, store: store, storage: storage, clock: TestClock(start))

    guard case .failed(let failure) = await engine.runCycle() else {
        Issue.record("expected failure")
        return
    }

    #expect(failure.kind == .exit)
    let beat = try heartbeat(in: store)
    #expect(beat.compatibility == .degraded)
    #expect(beat.compatibilityIssues == ["Cursor: unreadable"])
    #expect(storage.sampleCalls.map(\.name) == ["usage-2027-01-15-v0.82.0-degraded"])
}

@Test func nonZeroExitWithAllElementsDroppedIsUnreadable() async throws {
    let cli = FakeCLI([.success(CLIOutput(stdout: Data(#"[{"usage":{}}]"#.utf8), stderr: "", exitCode: 1))])
    let store = FakeCloudStore()
    let storage = FakeCompatibilityStorage()
    let engine = makeEngine(cli: cli, store: store, storage: storage, clock: TestClock(start))

    await engine.runCycle()

    #expect(try heartbeat(in: store).compatibility == .unreadable)
    #expect(storage.sampleCalls.map(\.name) == ["usage-2027-01-15-v0.82.0-unreadable"])
}

@Test func nonZeroExitWithoutJSONCarriesVerdictForward() async throws {
    let cli = FakeCLI([
        .stdout(degradedJSON()),
        .success(CLIOutput(stdout: Data("garbage".utf8), stderr: "boom", exitCode: 2)),
    ])
    let store = FakeCloudStore()
    let storage = FakeCompatibilityStorage()
    let engine = makeEngine(cli: cli, store: store, storage: storage, clock: TestClock(start))

    await engine.runCycle()
    await engine.runCycle()

    #expect(try heartbeat(in: store).compatibility == .degraded)
    #expect(storage.sampleCalls.count == 1)
}

@Test func unreadableSampleNotesSkipKeyPaths() async throws {
    let cli = FakeCLI([.stdout(try fixture084()), .stdout(Data(#"{"not":"an array"}"#.utf8))])
    await cli.setVersion(version("0.84.0"))
    let storage = FakeCompatibilityStorage()
    let engine = makeEngine(cli: cli, store: FakeCloudStore(), storage: storage, clock: TestClock(start))

    await engine.runCycle()
    await engine.runCycle()

    let notes = try #require(storage.sampleCalls.first?.notes)
    #expect(notes.contains("## New key paths\n- n/a (output unreadable)"))
    #expect(!notes.contains("no baseline"))
}

@Test(arguments: ["CodexBar 0.85.0 (1234)", "CodexBar 0.85.0\nUpdate available", "0.85.0"])
func versionIsTheFirstVersionShapedToken(output: String) async throws {
    let cli = FakeCLI([.stdout(try fixture084())])
    await cli.setVersion(.stdout(Data(output.utf8)))
    let store = FakeCloudStore()
    let engine = makeEngine(cli: cli, store: store, storage: FakeCompatibilityStorage(), clock: TestClock(start))

    #expect(await engine.runCycle() == .published)

    #expect(try heartbeat(in: store).cliVersion == "0.85.0")
    #expect(await engine.lastVersionError == nil)
}
#endif
