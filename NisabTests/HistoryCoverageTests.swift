import Foundation
import NisabCore
import SwiftData
import Testing
@testable import Nisab

@MainActor
@Suite struct HistoryCoverageTests {
    private let fixture: HistoryFixture

    init() throws {
        fixture = try HistoryFixture()
    }

    @Test func cumulativeBackwardDriftBeyondToleranceRefetchesWholeWindow() async throws {
        let original = try HistoryFixture.sessionOnly()
        let first = try HistoryFixture.sessionOnly(resetsAt: "2026-10-28T18:30:00Z")
        let second = try HistoryFixture.sessionOnly(resetsAt: "2026-10-28T18:00:00Z")
        let secondStart = HistoryFixture.date("2026-10-28T13:00:00Z")
        #expect(QuotaPace.historyStart(for: second) == secondStart)
        fixture.seed("2026-10-28T15:00:00Z")
        let repository = fixture.repository()
        let lastCached = HistoryFixture.date("2026-10-28T15:00:00Z")

        await repository.refresh(usages: [original])
        await repository.refresh(usages: [first], force: true)
        #expect(fixture.store.historyCalls.last == .init(provider: "claude", newerThan: lastCached.addingTimeInterval(-7200)))
        await repository.refresh(usages: [second], force: true)

        #expect(fixture.store.historyCalls.last == .init(provider: "claude", newerThan: secondStart.addingTimeInterval(-1)))
    }

    @Test func widenedWindowBypassesThrottle() async throws {
        let weekly = try HistoryFixture.claude()
        let session = try HistoryFixture.sessionOnly()
        let weeklyStart = try #require(QuotaPace.historyStart(for: weekly))
        fixture.seed("2026-10-27T12:00:00Z", "2026-10-28T15:00:00Z")
        let repository = fixture.repository()

        await repository.refresh(usages: [weekly])
        fixture.clock.set(fixture.t0.addingTimeInterval(901))
        await repository.refresh(usages: [session])
        #expect(repository.points["claude"]?.count == 1)
        fixture.clock.set(fixture.t0.addingTimeInterval(901 + 600))
        await repository.refresh(usages: [weekly])

        let lastCached = HistoryFixture.date("2026-10-28T15:00:00Z")
        #expect(fixture.store.historyCalls == [
            .init(provider: "claude", newerThan: weeklyStart.addingTimeInterval(-1)),
            .init(provider: "claude", newerThan: lastCached.addingTimeInterval(-7200)),
            .init(provider: "claude", newerThan: weeklyStart.addingTimeInterval(-1)),
        ])
        #expect(repository.points["claude"]?.map(\.capturedAt) == ["2026-10-27T12:00:00Z", "2026-10-28T15:00:00Z"].map(HistoryFixture.date))
    }

    @Test func coveredWindowStaysThrottled() async throws {
        let weekly = try HistoryFixture.claude()
        let session = try HistoryFixture.sessionOnly()
        let repository = fixture.repository()

        await repository.refresh(usages: [weekly])
        await repository.refresh(usages: [session])
        await repository.refresh(usages: [weekly])

        #expect(fixture.store.historyCalls.count == 1)
    }

    @Test func newProviderBypassesThrottle() async throws {
        let repository = fixture.repository()

        await repository.refresh(usages: [try HistoryFixture.claude()])
        await repository.refresh(usages: [try HistoryFixture.claude(), try HistoryFixture.fixtureUsage("codex")])

        #expect(fixture.store.historyCalls.map(\.provider) == ["claude", "claude", "codex"])
    }

    @Test func repeatedSmallBackwardJittersKeepCoveredFrom() async throws {
        let original = try HistoryFixture.sessionOnly()
        let first = try HistoryFixture.sessionOnly(resetsAt: "2026-10-28T19:00:00Z")
        let second = try HistoryFixture.sessionOnly(resetsAt: "2026-10-28T18:50:00Z")
        fixture.seed("2026-10-28T15:00:00Z")
        let repository = fixture.repository()
        let lastCached = HistoryFixture.date("2026-10-28T15:00:00Z")

        await repository.refresh(usages: [original])
        await repository.refresh(usages: [first], force: true)
        await repository.refresh(usages: [second], force: true)

        #expect(fixture.store.historyCalls.last == .init(provider: "claude", newerThan: lastCached.addingTimeInterval(-7200)))
        let row = try #require(try fixture.context.fetch(FetchDescriptor<CachedHistory>()).first)
        #expect(row.coveredFrom == HistoryFixture.date("2026-10-28T14:10:00Z"))
    }
}
