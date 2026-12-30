import CloudKit
import Foundation

public final class CloudKitStore: CloudStore {
    public static let deleteBatchSize = 400

    private let database: CKDatabase

    public init(containerIdentifier: String = CloudRecords.container) {
        database = CKContainer(identifier: containerIdentifier).privateCloudDatabase
    }

    public static func isSignedOut(containerIdentifier: String = CloudRecords.container) async -> Bool {
        guard let status = try? await CKContainer(identifier: containerIdentifier).accountStatus() else { return false }
        return meansSignedOut(status)
    }

    static func meansSignedOut(_ status: CKAccountStatus) -> Bool {
        status == .noAccount || status == .restricted
    }

    public func save(_ records: [CKRecord]) async throws {
        let (saveResults, _) = try await database.modifyRecords(saving: records, deleting: [], savePolicy: .allKeys)
        for result in saveResults.values {
            _ = try result.get()
        }
    }

    public func fetch(recordName: String) async throws -> CKRecord? {
        do {
            return try await database.record(for: CKRecord.ID(recordName: recordName))
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    public func fetchHistory(provider: String, newerThan: Date) async throws -> [CKRecord] {
        let predicate = NSPredicate(format: "provider == %@ AND capturedAt > %@", provider, newerThan as NSDate)
        return try await query(predicate, desiredKeys: nil).map(\.1)
    }

    public func historyRecordNames(olderThan: Date) async throws -> [String] {
        let predicate = NSPredicate(format: "capturedAt < %@", olderThan as NSDate)
        return try await query(predicate, desiredKeys: []).map { $0.0.recordName }
    }

    public func delete(recordNames: [String]) async throws {
        for batch in Self.batches(recordNames, size: Self.deleteBatchSize) {
            let (_, deleteResults) = try await database.modifyRecords(
                saving: [],
                deleting: batch.map { CKRecord.ID(recordName: $0) },
                savePolicy: .allKeys
            )
            for result in deleteResults.values {
                try result.get()
            }
        }
    }

    static func batches<Element>(_ items: [Element], size: Int) -> [[Element]] {
        stride(from: 0, to: items.count, by: size).map { Array(items[$0 ..< min($0 + size, items.count)]) }
    }

    private func query(_ predicate: NSPredicate, desiredKeys: [CKRecord.FieldKey]?) async throws -> [(CKRecord.ID, CKRecord)] {
        let query = CKQuery(recordType: CloudRecords.History.type, predicate: predicate)
        var collected: [(CKRecord.ID, CKRecord)] = []
        var page = try await database.records(matching: query, desiredKeys: desiredKeys)
        while true {
            for (id, result) in page.matchResults {
                collected.append((id, try result.get()))
            }
            guard let cursor = page.queryCursor else { break }
            page = try await database.records(continuingMatchFrom: cursor, desiredKeys: desiredKeys)
        }
        return collected
    }
}
