import CloudKit
import Foundation
import NisabCore
import Synchronization

final class FakeCloudStore: CloudStore {
    private let records = Mutex<[String: CKRecord]>([:])
    private let failure = Mutex<(any Error)?>(nil)
    private let recordFailures = Mutex<[String: any Error]>([:])
    private let gate = Mutex<Hold>(Hold())
    private let recordGates = Mutex<[String: Gate]>([:])
    private let historyFailure = Mutex<(any Error)?>(nil)
    private let providerHistoryFailures = Mutex<[String: any Error]>([:])
    private let historyResponses = Mutex<[String: [CKRecord]]>([:])
    private let historyRequests = Mutex<[HistoryRequest]>([])

    struct HistoryRequest: Equatable {
        let provider: String
        let newerThan: Date
    }

    private struct Hold {
        var held = false
        var waiting: [CheckedContinuation<Void, Never>] = []
        var count = 0
    }

    var fetchCount: Int { gate.withLock { $0.count } }

    var isHoldingFetches: Bool { gate.withLock { $0.held } }

    var historyCalls: [HistoryRequest] { historyRequests.withLock { $0 } }

    func holdFetches() {
        gate.withLock { $0.held = true }
    }

    func releaseFetches() {
        let waiting = gate.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.held = false
            defer { state.waiting = [] }
            return state.waiting
        }
        for continuation in waiting { continuation.resume() }
    }

    func holdFetch(recordName: String, at gate: Gate) {
        recordGates.withLock { $0[recordName] = gate }
    }

    func seed(_ record: CKRecord) {
        records.withLock { $0[record.recordID.recordName] = record }
    }

    func failFetches(with error: (any Error)?) {
        failure.withLock { $0 = error }
    }

    func failFetch(recordName: String, with error: any Error) {
        recordFailures.withLock { $0[recordName] = error }
    }

    func failHistory(with error: (any Error)?) {
        historyFailure.withLock { $0 = error }
    }

    func failHistory(provider: String, with error: any Error) {
        providerHistoryFailures.withLock { $0[provider] = error }
    }

    func historyResponse(provider: String, records: [CKRecord]) {
        historyResponses.withLock { $0[provider] = records }
    }

    func save(_ records: [CKRecord]) async throws {
        self.records.withLock { stored in
            for record in records { stored[record.recordID.recordName] = record }
        }
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        gate.withLock { $0.count += 1 }
        await waitWhileHeld()
        await recordGates.withLock { $0[recordName] }?.pass()
        if let error = failure.withLock({ $0 }) { throw error }
        if let error = recordFailures.withLock({ $0[recordName] }) { throw error }
        return records.withLock { $0[recordName] }
    }

    func fetchHistory(provider: String, newerThan: Date) async throws -> [CKRecord] {
        historyRequests.withLock { $0.append(HistoryRequest(provider: provider, newerThan: newerThan)) }
        await waitWhileHeld()
        try Task.checkCancellation()
        if let error = historyFailure.withLock({ $0 }) { throw error }
        if let error = providerHistoryFailures.withLock({ $0[provider] }) { throw error }
        if let response = historyResponses.withLock({ $0[provider] }) { return response }
        return records.withLock { stored in
            stored.values.filter { record in
                guard record.recordType == CloudRecords.History.type, record["provider"] as? String == provider,
                      let capturedAt = record["capturedAt"] as? Date else { return false }
                return capturedAt > newerThan
            }
        }
    }

    func historyRecordNames(olderThan: Date) async throws -> [String] {
        []
    }

    func delete(recordNames: [String]) async throws {
        records.withLock { stored in
            for name in recordNames { stored[name] = nil }
        }
    }

    private func waitWhileHeld() async {
        await withCheckedContinuation { continuation in
            let resumeNow = gate.withLock { state -> Bool in
                if state.held {
                    state.waiting.append(continuation)
                    return false
                }
                return true
            }
            if resumeNow { continuation.resume() }
        }
    }
}
