import CloudKit
import Foundation

public protocol CloudEraseStore: Sendable {
    func recordNames(ofType type: String) async throws -> [String]
    func existingRecordNames(among names: [String]) async throws -> Set<String>
    func delete(_ names: [String]) async throws
}

public enum CloudEraseError: Error, Equatable {
    case recordsLeft
}

public struct CloudEraser: Sendable {
    static let recordTypes = [
        CloudRecords.Snapshot.type, CloudRecords.Heartbeat.type, CloudRecords.History.type, CloudRecords.CostHistory.type,
        CloudRecords.Alert.type, CloudRecords.AlertState.type, CloudRecords.AlertSettings.type,
        CloudRecords.RemoteRequest.type, CloudRecords.RemoteMac.type, CloudRecords.RemoteDevice.type,
    ]
    private static let fixedNames: Set = [
        CloudRecords.Snapshot.recordName, CloudRecords.Heartbeat.recordName,
        CloudRecords.AlertSettings.recordName, CloudRecords.RemoteRequest.syncRecordName,
    ]
    private static let passes = 3

    private let store: any CloudEraseStore

    public init(store: any CloudEraseStore) {
        self.store = store
    }

    /// Queries can lag behind saves and deletions, so every name is confirmed by ID.
    public func recordNames() async throws -> [String] {
        var names = Self.fixedNames
        for type in Self.recordTypes {
            do {
                names.formUnion(try await store.recordNames(ofType: type))
            } catch let error as CKError where error.code == .unknownItem {
                continue
            }
        }
        return try await store.existingRecordNames(among: names.sorted()).sorted()
    }

    /// Returns only after a check finds no record left.
    public func erase(_ names: [String]) async throws {
        var remaining = names
        var failure: (any Error)?
        for _ in 0..<Self.passes {
            failure = nil
            for batch in CloudKitStore.batches(remaining, size: CloudKitStore.deleteBatchSize) {
                do {
                    try await store.delete(batch)
                } catch {
                    if Self.stopsEverything(error) { throw error }
                    failure = error
                }
            }
            remaining = try await recordNames()
            if remaining.isEmpty { return }
        }
        throw failure ?? CloudEraseError.recordsLeft
    }

    private static func stopsEverything(_ error: any Error) -> Bool {
        guard let error = error as? CKError else { return error is CancellationError }
        return [.networkUnavailable, .networkFailure, .notAuthenticated, .operationCancelled].contains(error.code)
    }
}
