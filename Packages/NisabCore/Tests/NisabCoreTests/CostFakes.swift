#if os(macOS)
import CloudKit
import Foundation
import Synchronization
@testable import NisabCore

actor RoutingCLI: CLIRunning {
    private var queues: [String: [Result<CLIOutput, any Error>]] = [:]
    private var held: Set<String> = []
    private var releaseWaiters: [String: [CheckedContinuation<Void, Never>]] = [:]
    private var released: Set<String> = []
    private var entered: Set<String> = []
    private var enteredWaiters: [String: [CheckedContinuation<Void, Never>]] = [:]
    private var running: [String: Int] = [:]
    private(set) var calls: [String] = []
    private(set) var versionCalls = 0
    private(set) var lastArguments: [String] = []
    private(set) var lastTimeout: TimeInterval = 0
    private(set) var maxConcurrent = 0

    init(usage: [Result<CLIOutput, any Error>] = [], cost: [Result<CLIOutput, any Error>] = []) {
        queues = ["usage": usage, "cost": cost]
    }

    func enqueue(_ command: String, _ result: Result<CLIOutput, any Error>) {
        queues[command, default: []].append(result)
    }

    func holdNext(_ command: String) {
        held.insert(command)
    }

    func waitUntilRunning(_ command: String) async {
        if entered.contains(command) { return }
        await withCheckedContinuation { enteredWaiters[command, default: []].append($0) }
    }

    func release() {
        let waiters = releaseWaiters.values.flatMap { $0 }
        releaseWaiters = [:]
        for waiter in waiters { waiter.resume() }
    }

    func release(_ command: String) {
        let waiters = releaseWaiters[command] ?? []
        releaseWaiters[command] = nil
        if waiters.isEmpty { released.insert(command) }
        for waiter in waiters { waiter.resume() }
    }

    func run(arguments: [String], timeout: TimeInterval) async throws -> CLIOutput {
        let command = arguments.first ?? ""
        if command == "--version" {
            versionCalls += 1
            return CLIOutput(stdout: Data("CodexBar 0.84.0\n".utf8), stderr: "", exitCode: 0)
        }
        calls.append(command)
        lastArguments = arguments
        lastTimeout = timeout
        running[command, default: 0] += 1
        entered.insert(command)
        maxConcurrent = max(maxConcurrent, running.values.reduce(0, +))
        defer { running[command, default: 1] -= 1 }
        let waiters = enteredWaiters[command] ?? []
        enteredWaiters[command] = nil
        for waiter in waiters { waiter.resume() }
        if held.remove(command) != nil, released.remove(command) == nil {
            await withCheckedContinuation { releaseWaiters[command, default: []].append($0) }
        }
        guard !(queues[command] ?? []).isEmpty else { throw FakeStoreError(description: "no queued result for \(command)") }
        return try queues[command]!.removeFirst().get()
    }
}

final class AssetCapturingStore: CloudStore {
    private let state = Mutex<[String: CKRecord]>([:])
    private let captured = Mutex<[String: Data]>([:])
    private let saveCalls = Mutex<Int>(0)
    private let saveFailure = Mutex<(any Error)?>(nil)

    var records: [String: CKRecord] { state.withLock { $0 } }
    var assets: [String: Data] { captured.withLock { $0 } }
    var saveCount: Int { saveCalls.withLock { $0 } }

    func seed(_ record: CKRecord) {
        state.withLock { $0[record.recordID.recordName] = record }
    }

    func failSaves(with error: any Error) {
        saveFailure.withLock { $0 = error }
    }

    func save(_ records: [CKRecord]) async throws {
        saveCalls.withLock { $0 += 1 }
        if let error = saveFailure.withLock({ $0 }) { throw error }
        for record in records {
            for key in record.allKeys() {
                if let asset = record[key] as? CKAsset, let url = asset.fileURL {
                    let data = try Data(contentsOf: url)
                    captured.withLock { $0[record.recordID.recordName] = data }
                }
            }
        }
        state.withLock { stored in
            for record in records { stored[record.recordID.recordName] = record }
        }
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        state.withLock { $0[recordName] }
    }

    func fetchHistory(provider: String, newerThan: Date) async throws -> [CKRecord] { [] }

    func historyRecordNames(olderThan: Date) async throws -> [String] { [] }

    func delete(recordNames: [String]) async throws {
        state.withLock { stored in
            for name in recordNames { stored[name] = nil }
        }
    }
}
#endif
