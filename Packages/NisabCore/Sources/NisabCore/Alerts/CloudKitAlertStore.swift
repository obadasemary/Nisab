import CloudKit
import Foundation
import os

public final class CloudKitAlertStore: AlertStore {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.NisabCore", category: "alerts")

    private let database: CKDatabase

    public init(containerIdentifier: String = CloudRecords.container) {
        database = CKContainer(identifier: containerIdentifier).privateCloudDatabase
    }

    init(database: CKDatabase) {
        self.database = database
    }

    public func fetch(recordName: String) async throws -> CKRecord? {
        do {
            return try await database.record(for: CKRecord.ID(recordName: recordName))
        } catch let error as CKError where error.code == .unknownItem {
            return nil
        }
    }

    public func existingRecordNames(among names: [String]) async throws -> Set<String> {
        try await existingRecordNames(among: names, in: .default)
    }

    func existingRecordNames(among names: [String], in zone: CKRecordZone.ID) async throws -> Set<String> {
        var seen: Set<String> = []
        let unique = names.filter { seen.insert($0).inserted }
        var found: Set<String> = []
        for batch in CloudKitStore.batches(unique, size: CloudKitStore.deleteBatchSize) {
            let ids = batch.map { CKRecord.ID(recordName: $0, zoneID: zone) }
            let results = try await database.records(for: ids, desiredKeys: [])
            for id in ids {
                guard let result = results[id] else { throw AlertStoreError.missingResult(id.recordName) }
                switch result {
                case .success:
                    found.insert(id.recordName)
                case .failure(let error as CKError) where error.code == .unknownItem:
                    continue
                case .failure(let error):
                    throw error
                }
            }
        }
        return found
    }

    public func save(_ records: [CKRecord]) async throws {
        for batch in CloudKitStore.batches(records, size: CloudKitStore.deleteBatchSize) {
            let (saveResults, _) = try await database.modifyRecords(saving: batch, deleting: [], savePolicy: .allKeys)
            for record in batch {
                guard let result = saveResults[record.recordID] else { throw AlertStoreError.missingResult(record.recordID.recordName) }
                _ = try result.get()
            }
        }
    }

    public func recordNames(ofType type: String, firedBefore date: Date) async throws -> [String] {
        let predicate = NSPredicate(format: "firedAt < %@", date as NSDate)
        return try await query(type, predicate, sortedBy: [], desiredKeys: []).map(\.recordID.recordName)
    }

    public func delete(recordNames: [String]) async throws {
        for batch in CloudKitStore.batches(recordNames, size: CloudKitStore.deleteBatchSize) {
            let ids = batch.map { CKRecord.ID(recordName: $0) }
            let (_, deleteResults) = try await database.modifyRecords(saving: [], deleting: ids, savePolicy: .allKeys)
            for id in ids {
                guard let result = deleteResults[id] else { throw AlertStoreError.missingResult(id.recordName) }
                switch result {
                case .success:
                    continue
                case .failure(let error as CKError) where error.code == .unknownItem:
                    continue
                case .failure(let error):
                    throw error
                }
            }
        }
    }

    public func fetchAlerts(firedAfter date: Date) async throws -> [CKRecord] {
        let predicate = NSPredicate(format: "firedAt > %@", date as NSDate)
        let newestFirst = [NSSortDescriptor(key: "firedAt", ascending: false)]
        return try await query(CloudRecords.Alert.type, predicate, sortedBy: newestFirst, desiredKeys: nil, skippingFailedRecords: true)
    }

    public func saveSubscription(_ subscription: CKSubscription) async throws {
        let (saveResults, _) = try await database.modifySubscriptions(saving: [subscription], deleting: [])
        guard let result = saveResults[subscription.subscriptionID] else {
            throw AlertStoreError.missingResult(subscription.subscriptionID)
        }
        _ = try result.get()
    }

    public func hasSubscription(_ id: CKSubscription.ID) async throws -> Bool {
        do {
            _ = try await database.subscription(for: id)
            return true
        } catch let error as CKError where error.code == .unknownItem {
            return false
        }
    }

    private func query(
        _ type: String,
        _ predicate: NSPredicate,
        sortedBy sortDescriptors: [NSSortDescriptor],
        desiredKeys: [CKRecord.FieldKey]?,
        skippingFailedRecords: Bool = false
    ) async throws -> [CKRecord] {
        let query = CKQuery(recordType: type, predicate: predicate)
        query.sortDescriptors = sortDescriptors
        var collected: [CKRecord] = []
        var page = try await database.records(matching: query, desiredKeys: desiredKeys)
        while true {
            for (id, result) in page.matchResults {
                switch result {
                case .success(let record):
                    collected.append(record)
                case .failure(let error) where skippingFailedRecords:
                    Self.logger.error("Skipped \(id.recordName, privacy: .public): \(ErrorText.sanitize(String(describing: error)), privacy: .public)")
                case .failure(let error):
                    throw error
                }
            }
            guard let cursor = page.queryCursor else { break }
            page = try await database.records(continuingMatchFrom: cursor, desiredKeys: desiredKeys)
        }
        return collected
    }
}
