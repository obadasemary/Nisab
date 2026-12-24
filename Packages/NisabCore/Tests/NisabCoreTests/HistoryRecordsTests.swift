import CloudKit
import Foundation
import Testing
@testable import NisabCore

@Suite struct HistoryRecordsTests {
    @Test func historyRecordRoundTrips() throws {
        let claude = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))[0]
        let point = HistoryPoint(claude, capturedAt: ISO8601DateFormatter().date(from: "2026-10-28T18:38:00Z")!)
        #expect(try CloudRecords.historyPoint(from: CloudRecords.record(point)) == point)
    }

    @Test func historyRecordWithoutOptionalFieldsReadsAsNil() throws {
        let r = CKRecord(recordType: "SnapshotHistory", recordID: .init(recordName: "history-cursor-2026102818"))
        r["capturedAt"] = Date(timeIntervalSince1970: 1_793_000_000)
        r["provider"] = "cursor"
        let p = try CloudRecords.historyPoint(from: r)
        #expect(p.sessionUsed == nil)
        #expect(p.weeklyUsed == nil)
        #expect(p.extraUsed.isEmpty)
        #expect(p.paceDelta == nil)
    }

    @Test func historyRecordMissingCapturedAtThrows() {
        let r = CKRecord(recordType: "SnapshotHistory", recordID: .init(recordName: "history-claude-x"))
        r["provider"] = "claude"
        #expect(throws: CloudRecordError.missingField("capturedAt")) { try CloudRecords.historyPoint(from: r) }
    }

    @Test func historyRecordMissingProviderThrows() {
        let r = CKRecord(recordType: "SnapshotHistory", recordID: .init(recordName: "history-claude-x"))
        r["capturedAt"] = Date(timeIntervalSince1970: 1_793_000_000)
        #expect(throws: CloudRecordError.missingField("provider")) { try CloudRecords.historyPoint(from: r) }
    }

    @Test func historyPointCodableRoundTrips() throws {
        let p = HistoryPoint(
            provider: "codex",
            capturedAt: Date(timeIntervalSince1970: 1_793_000_000),
            sessionUsed: 5,
            weeklyUsed: 11,
            extraUsed: [2],
            sessionResetsAt: Date(timeIntervalSince1970: 1_793_010_000),
            weeklyResetsAt: nil,
            paceDelta: -3
        )
        let data = try JSONEncoder().encode([p])
        #expect(try JSONDecoder().decode([HistoryPoint].self, from: data) == [p])
    }
}
