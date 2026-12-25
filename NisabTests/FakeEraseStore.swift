import CloudKit
import NisabCore
import Synchronization

final class FakeEraseStore: CloudEraseStore {
    private struct State {
        var names: Set<String>
        var listCount = 0
        var deleted: [String] = []
        var listFailure: (any Error)?
        var deleteFailure: (any Error)?
        var republishes = false
        var refused: Set<String> = []
        var hidesFromLists = false
        var held = false
        var waiting: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>

    init(_ names: Set<String> = [CloudRecords.Snapshot.recordName, CloudRecords.AlertSettings.recordName]) {
        state = Mutex(State(names: names))
    }

    var names: Set<String> { state.withLock { $0.names } }
    var listCount: Int { state.withLock { $0.listCount } }
    var deleted: [String] { state.withLock { $0.deleted } }
    var isHolding: Bool { state.withLock { !$0.waiting.isEmpty } }

    func failLists(with error: (any Error)?) { state.withLock { $0.listFailure = error } }
    func failDeletes(with error: (any Error)?) { state.withLock { $0.deleteFailure = error } }
    func refuse(_ names: Set<String>) { state.withLock { $0.refused = names } }
    func add(_ name: String) { state.withLock { _ = $0.names.insert(name) } }
    func hideFromLists() { state.withLock { $0.hidesFromLists = true } }
    func keepRepublishing() { state.withLock { $0.republishes = true } }
    func holdDeletes() { state.withLock { $0.held = true } }

    func releaseDeletes() {
        let waiting = state.withLock { s in
            s.held = false
            defer { s.waiting = [] }
            return s.waiting
        }
        waiting.forEach { $0.resume() }
    }

    func recordNames(ofType type: String) async throws -> [String] {
        try state.withLock { s in
            s.listCount += 1
            if let error = s.listFailure { throw error }
            return s.hidesFromLists ? [] : s.names.sorted()
        }
    }

    func existingRecordNames(among names: [String]) async throws -> Set<String> {
        state.withLock { $0.names.intersection(names) }
    }

    func delete(_ names: [String]) async throws {
        await withCheckedContinuation { continuation in
            let held = state.withLock { s in
                if s.held { s.waiting.append(continuation) }
                return s.held
            }
            if !held { continuation.resume() }
        }
        try state.withLock { s in
            if let error = s.deleteFailure { throw error }
            s.deleted += names.filter { !s.refused.contains($0) }
            if !s.republishes { s.names.subtract(Set(names).subtracting(s.refused)) }
            if !s.refused.isDisjoint(with: names) { throw CKError(.serverRejectedRequest) }
        }
    }
}

/// Reaches the records of whoever is signed in, like a private database.
struct SignedInEraseStore: CloudEraseStore {
    let account: FakeAccount
    let stores: [String: FakeEraseStore]

    func recordNames(ofType type: String) async throws -> [String] {
        try await store().recordNames(ofType: type)
    }

    func existingRecordNames(among names: [String]) async throws -> Set<String> {
        try await store().existingRecordNames(among: names)
    }

    func delete(_ names: [String]) async throws {
        try await store().delete(names)
    }

    private func store() throws -> FakeEraseStore {
        guard let store = stores[try account.current()] else { throw CKError(.notAuthenticated) }
        return store
    }
}

final class FakeAccount: Sendable {
    private let name = Mutex<String?>("A")
    private let lookups = Mutex(0)
    private let gate = Mutex<Gate?>(nil)

    var lookupCount: Int { lookups.withLock(\.self) }

    func signIn(_ account: String?) { name.withLock { $0 = account } }

    /// The next lookup reads the account now and gives its answer only when the gate opens.
    func holdNextAnswer(at gate: Gate) { self.gate.withLock { $0 = gate } }

    func answer() async throws -> String {
        let answer = Result { try current() }
        let held = gate.withLock { gate in
            defer { gate = nil }
            return gate
        }
        await held?.pass()
        return try answer.get()
    }

    func current() throws -> String {
        defer { lookups.withLock { $0 += 1 } }
        guard let account = name.withLock(\.self) else { throw CKError(.notAuthenticated) }
        return account
    }
}
