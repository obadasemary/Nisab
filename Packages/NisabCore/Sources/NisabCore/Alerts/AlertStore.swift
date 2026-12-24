import CloudKit
import Foundation

public protocol AlertStore: Sendable {
    func fetch(recordName: String) async throws -> CKRecord?
    func existingRecordNames(among names: [String]) async throws -> Set<String>
    func save(_ records: [CKRecord]) async throws
    func recordNames(ofType type: String, firedBefore date: Date) async throws -> [String]
    func delete(recordNames: [String]) async throws
    func fetchAlerts(firedAfter date: Date) async throws -> [CKRecord]
    func saveSubscription(_ subscription: CKSubscription) async throws
    func hasSubscription(_ id: CKSubscription.ID) async throws -> Bool
}

public enum AlertStoreError: Error, Equatable, CustomStringConvertible {
    case missingResult(String)

    public var description: String {
        switch self {
        case .missingResult(let name): "CloudKit returned no result for \(name)"
        }
    }
}
