#if os(macOS)
import CloudKit
import Foundation
import Synchronization
@testable import NisabCore

actor FakeCLI: CLIRunning {
    private var results: [Result<CLIOutput, any Error>]
    private var holdNext = false
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    private var enteredWaiter: CheckedContinuation<Void, Never>?
    private(set) var callCount = 0
    private var versionResult: Result<CLIOutput, any Error> = .stdout(Data("CodexBar 0.82.0\n".utf8))

    init(_ results: [Result<CLIOutput, any Error>] = []) {
        self.results = results
    }

    func enqueue(_ result: Result<CLIOutput, any Error>) {
        results.append(result)
    }

    func setVersion(_ result: Result<CLIOutput, any Error>) {
        versionResult = result
    }

    func holdNextCall() {
        holdNext = true
    }

    func waitUntilCalled() async {
        if callCount > 0 { return }
        await withCheckedContinuation { enteredWaiter = $0 }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }

    func run(arguments: [String], timeout: TimeInterval) async throws -> CLIOutput {
        if arguments == ["--version"] { return try versionResult.get() }
        callCount += 1
        enteredWaiter?.resume()
        enteredWaiter = nil
        if holdNext {
            holdNext = false
            await withCheckedContinuation { releaseWaiter = $0 }
        }
        return try results.removeFirst().get()
    }
}

extension Result where Success == CLIOutput, Failure == any Error {
    static func stdout(_ data: Data) -> Self {
        .success(CLIOutput(stdout: data))
    }
}

struct FakeStoreError: Error, CustomStringConvertible {
    let description: String
}

final class FakeCloudStore: CloudStore {
    private let state = Mutex<[String: CKRecord]>([:])
    private let deletedNames = Mutex<[String]>([])
    private let saveCalls = Mutex<Int>(0)
    private let historyFetchFailure = Mutex<(any Error)?>(nil)
    private let historyNamesFailure = Mutex<(any Error)?>(nil)
    private let saveFailures = Mutex<[String: any Error]>([:])

    var records: [String: CKRecord] { state.withLock { $0 } }
    var deleted: [String] { deletedNames.withLock { $0 } }
    var saveCount: Int { saveCalls.withLock { $0 } }

    func seed(_ record: CKRecord) {
        state.withLock { $0[record.recordID.recordName] = record }
    }

    func failHistoryFetches(with error: any Error) {
        historyFetchFailure.withLock { $0 = error }
    }

    func failHistoryNames(with error: any Error) {
        historyNamesFailure.withLock { $0 = error }
    }

    func failSaves(ofType recordType: String, with error: any Error) {
        saveFailures.withLock { $0[recordType] = error }
    }

    func allowSaves(ofType recordType: String) {
        saveFailures.withLock { $0[recordType] = nil }
    }

    func save(_ records: [CKRecord]) async throws {
        let failure = saveFailures.withLock { failures in
            records.compactMap { failures[$0.recordType] }.first
        }
        if let failure { throw failure }
        saveCalls.withLock { $0 += 1 }
        state.withLock { stored in
            for record in records { stored[record.recordID.recordName] = record }
        }
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        state.withLock { $0[recordName] }
    }

    func fetchHistory(provider: String, newerThan: Date) async throws -> [CKRecord] {
        if let error = historyFetchFailure.withLock({ $0 }) { throw error }
        return state.withLock { stored in
            stored.values.filter {
                $0.recordType == CloudRecords.History.type
                    && $0["provider"] as? String == provider
                    && (($0["capturedAt"] as? Date) ?? .distantPast) > newerThan
            }
        }
    }

    func historyRecordNames(olderThan: Date) async throws -> [String] {
        if let error = historyNamesFailure.withLock({ $0 }) { throw error }
        return state.withLock { stored in
            stored.values.filter {
                $0.recordType == CloudRecords.History.type
                    && (($0["capturedAt"] as? Date) ?? .distantFuture) < olderThan
            }
            .map(\.recordID.recordName)
        }
    }

    func delete(recordNames: [String]) async throws {
        deletedNames.withLock { $0.append(contentsOf: recordNames) }
        state.withLock { stored in
            for name in recordNames { stored[name] = nil }
        }
    }
}

struct FakeStorageError: Error {}

final class FakeCompatibilityStorage: CompatibilityStorage {
    struct SampleCall: Equatable {
        let name: String
        let json: Data
        let notes: String
    }

    private let stored = Mutex<WatcherState?>(nil)
    private let samples = Mutex<[SampleCall]>([])
    private let cutoffs = Mutex<[Date]>([])
    private let failAll = Mutex(false)

    var state: WatcherState? { stored.withLock { $0 } }
    var sampleCalls: [SampleCall] { samples.withLock { $0 } }
    var pruneCutoffs: [Date] { cutoffs.withLock { $0 } }

    func failEverything() {
        failAll.withLock { $0 = true }
    }

    func loadState() throws -> WatcherState? {
        try checkFailure()
        return stored.withLock { $0 }
    }

    func saveState(_ state: WatcherState) throws {
        try checkFailure()
        stored.withLock { $0 = state }
    }

    func writeSampleIfAbsent(name: String, json: Data, notes: String) throws {
        try checkFailure()
        samples.withLock { $0.append(SampleCall(name: name, json: json, notes: notes)) }
    }

    func pruneSamples(olderThan cutoff: Date) throws {
        try checkFailure()
        cutoffs.withLock { $0.append(cutoff) }
    }

    private func checkFailure() throws {
        if failAll.withLock({ $0 }) { throw FakeStorageError() }
    }
}

final class TestClock: Sendable {
    private let current: Mutex<Date>

    init(_ start: Date) {
        current = Mutex(start)
    }

    var now: Date { current.withLock { $0 } }

    func advance(by interval: TimeInterval) {
        current.withLock { $0 = $0.addingTimeInterval(interval) }
    }
}
#endif
