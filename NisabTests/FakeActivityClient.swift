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
        var startGate: Gate?
        var endsNextStart: FollowEnd?
        var watchers: [String: AsyncStream<FollowEnd>.Continuation] = [:]
        var watched: [String] = []
        var returns: [ReturnActivity] = []
        var scheduled: [ReturnActivity] = []
        var endedReturns: [PlannedReturn] = []
        var refusedReturns: Set<String> = []
        var returnLimit = Int.max
        var scheduleGate: Gate?
        var returnThemes: [String?] = []
    }

    private let state = Mutex(State())

    var isAllowed: Bool { state.withLock(\.isAllowed) }
    var started: [RunningFollow] { state.withLock(\.started) }
    var updates: [FollowState] { state.withLock(\.updates) }
    var removed: [String] { state.withLock(\.removed) }
    var running: [RunningFollow] { state.withLock { $0.follows.filter { !$0.hasEnded } } }
    var lookups: Int { state.withLock(\.lookups) }
    var published: [FollowState] { started.map(\.state) + updates }

    var returns: [ReturnActivity] { state.withLock { $0.returns.sorted { $0.item.provider < $1.item.provider } } }
    var scheduled: [ReturnActivity] { state.withLock(\.scheduled) }
    var endedReturns: [PlannedReturn] { state.withLock(\.endedReturns) }

    var returnThemes: [String?] { state.withLock(\.returnThemes) }

    func refuseReturns(_ providers: String...) { state.withLock { $0.refusedReturns = Set(providers) } }
    func limitReturns(to limit: Int) { state.withLock { $0.returnLimit = limit } }
    func holdNextSchedule(at gate: Gate) { state.withLock { $0.scheduleGate = gate } }
    func seed(_ item: ReturnActivity) { state.withLock { $0.returns.append(item) } }
    func dismissReturns() { state.withLock { $0.returns = [] } }

    func allow(_ isAllowed: Bool) { state.withLock { $0.isAllowed = isAllowed } }
    func refuse(_ refuses: Bool) { state.withLock { $0.refuses = refuses } }
    func holdNextUpdate(at gate: Gate) { state.withLock { $0.updateGate = gate } }
    func holdNextStart(at gate: Gate) { state.withLock { $0.startGate = gate } }
    func holdNextLookup(at gate: Gate) { state.withLock { $0.lookupGate = gate } }
    func seed(_ follow: RunningFollow) { state.withLock { $0.follows.append(follow) } }
    func endNextStart(_ end: FollowEnd) { state.withLock { $0.endsNextStart = end } }
    var watched: [String] { state.withLock(\.watched) }

    func dismissAll() {
        state.withLock { $0.follows = [] }
        tellWatchers(.dismissed)
    }

    func swipeAll() {
        state.withLock { state in
            state.follows = state.follows.map {
                RunningFollow(id: $0.id, isSample: $0.isSample, startedAt: $0.startedAt, state: $0.state, hasEnded: true, isDismissed: true)
            }
        }
        tellWatchers(.dismissed)
    }

    func endAll() {
        state.withLock { state in
            state.follows = state.follows.map {
                RunningFollow(id: $0.id, isSample: $0.isSample, startedAt: $0.startedAt, state: $0.state, hasEnded: true)
            }
        }
        tellWatchers(.ended)
    }

    func tellWatchers(_ end: FollowEnd, of id: String? = nil) {
        let watchers = state.withLock { state in state.watchers.filter { id == nil || $0.key == id }.map(\.value) }
        for watcher in watchers { watcher.yield(end) }
    }

    func end(of id: String) async -> FollowEnd? {
        let (ends, continuation) = AsyncStream.makeStream(of: FollowEnd.self)
        let isListed = state.withLock { state in
            state.watchers[id] = continuation
            state.watched.append(id)
            return state.follows.contains { $0.id == id && !$0.hasEnded }
        }
        guard isListed else { return .notListed }
        for await end in ends { return end }
        return nil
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
        let gate = self.state.withLock { state in
            defer { state.startGate = nil }
            return state.startGate
        }
        await gate?.pass()
        try self.state.withLock {
            if $0.refuses { throw Refused() }
            let end = $0.endsNextStart
            $0.endsNextStart = nil
            let follow = RunningFollow(
                id: "new-\($0.started.count + 1)", isSample: isSample, startedAt: startedAt, state: state, hasEnded: end != nil, isDismissed: end == .dismissed
            )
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
        tellWatchers(.dismissed, of: id)
    }

    func scheduledReturns() async -> [ReturnActivity] { state.withLock(\.returns) }

    func scheduleReturn(_ item: PlannedReturn, relevance: Double, hasSound: Bool) async throws -> ReturnActivity {
        let gate = state.withLock { state in
            defer { state.scheduleGate = nil }
            return state.scheduleGate
        }
        await gate?.pass()
        return try state.withLock {
            guard $0.isAllowed, !$0.refusedReturns.contains(item.provider) else { throw Refused() }
            guard $0.returns.count < $0.returnLimit else { throw ActivityLimitReached() }
            let activity = ReturnActivity(id: "return-\($0.scheduled.count + 1)", item: item, relevance: relevance, hasSound: hasSound)
            $0.returns.append(activity)
            $0.scheduled.append(activity)
            return activity
        }
    }

    func showReturns(theme: String?) async { state.withLock { $0.returnThemes.append(theme) } }

    func endReturn(_ id: String) async {
        state.withLock { state in
            state.endedReturns += state.returns.filter { $0.id == id }.map(\.item)
            state.returns.removeAll { $0.id == id }
        }
    }
}
