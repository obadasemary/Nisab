import CloudKit
import Foundation

public protocol CloudEraseStore: Sendable {
    func recordNames(ofType type: String) async throws -> [String]
    func existingRecordNames(among names: [String]) async throws -> Set<String>
    func delete(_ names: [String]) async throws
}

public enum CloudEraseError: Error, Equatable {
    case recordsLeft
    case accountChanged
}

/// Asks who is signed in before every request, and stops when it is not the owner any more.
public struct AccountBoundEraseStore: CloudEraseStore {
    private let store: any CloudEraseStore
    private let owner: String
    private let account: @Sendable () async throws -> String

    public init(store: any CloudEraseStore, owner: String, account: @escaping @Sendable () async throws -> String) {
        self.store = store
        self.owner = owner
        self.account = account
    }

    public func recordNames(ofType type: String) async throws -> [String] {
        try await checkAccount()
        return try await store.recordNames(ofType: type)
    }

    public func existingRecordNames(among names: [String]) async throws -> Set<String> {
        try await checkAccount()
        let existing = try await store.existingRecordNames(among: names)
        try await checkAccount()
        return existing
    }

    public func delete(_ names: [String]) async throws {
        try await checkAccount()
        try await store.delete(names)
    }

    private func checkAccount() async throws {
        guard try await account() == owner else { throw CloudEraseError.accountChanged }
    }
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
    private static let batchSize = 100
    private static let attempts = 5
    private static let longestWait = 120.0

    private let store: any CloudEraseStore
    private let knownNames: Set<String>

    private let found: @Sendable ([String]) async -> Void
    private let sleep: @Sendable (Duration) async throws -> Void

    /// `found` gets every listed name before it is checked, so that the caller can keep it for a retry.
    public init(
        store: any CloudEraseStore, knownNames: Set<String> = [],
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        found: @escaping @Sendable ([String]) async -> Void = { _ in }
    ) {
        self.found = found
        self.store = store
        self.knownNames = knownNames.union(Self.fixedNames)
        self.sleep = sleep
    }

    /// Queries can lag behind saves and deletions, so every name is confirmed by ID.
    public func recordNames() async throws -> [String] {
        try await existing(andAlso: [])
    }

    private func existing(andAlso others: Set<String>) async throws -> [String] {
        var listed: Set<String> = []
        for type in Self.recordTypes {
            do {
                let names = try await retrying { try await store.recordNames(ofType: type) }
                listed.formUnion(names)
                if !names.isEmpty { await found(names) }
            } catch let error as CKError where error.code == .unknownItem {
                continue
            }
        }
        let candidates = knownNames.union(others).union(listed).sorted()
        return try await retrying { try await store.existingRecordNames(among: candidates) }.sorted()
    }

    /// Returns only after a check finds no record left.
    public func erase(_ names: [String], progress: @Sendable (Double) async -> Void = { _ in }) async throws {
        var remaining = names
        var seen = Set(names)
        var failure: (any Error)?
        var deleted = 0
        for _ in 0..<Self.passes {
            failure = nil
            for batch in CloudKitStore.batches(remaining, size: Self.batchSize) {
                do {
                    try await retrying { try await store.delete(batch) }
                    deleted += batch.count
                    await progress(min(1, Double(deleted) / Double(names.count)))
                } catch {
                    if Self.stopsEverything(error) || (error as? CKError)?.retryAfterSeconds != nil { throw error }
                    failure = error
                }
            }
            remaining = try await existing(andAlso: seen)
            if remaining.isEmpty { return }
            seen.formUnion(remaining)
        }
        throw failure ?? CloudEraseError.recordsLeft
    }

    private func retrying<Value: Sendable>(_ work: () async throws -> Value) async throws -> Value {
        for _ in 1..<Self.attempts {
            do {
                return try await work()
            } catch let error as CKError {
                guard !Self.stopsEverything(error), let wait = error.retryAfterSeconds, wait <= Self.longestWait else { throw error }
                try await sleep(.seconds(wait))
            }
        }
        return try await work()
    }

    private static func stopsEverything(_ error: any Error) -> Bool {
        guard let error = error as? CKError else { return error is CancellationError || error as? CloudEraseError == .accountChanged }
        return [.networkUnavailable, .networkFailure, .notAuthenticated, .operationCancelled].contains(error.code)
    }
}
