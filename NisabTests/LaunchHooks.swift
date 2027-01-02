import Testing
@testable import Nisab

struct LaunchHooksTrait: SuiteTrait, TestTrait, TestScoping {
    private static let turns = Turns()

    let isRecursive = true

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        await Self.turns.take()
        let hooks = await LaunchHooks()
        let result: Result<Void, any Error>
        do { result = .success(try await function()) } catch { result = .failure(error) }
        await hooks.restore()
        await Self.turns.pass()
        try result.get()
    }
}

extension Trait where Self == LaunchHooksTrait {
    static var changesLaunchHooks: Self { LaunchHooksTrait() }
}

@MainActor
private struct LaunchHooks {
    private let stop = StopFollowingIntent.stop
    private let continueFollowing = ContinueFollowingIntent.continueFollowing
    private let onLaunch = AppDelegate.onLaunch

    func restore() {
        StopFollowingIntent.stop = stop
        ContinueFollowingIntent.continueFollowing = continueFollowing
        AppDelegate.onLaunch = onLaunch
    }
}

private actor Turns {
    private var isTaken = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func take() async {
        guard isTaken else { return isTaken = true }
        await withCheckedContinuation { waiting.append($0) }
    }

    func pass() {
        if waiting.isEmpty { isTaken = false } else { waiting.removeFirst().resume() }
    }
}
