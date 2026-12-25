import CloudKit
import Foundation
@testable import NisabCore

actor FakeRemoteStore: RemoteStore {
    private(set) var records: [String: CKRecord] = [:]
    private(set) var savedTypes: [String] = []
    private(set) var fetchCount = 0
    private var saveFailure: (any Error)?
    private var fetchFailure: (any Error)?
    private var queryFailure: (any Error)?
    private var holdsNextSave = false
    private var heldSave: CheckedContinuation<Void, Never>?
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

    func holdNextSave() {
        holdsNextSave = true
    }

    func waitUntilSaveIsHeld() async {
        if heldSave != nil { return }
        await withCheckedContinuation { holdWaiter = $0 }
    }

    func releaseSave() {
        heldSave?.resume()
        heldSave = nil
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        fetchCount += 1
        if let fetchFailure { throw fetchFailure }
        return records[recordName]
    }

    func records(ofType type: String, updatedAfter date: Date) async throws -> [CKRecord] {
        try matching(type) { $0 > date }
    }

    func recordNames(ofType type: String, updatedBefore date: Date) async throws -> [String] {
        try matching(type) { $0 < date }.map(\.recordID.recordName)
    }

    func save(_ record: CKRecord) async throws {
        if holdsNextSave {
            holdsNextSave = false
            await withCheckedContinuation { continuation in
                heldSave = continuation
                holdWaiter?.resume()
                holdWaiter = nil
            }
        }
        if let saveFailure { throw saveFailure }
        savedTypes.append(record.recordType)
        records[record.recordID.recordName] = record
    }

    func delete(recordNames: [String]) async throws {
        for name in recordNames { records[name] = nil }
    }

    private func matching(_ type: String, _ isIncluded: (Date) -> Bool) throws -> [CKRecord] {
        if let queryFailure { throw queryFailure }
        return records.values.filter { record in
            record.recordType == type && (record["updatedAt"] as? Date).map(isIncluded) == true
        }
    }
}
