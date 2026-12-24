import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor
@Suite struct HistoryMergeTests {
    private let fixture: HistoryFixture

    init() throws {
        fixture = try HistoryFixture()
    }

    @Test(arguments: [false, true])
    func sameHourKeepsNewestCapture(lateFirst: Bool) async throws {
        let late = CloudRecords.record(HistoryFixture.point("2026-10-28T10:50:00Z", session: 30))
        let early = CloudRecords.record(HistoryFixture.point("2026-10-28T10:05:00Z", session: 25))
        #expect(late.recordID.recordName == early.recordID.recordName)
        fixture.store.historyResponse(provider: "claude", records: lateFirst ? [late, early] : [early, late])
        let repository = fixture.repository()

        await repository.refresh(usages: [try HistoryFixture.claude()])

        let points = try #require(repository.points["claude"])
        #expect(points.map(\.capturedAt) == [HistoryFixture.date("2026-10-28T10:50:00Z")])
        #expect(points.first?.sessionUsed == 30)
    }

    @Test func newerCaptureOfCachedHourReplacesIt() async throws {
        let usage = try HistoryFixture.claude()
        let repository = fixture.repository()
        fixture.store.historyResponse(provider: "claude", records: [CloudRecords.record(HistoryFixture.point("2026-10-28T10:05:00Z", session: 25))])
        await repository.refresh(usages: [usage])
        #expect(repository.points["claude"]?.map(\.capturedAt) == [HistoryFixture.date("2026-10-28T10:05:00Z")])

        fixture.store.historyResponse(provider: "claude", records: [CloudRecords.record(HistoryFixture.point("2026-10-28T10:50:00Z", session: 30))])
        await repository.refresh(usages: [usage], force: true)

        let points = try #require(repository.points["claude"])
        #expect(points.map(\.capturedAt) == [HistoryFixture.date("2026-10-28T10:50:00Z")])
        #expect(points.first?.sessionUsed == 30)
    }
}
