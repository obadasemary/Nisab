#if os(macOS)
import CloudKit
import Foundation
import Synchronization
import Testing
@testable import NisabCore

@Suite struct CostSyncEngineTests {
    private let start = Date(timeIntervalSince1970: 1_794_852_000)
    private let utc = TimeZone(identifier: "UTC")!

    private func makeDirectory() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "NisabCostTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    private func makeEngine(
        cli: RoutingCLI,
        store: AssetCapturingStore,
        directory: URL,
        timeZone: (@Sendable () -> TimeZone)? = nil
    ) -> CostSyncEngine {
        var config = CostSyncConfig()
        config.timeZone = timeZone ?? { TimeZone(identifier: "UTC")! }
        config.assetDirectory = directory
        let date = start
        return CostSyncEngine(cli: cli, store: store, config: config, now: { date })
    }

    private func files(in directory: URL) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))) ?? []
    }

    private func claudeElement(days: Int = 2) throws -> String {
        let costs = try CodexBarCostDecoder.decode(Fixture.data("cost-synthetic-365.json"))
        let claude = try #require(costs.first { $0.provider == "claude" })
        let encoded = try JSONEncoder().encode(Array(claude.daily.prefix(days)))
        let history = try #require(String(bytes: encoded, encoding: .utf8))
        return #"{"provider":"claude","daily":\#(history)}"#
    }

    @Test func publishesOneRecordPerHealthyProvider() async throws {
        let directory = makeDirectory()
        let cli = RoutingCLI(cost: [.success(CLIOutput(stdout: try Fixture.data("cost-synthetic-365.json"), exitCode: 1))])
        let store = AssetCapturingStore()
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        #expect(outcome == .published(["claude", "codex", "cursor"]))
        #expect(Set(store.records.keys) == ["cost-claude", "cost-codex", "cost-cursor"])
        let asset = try #require(store.assets["cost-claude"])
        let history = try CostHistory.decode(Gzip.decompress(asset))
        #expect(history.capturedAt == start)
        #expect(history.timeZoneIdentifier == utc.identifier)
        #expect(history.cost.daily.count == 45)
        #expect(store.saveCount == 1)
        #expect(await cli.calls == ["cost"])
        #expect(await cli.lastArguments == ["cost", "--format", "json", "--days", "365"])
        #expect(await cli.lastTimeout == 300)
        #expect(await engine.lastPublishedAt == start)
        #expect(await engine.lastError == nil)
    }

    @Test func erroredProviderKeepsPreviousRecord() async throws {
        let directory = makeDirectory()
        let json = #"[{"provider":"cursor","error":{"message":"Cookie source is off"},"daily":[]},"# + (try claudeElement()) + "]"
        let cli = RoutingCLI(cost: [.success(CLIOutput(stdout: Data(json.utf8), exitCode: 1))])
        let store = AssetCapturingStore()
        let seeded = CKRecord(recordType: CloudRecords.CostHistory.type, recordID: CKRecord.ID(recordName: "cost-cursor"))
        store.seed(seeded)
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        #expect(outcome == .published(["claude"]))
        #expect(store.records["cost-cursor"] === seeded)
        #expect(store.records["cost-claude"] != nil)
        #expect(await engine.lastSkipped.map(\.provider) == ["cursor"])
    }

    @Test func skippedProviderCarriesSanitizedReason() async throws {
        let json = #"[{"provider":"cursor","error":{"message":"No session for me@example.com"},"daily":[]},"# + (try claudeElement()) + "]"
        let cli = RoutingCLI(cost: [.success(CLIOutput(stdout: Data(json.utf8), exitCode: 1))])
        let engine = makeEngine(cli: cli, store: AssetCapturingStore(), directory: makeDirectory())

        _ = await engine.runCycle()

        #expect(await engine.lastSkipped == [SkippedProvider(provider: "cursor", reason: "No session for <redacted>")])
    }

    @Test func skippedProvidersResetEveryCycle() async throws {
        let directory = makeDirectory()
        let errored = #"[{"provider":"cursor","error":{"message":"off"},"daily":[]},"# + (try claudeElement()) + "]"
        let cli = RoutingCLI(cost: [
            .success(CLIOutput(stdout: Data(errored.utf8), exitCode: 1)),
            .success(CLIOutput(stdout: Data(("[" + (try claudeElement()) + "]").utf8), exitCode: 0)),
            .failure(CLIRunnerError.timedOut)
        ])
        let engine = makeEngine(cli: cli, store: AssetCapturingStore(), directory: directory)

        _ = await engine.runCycle()
        #expect(await engine.lastSkipped.map(\.provider) == ["cursor"])
        _ = await engine.runCycle()
        #expect(await engine.lastSkipped.isEmpty)
        _ = await engine.runCycle()
        #expect(await engine.lastSkipped.isEmpty)
    }

    @Test func duplicateProviderPublishesTheFirstElementOnly() async throws {
        let directory = makeDirectory()
        let json = "[" + (try claudeElement(days: 2)) + "," + (try claudeElement(days: 1)) + "]"
        let cli = RoutingCLI(cost: [.stdout(Data(json.utf8))])
        let store = AssetCapturingStore()
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        #expect(outcome == .published(["claude"]))
        #expect(store.records.count == 1)
        let asset = try #require(store.assets["cost-claude"])
        #expect(try CostHistory.decode(Gzip.decompress(asset)).cost.daily.count == 2)
    }

    @Test func providerWithUnspecifiedErrorIsNotPublished() async throws {
        let directory = makeDirectory()
        let json = #"[{"provider":"cursor","error":{"code":3},"daily":[]},"# + (try claudeElement()) + "]"
        let cli = RoutingCLI(cost: [.success(CLIOutput(stdout: Data(json.utf8), exitCode: 0))])
        let store = AssetCapturingStore()
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        #expect(outcome == .published(["claude"]))
        #expect(store.records["cost-cursor"] == nil)
    }

    @Test func malformedElementIsNotPublished() async throws {
        let directory = makeDirectory()
        let json = #"[{"provider":"cursor","daily":"garbage"},"# + (try claudeElement()) + "]"
        let cli = RoutingCLI(cost: [.success(CLIOutput(stdout: Data(json.utf8), exitCode: 0))])
        let store = AssetCapturingStore()
        let seeded = CKRecord(recordType: CloudRecords.CostHistory.type, recordID: CKRecord.ID(recordName: "cost-cursor"))
        store.seed(seeded)
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        #expect(outcome == .published(["claude"]))
        #expect(store.records["cost-cursor"] === seeded)
    }

    @Test func allProvidersFailedIsAFailure() async throws {
        let directory = makeDirectory()
        let json = #"[{"provider":"pi","error":"Pi history unavailable","daily":[]}]"#
        let cli = RoutingCLI(cost: [.success(CLIOutput(stdout: Data(json.utf8), exitCode: 1))])
        let store = AssetCapturingStore()
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        guard case .failed(let failure) = outcome else {
            Issue.record("expected failure, got \(outcome)")
            return
        }
        #expect(failure.kind == .exit)
        #expect(failure.message.contains("Pi history unavailable"))
        #expect(store.saveCount == 0)
        #expect(await engine.lastError != nil)
    }

    @Test func allProvidersErroredWithCleanExitNamesThem() async throws {
        let directory = makeDirectory()
        let json = #"[{"provider":"pi","error":"Pi history unavailable","daily":[]},{"provider":"cursor","error":"Cookies off","daily":[]}]"#
        let cli = RoutingCLI(cost: [.success(CLIOutput(stdout: Data(json.utf8), exitCode: 0))])
        let store = AssetCapturingStore()
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        #expect(outcome == .failed(CycleFailure(kind: .noProviders, message: "Every provider reported an error: pi, cursor")))
        #expect(await engine.lastSkipped.map(\.provider) == ["pi", "cursor"])
        #expect(store.saveCount == 0)
    }

    @Test func timeoutWritesNothingAndCleansUp() async throws {
        let directory = makeDirectory()
        let cli = RoutingCLI(cost: [.failure(CLIRunnerError.timedOut)])
        let store = AssetCapturingStore()
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        #expect(outcome == .failed(CycleFailure(kind: .timedOut, message: "timedOut")))
        #expect(store.saveCount == 0)
        #expect(files(in: directory).isEmpty)
    }

    @Test func nonJSONFails() async throws {
        let directory = makeDirectory()
        let cli = RoutingCLI(cost: [.stdout(Data("not json".utf8))])
        let store = AssetCapturingStore()
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        guard case .failed(let failure) = outcome else {
            Issue.record("expected failure, got \(outcome)")
            return
        }
        #expect(failure.kind == .other)
        #expect(store.saveCount == 0)
    }

    @Test func emptyArrayFails() async throws {
        let directory = makeDirectory()
        let cli = RoutingCLI(cost: [.stdout(Data("[]".utf8))])
        let store = AssetCapturingStore()
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        #expect(outcome == .failed(CycleFailure(kind: .noProviders, message: HelperError.noProviders.wireText)))
        #expect(store.saveCount == 0)
    }

    @Test func saveFailureCleansUpAssets() async throws {
        let directory = makeDirectory()
        let cli = RoutingCLI(cost: [.stdout(try Fixture.data("cost-synthetic-365.json"))])
        let store = AssetCapturingStore()
        store.failSaves(with: FakeStoreError(description: "offline"))
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let outcome = await engine.runCycle()

        guard case .failed = outcome else {
            Issue.record("expected failure, got \(outcome)")
            return
        }
        #expect(files(in: directory).isEmpty)
        #expect(await engine.lastPublishedAt == nil)
    }

    @Test func overlappingRunIsSkipped() async throws {
        let directory = makeDirectory()
        let cli = RoutingCLI(cost: [.stdout(try Fixture.data("cost-synthetic-365.json"))])
        await cli.holdNext("cost")
        let store = AssetCapturingStore()
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        let first = Task { await engine.runCycle() }
        await cli.waitUntilRunning("cost")
        let second = await engine.runCycle()
        await cli.release()
        let firstOutcome = await first.value

        #expect(second == .skippedBusy)
        #expect(firstOutcome == .published(["claude", "codex", "cursor"]))
        #expect(await cli.maxConcurrent == 1)
    }

    @Test func assetsAreRemovedAfterSuccess() async throws {
        let directory = makeDirectory()
        let cli = RoutingCLI(cost: [.stdout(try Fixture.data("cost-synthetic-365.json"))])
        let store = AssetCapturingStore()
        let engine = makeEngine(cli: cli, store: store, directory: directory)

        _ = await engine.runCycle()

        #expect(files(in: directory).isEmpty)
        #expect(store.assets.count == 3)
    }

    @Test func zoneChangeDuringRunKeepsPreviousRecords() async throws {
        let directory = makeDirectory()
        let cli = RoutingCLI(cost: [.stdout(try Fixture.data("cost-synthetic-365.json"))])
        await cli.holdNext("cost")
        let store = AssetCapturingStore()
        let calls = Mutex(0)
        let engine = makeEngine(cli: cli, store: store, directory: directory) {
            let call = calls.withLock { value -> Int in
                value += 1
                return value
            }
            return TimeZone(identifier: call == 1 ? "UTC" : "Asia/Tokyo")!
        }

        let run = Task { await engine.runCycle() }
        await cli.waitUntilRunning("cost")
        await cli.release()
        let outcome = await run.value

        #expect(outcome == .failed(CycleFailure(kind: .other, message: "Cost bucket time zone changed during the run")))
        #expect(store.saveCount == 0)
        #expect(files(in: directory).isEmpty)
    }
}
#endif
