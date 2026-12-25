import CloudKit
import Foundation

public final class CloudKitEraseStore: CloudEraseStore {
    private let database: CKDatabase
    private let zone: CKRecordZone.ID

    /// Every request names the zone's owner, so iCloud refuses it when another account is signed in.
    public init(owner: String, containerIdentifier: String = CloudRecords.container) {
        zone = CKRecordZone.ID(zoneName: CKRecordZone.ID.defaultZoneName, ownerName: owner)
        database = CKContainer(identifier: containerIdentifier).privateCloudDatabase
    }

    /// A new container each time, because one container keeps the first answer.
    public static func currentUser(containerIdentifier: String = CloudRecords.container) async throws -> String {
        try await CKContainer(identifier: containerIdentifier).userRecordID().recordName
    }

    private func bounded<Value: Sendable>(_ work: @Sendable (CKDatabase) async throws -> Value) async throws -> Value {
        let configuration = CKOperation.Configuration()
        configuration.timeoutIntervalForRequest = 60
        configuration.timeoutIntervalForResource = 120
        return try await database.configuredWith(configuration: configuration, body: work)
    }

    public func recordNames(ofType type: String) async throws -> [String] {
        try await bounded { database in
            let query = CKQuery(recordType: type, predicate: NSPredicate(value: true))
            return try await Self.collect {
                let page = try await database.records(matching: query, inZoneWith: zone, desiredKeys: [])
                return (page.matchResults.map(\.0.recordName), page.queryCursor)
            } next: { cursor in
                let page = try await database.records(continuingMatchFrom: cursor, desiredKeys: [])
                return (page.matchResults.map(\.0.recordName), page.queryCursor)
            }
        }
    }

    public func existingRecordNames(among names: [String]) async throws -> Set<String> {
        try await bounded { try await CloudKitAlertStore(database: $0).existingRecordNames(among: names, in: zone) }
    }

    public func delete(_ names: [String]) async throws {
        let ids = names.map { CKRecord.ID(recordName: $0, zoneID: zone) }
        try await bounded { database in
            let (_, results) = try await database.modifyRecords(saving: [], deleting: ids, savePolicy: .allKeys, atomically: false)
            try Self.check(results, for: ids)
        }
    }

    static func collect<Cursor>(
        first: () async throws -> ([String], Cursor?),
        next: (Cursor) async throws -> ([String], Cursor?)
    ) async throws -> [String] {
        var (names, cursor) = try await first()
        while let current = cursor {
            let page = try await next(current)
            names += page.0
            cursor = page.1
        }
        return names
    }

    static func check(_ results: [CKRecord.ID: Result<Void, any Error>], for ids: [CKRecord.ID]) throws {
        for id in ids {
            guard let result = results[id] else { throw AlertStoreError.missingResult(id.recordName) }
            do {
                try result.get()
            } catch let error as CKError where error.code == .unknownItem {
                continue
            }
        }
    }
}
