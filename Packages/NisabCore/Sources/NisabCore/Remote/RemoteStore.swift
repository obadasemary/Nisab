import CloudKit
import Foundation

public protocol RemoteStore: Sendable {
    func fetch(recordName: String) async throws -> CKRecord?
    func records(ofType type: String, updatedAfter date: Date) async throws -> [CKRecord]
    func recordNames(ofType type: String, updatedBefore date: Date) async throws -> [String]
    func save(_ record: CKRecord) async throws
    func delete(recordNames: [String]) async throws
}

public enum RemoteStoreError: Error, Equatable {
    case typeMissing
}
