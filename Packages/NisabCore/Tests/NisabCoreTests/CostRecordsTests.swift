import CloudKit
import Foundation
import Testing
@testable import NisabCore

@Suite struct CostRecordsTests {
    private let capturedAt = Date(timeIntervalSince1970: 1_794_855_600)
    private let utc = TimeZone(identifier: "UTC")!

    private func directory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("cost-records-\(UUID().uuidString)")
    }

    private func claudeHistory() throws -> NisabCore.CostHistory {
        let costs = try CodexBarCostDecoder.decode(Fixture.data("cost-synthetic-365.json"))
        let claude = try #require(costs.first { $0.provider == "claude" })
        return NisabCore.CostHistory(cost: claude, capturedAt: capturedAt, timeZone: utc)
    }

    @Test func costRecordRoundTrips() throws {
        let history = try claudeHistory()
        let url = try CloudRecords.writeCostAsset(history, in: directory())
        let record = CloudRecords.record(history, assetURL: url)
        #expect(record.recordType == "CostHistory")
        #expect(record.recordID.recordName == "cost-claude")
        #expect(record["provider"] as? String == "claude")
        #expect(record["updatedAt"] as? Date == capturedAt)
        #expect(record["days"] as? Int == 365)
        #expect(record["schemaVersion"] as? Int == NisabCore.CostHistory.currentSchemaVersion)
        #expect(record["costJSON"] is CKAsset)
        #expect(try CloudRecords.costHistory(from: record) == history)
    }

    @Test func assetFileNameCarriesProviderAndExtension() throws {
        let url = try CloudRecords.writeCostAsset(claudeHistory(), in: directory())
        #expect(url.lastPathComponent.hasPrefix("cost-claude-"))
        #expect(url.lastPathComponent.hasSuffix(".json.gz"))
    }

    @Test func historyCodableRoundTripsAndFallsBackToUTC() throws {
        let history = try claudeHistory()
        #expect(try NisabCore.CostHistory.decode(history.encoded()) == history)
        let odd = NisabCore.CostHistory(cost: history.cost, capturedAt: capturedAt, timeZone: utc)
        let json = String(bytes: try odd.encoded(), encoding: .utf8)!
            .replacingOccurrences(of: "\"UTC\"", with: "\"Not/AZone\"")
        let decoded = try NisabCore.CostHistory.decode(Data(json.utf8))
        #expect(decoded.calendar == CostCalendar(timeZone: utc))
    }

    @Test func anchorDayUsesCostUpdatedAtThenCapturedAt() throws {
        let history = try claudeHistory()
        #expect(history.anchorDay == history.calendar.dayKey(for: try #require(history.cost.updatedAt)))
        let bare = NisabCore.CostHistory(cost: ProviderCost(provider: "x"), capturedAt: capturedAt, timeZone: utc)
        #expect(bare.anchorDay == bare.calendar.dayKey(for: capturedAt))
    }

    @Test func newerSchemaVersionIsRejected() {
        let record = CKRecord(recordType: "CostHistory", recordID: .init(recordName: "cost-claude"))
        record["schemaVersion"] = 2
        #expect(throws: CloudRecordError.schemaVersion(2)) { try CloudRecords.costHistory(from: record) }
    }

    @Test func missingAssetIsRejected() {
        let record = CKRecord(recordType: "CostHistory", recordID: .init(recordName: "cost-claude"))
        record["schemaVersion"] = 1
        #expect(throws: CloudRecordError.missingField("costJSON")) { try CloudRecords.costHistory(from: record) }
    }

    @Test func unreadableAssetIsRejected() throws {
        let dir = directory()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("plain.json.gz")
        try Data("plain".utf8).write(to: url)
        let record = CKRecord(recordType: "CostHistory", recordID: .init(recordName: "cost-claude"))
        record["schemaVersion"] = 1
        record["costJSON"] = CKAsset(fileURL: url)
        #expect(throws: CostRecordError.unreadableAsset) { try CloudRecords.costHistory(from: record) }
        #expect(CostRecordError.unreadableAsset.localizedDescription == "The cost data from the Mac could not be read.")
    }

    @Test func newerPayloadSchemaIsUnreadable() throws {
        let history = try claudeHistory()
        let json = String(bytes: try history.encoded(), encoding: .utf8)!
            .replacingOccurrences(of: "\"schemaVersion\":1", with: "\"schemaVersion\":2")
        let dir = directory()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("future.json.gz")
        try Gzip.compress(Data(json.utf8)).write(to: url)
        let record = CloudRecords.record(history, assetURL: url)
        #expect(throws: CostRecordError.unreadableAsset) { try CloudRecords.costHistory(from: record) }
    }
}
