#if os(macOS)
import CloudKit
import Foundation
import Testing
@testable import NisabCore

private struct Rig {
    let cli: FakeCLI
    let cloud: FakeCloudStore
    let alertStore: FakeAlertStore
    let clock: TestClock
    let coordinator: CycleCoordinator

    init(_ results: [Result<CLIOutput, any Error>], start: Date = AlertScenario.fixtureTime) {
        let clock = TestClock(start)
        let cli = FakeCLI(results)
        let cloud = FakeCloudStore()
        let alertStore = FakeAlertStore(readingThrough: cloud)
        let sync = SyncEngine(
            cli: cli,
            store: cloud,
            config: SyncEngineConfig(macName: "mbp", helperVersion: "1.0.0", cliVersion: "0.84.0"),
            now: { clock.now }
        )
        let alerts = AlertEngine(store: alertStore, observationStorage: FakeObservationStorage(), now: { clock.now })
        self.cli = cli
        self.cloud = cloud
        self.alertStore = alertStore
        self.clock = clock
        coordinator = CycleCoordinator(sync: sync, alerts: alerts, now: { clock.now })
    }
}

private func fixtureOutput() throws -> Result<CLIOutput, any Error> {
    .stdout(try Fixture.data("usage-2026-10-28.json"))
}

struct CycleCoordinatorTests {
    @Test func publishesThenEvaluatesThatSnapshot() async throws {
        let rig = Rig([try fixtureOutput()])
        await rig.coordinator.prepare()

        let report = try #require(await rig.coordinator.run())

        #expect(report.sync == .published)
        guard case .evaluated(let fired) = report.alerts else { Issue.record("expected evaluated, got \(String(describing: report.alerts))"); return }
        #expect(fired.count == 3)
        #expect(rig.cloud.records[CloudRecords.Snapshot.recordName] != nil)
        #expect(report.publishedAt == AlertScenario.fixtureTime)
    }

    @Test func alertFailureDoesNotChangePublish() async throws {
        let rig = Rig([try fixtureOutput()])
        rig.alertStore.failLookups()
        await rig.coordinator.prepare()

        let report = try #require(await rig.coordinator.run())

        #expect(report.sync == .published)
        guard case .failed = report.alerts else { Issue.record("expected failed, got \(String(describing: report.alerts))"); return }
        #expect(rig.cloud.records[CloudRecords.Snapshot.recordName] != nil)
    }

    @Test func failedPublishSkipsAlerts() async throws {
        let rig = Rig([.success(CLIOutput(stdout: Data("[]".utf8), stderr: "boom", exitCode: 1))])
        await rig.coordinator.prepare()

        let report = try #require(await rig.coordinator.run())

        guard case .failed = report.sync else { Issue.record("expected failed, got \(report.sync)"); return }
        #expect(report.alerts == nil)
        #expect(report.historyPrune == nil)
        #expect(report.alertPrune == nil)
        #expect(report.publishedAt == nil)
        #expect(rig.alertStore.saveCalls.isEmpty)
    }

    @Test func secondRunWhileBusyReturnsNil() async throws {
        let rig = Rig([try fixtureOutput()])
        await rig.cli.holdNextCall()
        await rig.coordinator.prepare()

        let first = Task { await rig.coordinator.run() }
        await rig.cli.waitUntilCalled()
        let second = await rig.coordinator.run()
        await rig.cli.release()

        #expect(second == nil)
        #expect(await first.value?.sync == .published)
    }

    @Test func prunesOncePerDay() async throws {
        let rig = Rig([try fixtureOutput(), try fixtureOutput(), try fixtureOutput()])
        await rig.coordinator.prepare()

        let first = try #require(await rig.coordinator.run())
        rig.clock.advance(by: 3600)
        let second = try #require(await rig.coordinator.run())
        rig.clock.advance(by: 24 * 3600)
        let third = try #require(await rig.coordinator.run())

        #expect(first.historyPrune != nil)
        #expect(first.alertPrune != nil)
        #expect(second.historyPrune == nil)
        #expect(second.alertPrune == nil)
        #expect(third.historyPrune != nil)
        #expect(third.alertPrune != nil)
    }

    @Test func runPreparesFirst() async throws {
        let rig = Rig([.stdout(freshSessionJSON())], start: AlertScenario.resetTime.addingTimeInterval(180))
        rig.cloud.seed(CloudRecords.record(try AlertScenario.at85()))

        let report = try #require(await rig.coordinator.run())

        guard case .evaluated(let fired) = report.alerts else { Issue.record("expected evaluated, got \(String(describing: report.alerts))"); return }
        #expect(fired.map(\.key).contains(AlertScenario.resetKey))
    }

    @Test func failedPreparationIsRetriedBeforeNextPublish() async throws {
        let rig = Rig([.stdout(freshSessionJSON())], start: AlertScenario.resetTime.addingTimeInterval(180))
        rig.cloud.seed(CloudRecords.record(try AlertScenario.at85()))
        rig.alertStore.failNextFetch(of: CloudRecords.Snapshot.recordName)
        await rig.coordinator.prepare()

        let report = try #require(await rig.coordinator.run())

        #expect(report.sync == .published)
        guard case .evaluated(let fired) = report.alerts else { Issue.record("expected evaluated, got \(String(describing: report.alerts))"); return }
        #expect(fired.map(\.key).contains(AlertScenario.resetKey))
    }

    @Test func failedPreparationIsRetriedAfterFailedPublish() async throws {
        let rig = Rig(
            [.success(CLIOutput(stdout: Data("[]".utf8), stderr: "boom", exitCode: 1)), .stdout(freshSessionJSON())],
            start: AlertScenario.resetTime.addingTimeInterval(180)
        )
        rig.cloud.seed(CloudRecords.record(try AlertScenario.at85()))
        rig.alertStore.failNextFetch(of: CloudRecords.Snapshot.recordName)

        let first = try #require(await rig.coordinator.run())
        let second = try #require(await rig.coordinator.run())

        guard case .failed = first.sync else { Issue.record("expected failed, got \(first.sync)"); return }
        guard case .evaluated(let fired) = second.alerts else { Issue.record("expected evaluated, got \(String(describing: second.alerts))"); return }
        #expect(fired.map(\.key).contains(AlertScenario.resetKey))
    }

    @Test func failedPreparationStillPublishes() async throws {
        let rig = Rig([try fixtureOutput()])
        rig.alertStore.failNextFetch(of: CloudRecords.Snapshot.recordName)
        await rig.coordinator.prepare()

        let report = try #require(await rig.coordinator.run())

        #expect(report.sync == .published)
        #expect(rig.cloud.records[CloudRecords.Snapshot.recordName] != nil)
    }
}

private func freshSessionJSON() -> Data {
    let resetsAt = AlertScenario.iso(AlertScenario.resetTime.addingTimeInterval(5 * 3600))
    return Data("""
    [{"provider": "claude", "usage": {"primary": {"usedPercent": 2, "resetsAt": "\(resetsAt)", "windowMinutes": 300}}}]
    """.utf8)
}
#endif
