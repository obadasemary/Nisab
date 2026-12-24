import CloudKit
import Foundation

public protocol CloudStore: Sendable {
    func save(_ records: [CKRecord]) async throws
    func fetch(recordName: String) async throws -> CKRecord?
    func fetchHistory(provider: String, newerThan: Date) async throws -> [CKRecord]
    func historyRecordNames(olderThan: Date) async throws -> [String]
    func delete(recordNames: [String]) async throws
}
