import CloudKit
import Foundation
import Synchronization
@testable import NisabCore

actor FakeRemoteStore: RemoteStore {
    enum Call { case fetch, save }

    private(set) var records: [String: CKRecord] = [:]
    private(set) var savedTypes: [String] = []
    private(set) var fetchCount = 0
    private var saveFailure: (any Error)?
    private var fetchFailure: (any Error)?
    private var queryFailure: (any Error)?
    private var callToHold: Call?
    private var heldCall: CheckedContinuation<Void, Never>?
    private var holdWaiter: CheckedContinuation<Void, Never>?

    func seed(_ record: CKRecord) {
        records[record.recordID.recordName] = record
    }

    func failSaves(with error: (any Error)?) {
        saveFailure = error
    }

    func failFetches(with error: (any Error)?) {
        fetchFailure = error
    }

    func failQueries(with error: (any Error)?) {
        queryFailure = error
    }

    func holdNext(_ call: Call) {
        callToHold = call
    }

    func waitUntilHeld() async {
        if heldCall != nil { return }
        await withCheckedContinuation { holdWaiter = $0 }
    }

    func release() {
        heldCall?.resume()
        heldCall = nil
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        fetchCount += 1
        let record = records[recordName]
        await holdIfAsked(.fetch)
        if let fetchFailure { throw fetchFailure }
        return record
    }

    func records(ofType type: String, updatedAfter date: Date) async throws -> [CKRecord] {
        try matching(type) { $0 > date }
    }

    func recordNames(ofType type: String, updatedBefore date: Date) async throws -> [String] {
        try matching(type) { $0 < date }.map(\.recordID.recordName)
    }

    func save(_ record: CKRecord) async throws {
        await holdIfAsked(.save)
        if let saveFailure { throw saveFailure }
        savedTypes.append(record.recordType)
        records[record.recordID.recordName] = record
    }

    func delete(recordNames: [String]) async throws {
        for name in recordNames { records[name] = nil }
    }

    private func holdIfAsked(_ call: Call) async {
        guard callToHold == call else { return }
        callToHold = nil
        await withCheckedContinuation { continuation in
            heldCall = continuation
            holdWaiter?.resume()
            holdWaiter = nil
        }
    }

    private func matching(_ type: String, _ isIncluded: (Date) -> Bool) throws -> [CKRecord] {
        if let queryFailure { throw queryFailure }
        return records.values.filter { record in
            record.recordType == type && (record["updatedAt"] as? Date).map(isIncluded) == true
        }
    }
}

#if os(macOS)
final class FakeHandledStorage: HandledRequestStorage {
    private let id = Mutex<String?>(nil)

    func load() -> String? { id.withLock { $0 } }

    func save(_ newID: String) { id.withLock { $0 = newID } }
}
#endif
