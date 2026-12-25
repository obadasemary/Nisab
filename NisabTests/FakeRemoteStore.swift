import CloudKit
import Foundation
import NisabCore

actor FakeRemoteStore: RemoteStore {
    private var records: [String: CKRecord] = [:]
    private(set) var saved: [CKRecord] = []
    private(set) var queryCount = 0
    private(set) var endedStalls = 0
    private var saveFailure: (any Error)?
    private var queryFailure: (any Error)?
    private var stalls = false
    private var holdsSaves = false
    private var heldSaves: [CheckedContinuation<Void, Never>] = []

    var isHolding: Bool { !heldSaves.isEmpty }

    func holdSaves() {
        holdsSaves = true
    }

    func releaseSaves() {
        holdsSaves = false
        heldSaves.forEach { $0.resume() }
        heldSaves = []
    }

    func seed(_ record: CKRecord) {
        records[record.recordID.recordName] = record
    }

    func failSaves(with error: (any Error)?) {
        saveFailure = error
    }

    func failQueries(with error: (any Error)?) {
        queryFailure = error
    }

    func stall() {
        stalls = true
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        records[recordName]
    }

    func records(ofType type: String, updatedAfter date: Date) async throws -> [CKRecord] {
        queryCount += 1
        if stalls {
            await Self.neverAnswer()
            endedStalls += 1
        }
        if let queryFailure { throw queryFailure }
        return records.values.filter { $0.recordType == type && ($0["updatedAt"] as? Date).map { $0 > date } == true }
    }

    func recordNames(ofType type: String, updatedBefore date: Date) async throws -> [String] {
        []
    }

    func save(_ record: CKRecord) async throws {
        if holdsSaves { await withCheckedContinuation { heldSaves.append($0) } }
        if let saveFailure { throw saveFailure }
        saved.append(record)
        records[record.recordID.recordName] = record
    }

    func delete(recordNames: [String]) async throws {
        for name in recordNames { records[name] = nil }
    }

    private static func neverAnswer() async {
        await Task.detached { try? await Task.sleep(for: .longerThanTheSuite) }.value
    }
}
