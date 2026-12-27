import CloudKit
import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

private let t0 = Date(timeIntervalSince1970: 1_798_000_000)

@MainActor
struct RepositoryContainerTests {
    @Test func everyRepositoryKeepsItsContainer() throws {
        try expectContainerIsKept { SnapshotRepository(store: FakeCloudStore(), context: $0) }
        try expectContainerIsKept { CostRepository(store: FakeCloudStore(), context: $0) }
        try expectContainerIsKept { HistoryRepository(store: FakeCloudStore(), context: $0) }
        try expectContainerIsKept { AlertsRepository(store: FakeAlertStore(), context: $0, defaults: nil) }
    }

    @Test func refreshCanEndAfterItsOwnerIsGone() async throws {
        let cloud = FakeCloudStore()
        let snapshot = try UsageSnapshot(generatedAt: t0, cliVersion: "0.14.0", macName: "Studio", usageJSON: Data("[]".utf8))
        cloud.seed(CloudRecords.record(snapshot))
        cloud.holdFetches()
        let refresh = try startRefresh(from: cloud)
        while cloud.fetchCount < 2 { await Task.yield() }
        cloud.releaseFetches()
        #expect(await refresh.value == t0)
    }

    @Test func leavingSampleDataReleasesItsStore() async throws {
        weak var container: ModelContainer?
        weak var repository: SnapshotRepository?
        var session: AppSession? = try AppSession.demo(now: t0)
        container = session?.container
        repository = session?.repository
        await session?.clearCache()
        #expect(container != nil)
        session = nil
        let limit = ContinuousClock.now + .seconds(30)
        while repository != nil || container != nil, ContinuousClock.now < limit {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(repository == nil)
        #expect(container == nil)
    }

    private func startRefresh(from cloud: FakeCloudStore) throws -> Task<Date?, Never> {
        let container = try makeContainer()
        let repository = SnapshotRepository(store: cloud, context: container.mainContext)
        return Task {
            await repository.refresh()
            return repository.snapshot?.generatedAt
        }
    }

    private func expectContainerIsKept(
        sourceLocation: SourceLocation = #_sourceLocation, by makeRepository: (ModelContext) -> AnyObject
    ) throws {
        weak var container: ModelContainer?
        let repository = try {
            let created = try makeContainer()
            container = created
            return makeRepository(created.mainContext)
        }()
        withExtendedLifetime(repository) {
            #expect(container != nil, sourceLocation: sourceLocation)
        }
    }

    private func makeContainer() throws -> ModelContainer {
        let configuration = ModelConfiguration(schema: NisabApp.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: NisabApp.schema, configurations: configuration)
    }
}
