import CloudKit
import Foundation
import NisabCore

actor FakeRemoteStore: RemoteStore {
    private var records: [String: CKRecord] = [:]
    private(set) var saved: [CKRecord] = []
    private(set) var queryCount = 0
    private var saveFailure: (any Error)?
    private var queryFailure: (any Error)?

    func seed(_ record: CKRecord) {
        records[record.recordID.recordName] = record
    }

    func failSaves(with error: (any Error)?) {
        saveFailure = error
    }

    func failQueries(with error: (any Error)?) {
        queryFailure = error
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        records[recordName]
    }

    func records(ofType type: String, updatedAfter date: Date) async throws -> [CKRecord] {
        queryCount += 1
        if let queryFailure { throw queryFailure }
        return records.values.filter { $0.recordType == type && ($0["updatedAt"] as? Date).map { $0 > date } == true }
    }

    func recordNames(ofType type: String, updatedBefore date: Date) async throws -> [String] {
        []
    }

    func save(_ record: CKRecord) async throws {
        if let saveFailure { throw saveFailure }
        saved.append(record)
        records[record.recordID.recordName] = record
    }

    func delete(recordNames: [String]) async throws {
        for name in recordNames { records[name] = nil }
    }
}
