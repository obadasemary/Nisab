import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct SnapshotReportTests {
    private let container: ModelContainer
    private let newer = FollowRig.start

    private var context: ModelContext { container.mainContext }

    init() throws {
        let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        container = try ModelContainer(for: NisabApp.schema, configurations: configuration)
    }

    private func snapshot(at date: Date) throws -> UsageSnapshot {
        try FollowRig.snapshot(["claude": 20], at: date, resetsAt: date + 7_200)
    }

    @Test func theFetchedSnapshotIsReportedBeforeASlowHeartbeat() async throws {
        let store = FakeCloudStore()
        store.seed(CloudRecords.record(try snapshot(at: newer)))
        let gate = Gate()
        store.holdFetch(recordName: CloudRecords.Heartbeat.recordName, at: gate)
        let repository = SnapshotRepository(store: store, context: context)
        let reported = Gate()
        var dates: [Date?] = []
        repository.onFetched = { _, snapshot in
            dates.append(snapshot?.generatedAt)
            await reported.pass()
        }

        let refresh = Task { await repository.refresh() }
        await reported.waitUntilReached()

        #expect(dates == [newer])
        #expect(repository.snapshot == nil)
        #expect(repository.lastFetchAt == nil)
        await gate.open()
        await reported.open()
        #expect(await refresh.value == .answered)
        #expect(repository.snapshot?.generatedAt == newer)
        #expect(dates == [newer])
    }

    @Test func aFailedHeartbeatStillReportsTheSnapshotAndFailsTheRefresh() async throws {
        let store = FakeCloudStore()
        store.seed(CloudRecords.record(try snapshot(at: newer)))
        store.failFetch(recordName: CloudRecords.Heartbeat.recordName, with: CKError(.networkUnavailable))
        let repository = SnapshotRepository(store: store, context: context)
        var outcomes: [SnapshotRepository.FetchOutcome] = []
        repository.onFetched = { outcome, _ in outcomes.append(outcome) }

        #expect(await repository.refresh() == .failed)

        #expect(outcomes == [.readings])
        #expect(repository.snapshot == nil)
    }
}
