import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor
@Suite struct HistoryRefreshTests {
    private let fixture: HistoryFixture

    init() throws {
        fixture = try HistoryFixture()
    }

    @Test func replacementRefreshOutlivesCancelledCaller() async throws {
        let session = try HistoryFixture.sessionOnly()
        let weekly = try HistoryFixture.claude()
        let sessionStart = try #require(QuotaPace.historyStart(for: session))
        let weeklyStart = try #require(QuotaPace.historyStart(for: weekly))
        fixture.seed("2026-10-27T12:00:00Z", "2026-10-28T15:00:00Z")
        fixture.store.holdFetches()
        let repository = fixture.repository()

        let first = Task { await repository.refresh(usages: [session], force: true) }
        while fixture.store.historyCalls.isEmpty { await Task.yield() }
        first.cancel()
        await repository.refresh(usages: [weekly])
        fixture.store.releaseFetches()
        await first.value

        #expect(fixture.store.historyCalls == [
            .init(provider: "claude", newerThan: sessionStart.addingTimeInterval(-1)),
            .init(provider: "claude", newerThan: weeklyStart.addingTimeInterval(-1)),
        ])
        #expect(repository.points["claude"]?.map(\.capturedAt) == ["2026-10-27T12:00:00Z", "2026-10-28T15:00:00Z"].map(HistoryFixture.date))
        #expect(repository.lastFetchAt == fixture.t0)
    }

    @Test func laterNonForcedRequestKeepsQueuedForce() async throws {
        let usage = try HistoryFixture.claude()
        fixture.store.holdFetches()
        let repository = fixture.repository()

        let first = Task { await repository.refresh(usages: [usage], force: true) }
        while fixture.store.historyCalls.isEmpty { await Task.yield() }
        await repository.refresh(usages: [usage], force: true)
        await repository.refresh(usages: [usage])
        fixture.store.releaseFetches()
        await first.value

        #expect(fixture.store.historyCalls.count == 2)
    }

    @Test func nonForcedRefreshQueuedBehindClearRuns() async throws {
        let usage = try HistoryFixture.claude()
        fixture.seed("2026-10-28T15:00:00Z")
        fixture.store.holdFetches()
        let repository = fixture.repository()

        let first = Task { await repository.refresh(usages: [usage], force: true) }
        while fixture.store.historyCalls.isEmpty { await Task.yield() }
        repository.clearCache()
        await repository.refresh(usages: [usage])
        fixture.store.releaseFetches()
        await first.value

        #expect(fixture.store.historyCalls.count == 2)
        #expect(repository.points["claude"]?.count == 1)
        #expect(try fixture.rowCount() == 1)
        #expect(repository.lastFetchAt == fixture.t0)
    }

    @Test func failedRefreshRetriesSameUsagesWithoutThrottle() async throws {
        let usage = try HistoryFixture.claude()
        fixture.seed("2026-10-28T15:00:00Z")
        fixture.store.failHistory(with: CKError(.networkUnavailable))
        let repository = fixture.repository()

        await repository.refresh(usages: [usage])
        #expect(repository.lastFetchAt == nil)
        #expect(repository.points["claude"] == nil)

        fixture.store.failHistory(with: nil)
        await repository.refresh(usages: [usage])

        #expect(fixture.store.historyCalls.count == 2)
        #expect(repository.points["claude"]?.count == 1)
        #expect(repository.lastFetchAt == fixture.t0)
    }
}
