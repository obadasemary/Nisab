#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

@Test func heartbeatOmitsCliVersionWhenFirstVersionReadFails() async throws {
    let json = try Fixture.data("usage-2026-10-28.json")
    let cli = FakeCLI([.stdout(json)])
    await cli.setVersion(.failure(CLIRunnerError.timedOut))
    let store = FakeCloudStore()
    let engine = SyncEngine(
        cli: cli,
        store: store,
        config: SyncEngineConfig(macName: "mbp", helperVersion: "1.0.0", cliVersion: "unknown"),
        compatibilityStorage: FakeCompatibilityStorage(),
        now: { Date(timeIntervalSince1970: 1_800_000_000) }
    )

    #expect(await engine.runCycle() == .published)

    let record = try #require(store.records[CloudRecords.Heartbeat.recordName])
    #expect(record["cliVersion"] == nil)
    #expect(try CloudRecords.heartbeat(from: record).cliVersion == nil)
}
#endif
