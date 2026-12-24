import CloudKit
import Foundation
import NisabCore

actor DemoCloudStore: CloudStore {
    private var records: [String: CKRecord]
    private var costs: [String: CostHistory]
    private let assetDirectory: URL

    init(data: DemoData) {
        let initial = [CloudRecords.record(data.snapshot), CloudRecords.record(data.heartbeat)] + data.history.map(CloudRecords.record)
        records = Dictionary(initial.map { ($0.recordID.recordName, $0) }, uniquingKeysWith: { _, last in last })
        costs = Dictionary(uniqueKeysWithValues: data.costs.map { (CloudRecords.CostHistory.recordName(provider: $0.provider), $0) })
        assetDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("nisab-demo-\(UUID().uuidString)", isDirectory: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: assetDirectory)
    }

    func save(_ records: [CKRecord]) async throws {
        for record in records {
            let name = record.recordID.recordName
            if record.recordType == CloudRecords.CostHistory.type {
                costs[name] = try CloudRecords.costHistory(from: record)
                self.records[name] = nil
            } else {
                self.records[name] = record
            }
        }
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        guard let cost = costs[recordName] else { return records[recordName] }
        if let record = records[recordName], let url = (record["costJSON"] as? CKAsset)?.fileURL,
           FileManager.default.fileExists(atPath: url.path) {
            return record
        }
        let url = try CloudRecords.writeCostAsset(cost, in: assetDirectory)
        let record = CloudRecords.record(cost, assetURL: url)
        records[recordName] = record
        return record
    }

    func fetchHistory(provider: String, newerThan: Date) async throws -> [CKRecord] {
        records.values.filter {
            $0.recordType == CloudRecords.History.type && $0["provider"] as? String == provider
                && ($0["capturedAt"] as? Date).map { $0 > newerThan } == true
        }.sorted { ($0["capturedAt"] as? Date ?? .distantPast) < ($1["capturedAt"] as? Date ?? .distantPast) }
    }

    func historyRecordNames(olderThan: Date) async throws -> [String] {
        records.values.filter {
            $0.recordType == CloudRecords.History.type && ($0["capturedAt"] as? Date).map { $0 < olderThan } == true
        }.map(\.recordID.recordName).sorted()
    }

    func delete(recordNames: [String]) async throws {
        for name in recordNames {
            records[name] = nil
            costs[name] = nil
        }
    }
}
