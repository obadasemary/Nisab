import Foundation
@testable import Nisab

@MainActor
final class FakeRefreshScheduler: RefreshScheduler {
    struct Refused: Error {}

    private(set) var pending: Date?
    private(set) var submissions: [Date] = []
    private(set) var registrations = 0
    var refuses = false
    private var handler: (@MainActor (any RefreshTask) -> Void)?

    func register(_ handler: @escaping @MainActor (any RefreshTask) -> Void) -> Bool {
        registrations += 1
        self.handler = handler
        return true
    }

    func submit(earliest: Date) throws {
        if refuses { throw Refused() }
        submissions.append(earliest)
        pending = earliest
    }

    func cancel() { pending = nil }

    func launch() -> FakeRefreshTask {
        pending = nil
        let task = FakeRefreshTask()
        handler?(task)
        return task
    }
}

@MainActor
final class FakeRefreshTask: RefreshTask {
    var onExpiration: (@MainActor () -> Void)?
    private(set) var results: [Bool] = []

    func complete(success: Bool) { results.append(success) }

    func expire() { onExpiration?() }

    func result() async -> Bool? {
        await eventually { !results.isEmpty }
        return results.first
    }
}

@MainActor
func eventually(within limit: Duration = .seconds(5), _ condition: () -> Bool) async {
    let end = ContinuousClock.now + limit
    while !condition(), ContinuousClock.now < end { await Task.yield() }
}
