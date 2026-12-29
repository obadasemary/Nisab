import Foundation
import NisabCore
import Synchronization
@testable import Nisab

final class FakeActivityClient: ActivityClient {
    struct Refused: Error {}

    private struct State {
        var isAllowed = true
        var refuses = false
        var follows: [RunningFollow] = []
        var started: [RunningFollow] = []
        var updates: [FollowState] = []
        var removed: [String] = []
        var lookups = 0
        var updateGate: Gate?
        var lookupGate: Gate?
    }

    private let state = Mutex(State())

    var isAllowed: Bool { state.withLock(\.isAllowed) }
    var started: [RunningFollow] { state.withLock(\.started) }
    var updates: [FollowState] { state.withLock(\.updates) }
    var removed: [String] { state.withLock(\.removed) }
    var running: [RunningFollow] { state.withLock { $0.follows.filter { !$0.hasEnded } } }
    var lookups: Int { state.withLock(\.lookups) }
    var published: [FollowState] { started.map(\.state) + updates }

    func allow(_ isAllowed: Bool) { state.withLock { $0.isAllowed = isAllowed } }
    func refuse(_ refuses: Bool) { state.withLock { $0.refuses = refuses } }
    func holdNextUpdate(at gate: Gate) { state.withLock { $0.updateGate = gate } }
    func holdNextLookup(at gate: Gate) { state.withLock { $0.lookupGate = gate } }
    func seed(_ follow: RunningFollow) { state.withLock { $0.follows.append(follow) } }
    func dismissAll() { state.withLock { $0.follows = [] } }

    func endAll() {
        state.withLock { state in
            state.follows = state.follows.map {
                RunningFollow(id: $0.id, isSample: $0.isSample, startedAt: $0.startedAt, state: $0.state, hasEnded: true)
            }
        }
    }

    func follows() async -> [RunningFollow] {
        let gate = state.withLock { state in
            defer { state.lookupGate = nil }
            state.lookups += 1
            return state.lookupGate
        }
        await gate?.pass()
        return state.withLock(\.follows)
    }

    func start(_ state: FollowState, isSample: Bool, startedAt: Date) async throws {
        try self.state.withLock {
            if $0.refuses { throw Refused() }
            let follow = RunningFollow(id: "new-\($0.started.count + 1)", isSample: isSample, startedAt: startedAt, state: state, hasEnded: false)
            $0.follows.append(follow)
            $0.started.append(follow)
        }
    }

    func update(_ id: String, to newState: FollowState) async {
        let gate = state.withLock { state in
            defer { state.updateGate = nil }
            return state.updateGate
        }
        await gate?.pass()
        state.withLock { state in
            state.updates.append(newState)
            state.follows = state.follows.map {
                $0.id == id ? RunningFollow(id: id, isSample: $0.isSample, startedAt: $0.startedAt, state: newState, hasEnded: $0.hasEnded) : $0
            }
        }
    }

    func remove(_ id: String) async {
        state.withLock {
            $0.follows.removeAll { $0.id == id }
            $0.removed.append(id)
        }
    }
}
