import CloudKit
import Foundation
import NisabCore

actor DemoAlertStore: AlertStore {
    private var records: [String: CKRecord]

    init(data: DemoData) {
        let initial = data.alerts.map(CloudRecords.record) + [CloudRecords.record(data.settings)]
        records = Dictionary(uniqueKeysWithValues: initial.map { ($0.recordID.recordName, $0) })
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        records[recordName]
    }

    func existingRecordNames(among names: [String]) async throws -> Set<String> {
        Set(names.filter { records[$0] != nil })
    }

    func save(_ records: [CKRecord]) async throws {
        for record in records { self.records[record.recordID.recordName] = record }
    }

    func recordNames(ofType type: String, firedBefore date: Date) async throws -> [String] {
        records.values.filter {
            $0.recordType == type && ($0["firedAt"] as? Date).map { $0 < date } == true
        }.map(\.recordID.recordName).sorted()
    }

    func delete(recordNames: [String]) async throws {
        for name in recordNames { records[name] = nil }
    }

    func fetchAlerts(firedAfter date: Date) async throws -> [CKRecord] {
        records.values.filter {
            $0.recordType == CloudRecords.Alert.type && ($0["firedAt"] as? Date).map { $0 > date } == true
        }.sorted {
            let left = $0["firedAt"] as? Date ?? .distantPast
            let right = $1["firedAt"] as? Date ?? .distantPast
            return left == right ? $0.recordID.recordName < $1.recordID.recordName : left > right
        }
    }

    func saveSubscription(_ subscription: CKSubscription) async throws {}

    func hasSubscription(_ id: CKSubscription.ID) async throws -> Bool {
        true
    }
}
