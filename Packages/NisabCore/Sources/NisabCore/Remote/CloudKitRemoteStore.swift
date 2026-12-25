import CloudKit
import Foundation

public final class CloudKitRemoteStore: RemoteStore {
    private let database: CKDatabase

    public init(containerIdentifier: String = CloudRecords.container) {
        database = CKContainer(identifier: containerIdentifier).privateCloudDatabase
    }

    public func fetch(recordName: String) async throws -> CKRecord? {
        do {
            return try await database.record(for: CKRecord.ID(recordName: recordName))
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    public func records(ofType type: String, updatedAfter date: Date) async throws -> [CKRecord] {
        try await query(type, NSPredicate(format: "updatedAt > %@", date as NSDate), desiredKeys: nil)
    }

    public func recordNames(ofType type: String, updatedBefore date: Date) async throws -> [String] {
        try await query(type, NSPredicate(format: "updatedAt < %@", date as NSDate), desiredKeys: []).map(\.recordID.recordName)
    }

    public func save(_ record: CKRecord) async throws {
        let (saveResults, _) = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        guard let result = saveResults[record.recordID] else { throw AlertStoreError.missingResult(record.recordID.recordName) }
        _ = try result.get()
    }

    public func delete(recordNames: [String]) async throws {
        for batch in CloudKitStore.batches(recordNames, size: CloudKitStore.deleteBatchSize) {
            let ids = batch.map { CKRecord.ID(recordName: $0) }
            let (_, deleteResults) = try await database.modifyRecords(saving: [], deleting: ids, savePolicy: .allKeys)
            for id in ids {
                guard let result = deleteResults[id] else { throw AlertStoreError.missingResult(id.recordName) }
                do {
                    try result.get()
                } catch let error as CKError where error.code == .unknownItem {
                    continue
                }
            }
        }
    }

    static func queryError(_ error: any Error) -> any Error {
        guard let error = error as? CKError, error.code == .unknownItem else { return error }
        return RemoteStoreError.typeMissing
    }

    private func query(_ type: String, _ predicate: NSPredicate, desiredKeys: [CKRecord.FieldKey]?) async throws -> [CKRecord] {
        do {
            var collected: [CKRecord] = []
            var page = try await database.records(matching: CKQuery(recordType: type, predicate: predicate), desiredKeys: desiredKeys)
            while true {
                collected += try page.matchResults.map { try $0.1.get() }
                guard let cursor = page.queryCursor else { return collected }
                page = try await database.records(continuingMatchFrom: cursor, desiredKeys: desiredKeys)
            }
        } catch {
            throw Self.queryError(error)
        }
    }
}
