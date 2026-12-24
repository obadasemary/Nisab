#if os(macOS)
import Foundation
import Synchronization
import Testing
@testable import NisabCore

private extension SchedulerTick {
    var usageSync: CycleOutcome? {
        if case .ran(let usage, _) = self { usage.sync } else { nil }
    }

    var costOutcome: CostCycleOutcome? {
        if case .ran(_, let cost) = self { cost } else { nil }
    }

    var alerts: AlertOutcome? {
        if case .ran(let usage, _) = self { usage.alerts } else { nil }
    }
}

@Suite struct CycleSchedulerTests {
    private let start = Date(timeIntervalSince1970: 1_794_852_000)

    private final class Clock: Sendable {
        private let value: Mutex<Date>

        init(_ date: Date) {
            value = Mutex(date)
        }

        var now: Date { value.withLock { $0 } }

        func advance(_ seconds: TimeInterval) {
            value.withLock { $0 = $0.addingTimeInterval(seconds) }
        }
    }

    private func makeScheduler(cli: RoutingCLI, clock: Clock) -> CycleScheduler {
        let store = AssetCapturingStore()
        let usage = SyncEngine(
            cli: cli,
            store: store,
            config: SyncEngineConfig(macName: "Mac", helperVersion: "1", cliVersion: "1"),
            now: { clock.now }
        )
        var costConfig = CostSyncConfig()
        costConfig.timeZone = { TimeZone(identifier: "UTC")! }
        costConfig.assetDirectory = FileManager.default.temporaryDirectory
            .appending(path: "NisabSchedulerTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let cost = CostSyncEngine(cli: cli, store: store, config: costConfig, now: { clock.now })
        return CycleScheduler(usage: Self.coordinator(usage), cost: cost, now: { clock.now })
    }

    private static func coordinator(_ sync: SyncEngine) -> CycleCoordinator {
        CycleCoordinator(sync: sync, alerts: AlertEngine(store: FakeAlertStore(), observationStorage: nil))
    }

    private func usageOutput() throws -> Result<CLIOutput, any Error> {
        .stdout(try Fixture.data("usage-2026-10-28.json"))
    }

    private func costOutput() throws -> Result<CLIOutput, any Error> {
        .stdout(try costJSON(failing: []))
    }

    private func costOutput(omitting omitted: Set<String>) throws -> Result<CLIOutput, any Error> {
        .stdout(try costJSON(failing: [], omitting: omitted))
    }

    private func costOutput(failing providers: Set<String>) throws -> Result<CLIOutput, any Error> {
        .stdout(try costJSON(failing: providers))
    }

    private func costJSON(failing providers: Set<String>, omitting omitted: Set<String> = []) throws -> Data {
        let fixture = try JSONSerialization.jsonObject(with: Fixture.data("cost-synthetic-365.json"))
        let elements = try #require(fixture as? [[String: Any]])
        let result = elements.compactMap { element -> [String: Any]? in
            guard let provider = element["provider"] as? String, element["error"] == nil, !omitted.contains(provider) else { return nil }
            guard providers.contains(provider) else { return element }
            return ["provider": provider, "error": ["message": "No session"], "daily": [Any]()]
        }
        return try JSONSerialization.data(withJSONObject: result)
    }

    private func costRunTimes(_ cost: [Result<CLIOutput, any Error>], until end: Int) async throws -> [Int] {
        let offsets = Array(stride(from: 0, through: end, by: 300))
        let cli = RoutingCLI(usage: try offsets.map { _ in try usageOutput() }, cost: cost)
        let clock = Clock(start)
        let scheduler = makeScheduler(cli: cli, clock: clock)
        var times: [Int] = []
        for offset in offsets {
            if offset > 0 { clock.advance(300) }
            if await scheduler.tick().costOutcome != nil { times.append(offset) }
        }
        return times
    }

    @Test func firstTickRunsUsageThenCost() async throws {
        let cli = RoutingCLI(usage: [try usageOutput()], cost: [try costOutput()])
        let scheduler = makeScheduler(cli: cli, clock: Clock(start))

        let tick = await scheduler.tick()

        #expect(tick.usageSync == .published)
        #expect(tick.costOutcome == .published(["claude", "codex", "cursor"]))
        guard case .evaluated = tick.alerts else {
            Issue.record("expected the scheduler's usage step to evaluate alerts, got \(String(describing: tick.alerts))")
            return
        }
        #expect(await cli.calls == ["usage", "cost"])
        #expect(await cli.versionCalls == 1)
        #expect(await scheduler.lastCostAttempt == start)
    }

    @Test func costWaitsAnHour() async throws {
        let cli = RoutingCLI(usage: [try usageOutput(), try usageOutput(), try usageOutput()], cost: [try costOutput(), try costOutput()])
        let clock = Clock(start)
        let scheduler = makeScheduler(cli: cli, clock: clock)
        _ = await scheduler.tick()

        clock.advance(300)
        let second = await scheduler.tick()

        #expect(second.usageSync == .published)
        #expect(second.costOutcome == nil)
        #expect(await cli.calls == ["usage", "cost", "usage"])

        clock.advance(3300)
        let third = await scheduler.tick()

        #expect(third.usageSync == .published)
        #expect(third.costOutcome == .published(["claude", "codex", "cursor"]))
        #expect(await cli.calls == ["usage", "cost", "usage", "usage", "cost"])
    }

    @Test func manualSyncRunsCostEarly() async throws {
        let cli = RoutingCLI(usage: [try usageOutput(), try usageOutput(), try usageOutput()], cost: [try costOutput(), try costOutput()])
        let clock = Clock(start)
        let scheduler = makeScheduler(cli: cli, clock: clock)
        _ = await scheduler.tick()

        clock.advance(300)
        let manual = await scheduler.tick(includingCost: true)
        #expect(manual.costOutcome == .published(["claude", "codex", "cursor"]))
        #expect(await scheduler.lastCostAttempt == start.addingTimeInterval(300))

        clock.advance(300)
        let next = await scheduler.tick()
        #expect(next.costOutcome == nil)
        #expect(await cli.calls == ["usage", "cost", "usage", "cost", "usage"])
    }

    @Test func costToleranceEdgeIsExact() async throws {
        let cli = RoutingCLI(usage: [try usageOutput(), try usageOutput(), try usageOutput()], cost: [try costOutput(), try costOutput()])
        let clock = Clock(start)
        let scheduler = makeScheduler(cli: cli, clock: clock)
        _ = await scheduler.tick()

        clock.advance(3539)
        let early = await scheduler.tick()
        #expect(early.usageSync == .published)
        #expect(early.costOutcome == nil)
        #expect(await scheduler.lastCostAttempt == start)

        clock.advance(1)
        let due = await scheduler.tick()
        #expect(due.usageSync == .published)
        #expect(due.costOutcome == .published(["claude", "codex", "cursor"]))
        #expect(await scheduler.lastCostAttempt == start.addingTimeInterval(3540))
    }

    private final class ClockAdvancingCLI: CLIRunning {
        let base: RoutingCLI
        let clock: Clock
        let usageDurations: Mutex<[TimeInterval]>

        init(base: RoutingCLI, clock: Clock, usageDurations: [TimeInterval]) {
            self.base = base
            self.clock = clock
            self.usageDurations = Mutex(usageDurations)
        }

        func run(arguments: [String], timeout: TimeInterval) async throws -> CLIOutput {
            if arguments.first == "usage" {
                let seconds = usageDurations.withLock { $0.isEmpty ? 0 : $0.removeFirst() }
                clock.advance(seconds)
            }
            return try await base.run(arguments: arguments, timeout: timeout)
        }
    }

    @Test func costCadenceIgnoresUsageDurationJitter() async throws {
        let base = RoutingCLI(
            usage: [try usageOutput(), try usageOutput()],
            cost: [try costOutput(), try costOutput()]
        )
        let clock = Clock(start)
        let cli = ClockAdvancingCLI(base: base, clock: clock, usageDurations: [90, 10])
        let store = AssetCapturingStore()
        let usage = SyncEngine(
            cli: cli,
            store: store,
            config: SyncEngineConfig(macName: "Mac", helperVersion: "1", cliVersion: "1"),
            now: { clock.now }
        )
        var costConfig = CostSyncConfig()
        costConfig.timeZone = { TimeZone(identifier: "UTC")! }
        costConfig.assetDirectory = FileManager.default.temporaryDirectory
            .appending(path: "NisabSchedulerTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        let cost = CostSyncEngine(cli: cli, store: store, config: costConfig, now: { clock.now })
        let scheduler = CycleScheduler(usage: Self.coordinator(usage), cost: cost, now: { clock.now })

        _ = await scheduler.tick()
        clock.advance(3600 - 90)
        let second = await scheduler.tick()

        #expect(second.usageSync == .published)
        #expect(second.costOutcome == .published(["claude", "codex", "cursor"]))
        #expect(await base.calls == ["usage", "cost", "usage", "cost"])
    }

    @Test func failedCostAttemptWaitsAnHour() async throws {
        let cli = RoutingCLI(
            usage: [try usageOutput(), try usageOutput(), try usageOutput()],
            cost: [.failure(CLIRunnerError.timedOut), try costOutput()]
        )
        let clock = Clock(start)
        let scheduler = makeScheduler(cli: cli, clock: clock)

        let first = await scheduler.tick()
        guard case .ran(_, .some(.failed)) = first else {
            Issue.record("expected failed cost, got \(first)")
            return
        }

        clock.advance(300)
        let second = await scheduler.tick()
        #expect(second.usageSync == .published)
        #expect(second.costOutcome == nil)
        #expect(await cli.calls == ["usage", "cost", "usage"])

        clock.advance(3300)
        let third = await scheduler.tick()
        #expect(third.usageSync == .published)
        #expect(third.costOutcome == .published(["claude", "codex", "cursor"]))
        #expect(await cli.calls == ["usage", "cost", "usage", "usage", "cost"])
    }

    @Test func costRunsEvenWhenUsageFails() async throws {
        let cli = RoutingCLI(usage: [.failure(CLIRunnerError.timedOut)], cost: [try costOutput()])
        let scheduler = makeScheduler(cli: cli, clock: Clock(start))

        let tick = await scheduler.tick()

        guard case .ran(let report, .some(.published(let providers))) = tick, case .failed = report.sync else {
            Issue.record("expected failed usage and published cost, got \(tick)")
            return
        }
        #expect(providers == ["claude", "codex", "cursor"])
        #expect(await cli.calls == ["usage", "cost"])
    }

    @Test func overlappingTickIsBusyAndCLIsNeverOverlap() async throws {
        let cli = RoutingCLI(usage: [try usageOutput()], cost: [try costOutput()])
        await cli.holdNext("cost")
        let scheduler = makeScheduler(cli: cli, clock: Clock(start))

        let first = Task { await scheduler.tick() }
        await cli.waitUntilRunning("cost")
        let second = await scheduler.tick()
        await cli.release("cost")
        let firstTick = await first.value

        #expect(second == .busy)
        #expect(firstTick.usageSync == .published)
        #expect(firstTick.costOutcome == .published(["claude", "codex", "cursor"]))
        #expect(await cli.maxConcurrent == 1)
        #expect(await cli.calls == ["usage", "cost"])
    }

    @Test func skippedCostRetriesAfterFiveMinutes() async throws {
        let times = try await costRunTimes([costOutput(failing: ["cursor"]), costOutput(), costOutput()], until: 3600)

        #expect(times == [0, 300, 3600])
    }

    @Test func allProvidersSkippedRetriesToo() async throws {
        let times = try await costRunTimes([costOutput(failing: ["claude", "codex", "cursor"]), costOutput()], until: 900)

        #expect(times == [0, 300])
    }

    @Test func persistentSkipRetriesTwiceThenStaysHourly() async throws {
        let skipped = try costOutput(failing: ["cursor"])

        let times = try await costRunTimes(Array(repeating: skipped, count: 5), until: 7200)

        #expect(times == [0, 300, 600, 3600, 7200])
    }

    @Test func recoveredProviderCanRetryAgain() async throws {
        let skipped = try costOutput(failing: ["cursor"])

        let times = try await costRunTimes([skipped, skipped, skipped, costOutput(), skipped, costOutput()], until: 7800)

        #expect(times == [0, 300, 600, 3600, 7200, 7500])
    }

    @Test func missingProviderDoesNotCountAsRecovered() async throws {
        let cursor = try costOutput(failing: ["cursor"])

        let times = try await costRunTimes([cursor, cursor, cursor, costOutput(omitting: ["cursor"]), cursor], until: 7800)

        #expect(times == [0, 300, 600, 3600, 7200])
    }

    @Test func newSkipRetriesBesideAnExhaustedOne() async throws {
        let cursor = try costOutput(failing: ["cursor"])

        let times = try await costRunTimes([cursor, cursor, cursor, costOutput(failing: ["cursor", "codex"]), cursor], until: 4500)

        #expect(times == [0, 300, 600, 3600, 3900])
    }

    @Test func healthyCostStaysHourly() async throws {
        let times = try await costRunTimes([costOutput(), costOutput()], until: 3600)

        #expect(times == [0, 3600])
    }
}
#endif
