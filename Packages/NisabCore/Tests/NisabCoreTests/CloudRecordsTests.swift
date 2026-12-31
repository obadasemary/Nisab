import CloudKit
import Foundation
import Testing
@testable import NisabCore

@Test func snapshotRoundTripsThroughCKRecord() throws {
    let s = try UsageSnapshot(generatedAt: Date(timeIntervalSince1970: 1_000), cliVersion: "0.82.0", macName: "mbp", usageJSON: Fixture.data("usage-2026-10-28.json"))
    let r = CloudRecords.record(s)
    #expect(r.recordID.recordName == "snapshot-latest")
    #expect(r["schemaVersion"] as? Int == 1)
    #expect(try CloudRecords.snapshot(from: r) == s)
}

@Test func newerSchemaVersionIsRejected() throws {
    let r = CKRecord(recordType: "Snapshot", recordID: .init(recordName: "snapshot-latest"))
    r["schemaVersion"] = 2; r["generatedAt"] = Date(); r["cliVersion"] = "x"; r["macName"] = "m"; r["usageJSON"] = "[]"
    #expect(throws: CloudRecordError.schemaVersion(2)) { try CloudRecords.snapshot(from: r) }
    #expect(CloudRecordError.schemaVersion(2).localizedDescription == "Update Nisab on this device to read data from this Mac.")
}

@Test func snapshotMissingFieldIsReported() throws {
    let r = CKRecord(recordType: "Snapshot", recordID: .init(recordName: "snapshot-latest"))
    r["schemaVersion"] = 1; r["generatedAt"] = Date(); r["cliVersion"] = "x"; r["macName"] = "m"
    #expect(throws: CloudRecordError.missingField("usageJSON")) { try CloudRecords.snapshot(from: r) }
}

@Test func heartbeatRoundTrips() throws {
    let withoutError = Heartbeat(lastSeenAt: Date(timeIntervalSince1970: 2_000), macName: "mbp", helperVersion: "1.0.0", lastError: nil)
    let r1 = CloudRecords.record(withoutError)
    #expect(r1.recordType == "Heartbeat")
    #expect(r1.recordID.recordName == "heartbeat")
    #expect(r1["lastError"] == nil)
    #expect(try CloudRecords.heartbeat(from: r1) == withoutError)

    let withError = Heartbeat(lastSeenAt: Date(timeIntervalSince1970: 3_000), macName: "mbp", helperVersion: "1.0.0", lastError: "codexbar exited with status 1")
    let r2 = CloudRecords.record(withError)
    #expect(r2["lastError"] as? String == "codexbar exited with status 1")
    #expect(try CloudRecords.heartbeat(from: r2) == withError)
}

@Test func heartbeatCompatibilityRoundTrips() throws {
    let h = Heartbeat(
        lastSeenAt: Date(timeIntervalSince1970: 2_000),
        macName: "mbp",
        helperVersion: "1.0.0",
        lastError: nil,
        cliVersion: "0.83.0",
        previousCliVersion: "0.82.0",
        cliUpdatedAt: Date(timeIntervalSince1970: 1_500),
        compatibility: .degraded,
        compatibilityIssues: ["claude: usage windows missing"]
    )
    let r = CloudRecords.record(h)
    #expect(r["cliVersion"] as? String == "0.83.0")
    #expect(r["previousCliVersion"] as? String == "0.82.0")
    #expect(r["cliUpdatedAt"] as? Date == Date(timeIntervalSince1970: 1_500))
    #expect(r["compatibility"] as? String == "degraded")
    #expect(r["compatibilityIssues"] as? [String] == ["claude: usage windows missing"])
    #expect(try CloudRecords.heartbeat(from: r) == h)

    let empty = CloudRecords.record(Heartbeat(lastSeenAt: Date(timeIntervalSince1970: 2_000), macName: "mbp", helperVersion: "1.0.0", lastError: nil))
    #expect(empty["compatibilityIssues"] == nil)
    #expect(empty["compatibility"] == nil)
}

@Test func heartbeatWithoutCompatibilityFieldsReads() throws {
    let r = CKRecord(recordType: "Heartbeat", recordID: .init(recordName: "heartbeat"))
    r["lastSeenAt"] = Date(timeIntervalSince1970: 2_000); r["macName"] = "mbp"; r["helperVersion"] = "1.0.0"
    let h = try CloudRecords.heartbeat(from: r)
    #expect(h.cliVersion == nil)
    #expect(h.previousCliVersion == nil)
    #expect(h.cliUpdatedAt == nil)
    #expect(h.compatibility == nil)
    #expect(h.compatibilityIssues.isEmpty)
}

@Test func unknownCompatibilityValueReadsAsNil() throws {
    let r = CKRecord(recordType: "Heartbeat", recordID: .init(recordName: "heartbeat"))
    r["lastSeenAt"] = Date(timeIntervalSince1970: 2_000); r["macName"] = "mbp"; r["helperVersion"] = "1.0.0"
    r["compatibility"] = "future-verdict"
    #expect(try CloudRecords.heartbeat(from: r).compatibility == nil)
}

@Test func heartbeatMissingFieldIsReported() throws {
    let r = CKRecord(recordType: "Heartbeat", recordID: .init(recordName: "heartbeat"))
    r["lastSeenAt"] = Date(); r["macName"] = "m"
    #expect(throws: CloudRecordError.missingField("helperVersion")) { try CloudRecords.heartbeat(from: r) }
}

@Test func historyPointFromClaude() throws {
    let claude = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))[0]
    let p = HistoryPoint(claude, capturedAt: ISO8601DateFormatter().date(from: "2026-10-28T18:38:00Z")!)
    #expect(p.recordName == "history-claude-2026102818")
    #expect(p.sessionUsed == 36); #expect(p.weeklyUsed == 32); #expect(p.extraUsed == [15]); #expect(p.paceDelta == 13)
    #expect(p.sessionResetsAt == claude.primary?.resetsAt)
    #expect(p.weeklyResetsAt == claude.secondary?.resetsAt)
}

@Test func historyRecordWritesAllFields() throws {
    let claude = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))[0]
    let capturedAt = ISO8601DateFormatter().date(from: "2026-10-28T18:38:00Z")!
    let r = CloudRecords.record(HistoryPoint(claude, capturedAt: capturedAt))
    #expect(r.recordType == "SnapshotHistory")
    #expect(r.recordID.recordName == "history-claude-2026102818")
    #expect(r["capturedAt"] as? Date == capturedAt)
    #expect(r["provider"] as? String == "claude")
    #expect(r["sessionUsed"] as? Double == 36)
    #expect(r["weeklyUsed"] as? Double == 32)
    #expect(r["extraUsed"] as? [Double] == [15])
    #expect(r["paceDelta"] as? Int == 13)
}

@Test func historyRecordOmitsEmptyExtraList() throws {
    let codex = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))[1]
    let r = CloudRecords.record(HistoryPoint(codex, capturedAt: Date()))
    #expect(r["extraUsed"] == nil)
}

@Test func deleteBatchesAreAtMostFourHundred() {
    let names = (0 ..< 901).map { "history-claude-\($0)" }
    let batches = CloudKitStore.batches(names, size: CloudKitStore.deleteBatchSize)
    #expect(CloudKitStore.deleteBatchSize == 400)
    #expect(batches.map(\.count) == [400, 400, 101])
    #expect(batches.flatMap(\.self) == names)
    #expect(CloudKitStore.batches([String](), size: 400).isEmpty)
    #expect(CloudKitStore.batches(Array(names.prefix(400)), size: 400).map(\.count) == [400])
}

@Test(arguments: [
    (CKAccountStatus.noAccount, true), (.restricted, true), (.available, false), (.temporarilyUnavailable, false), (.couldNotDetermine, false),
])
func onlyAMissingAccountMeansSignedOut(_ status: CKAccountStatus, _ isSignedOut: Bool) {
    #expect(CloudKitStore.meansSignedOut(status) == isSignedOut)
}
