import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct FollowSystemEndTests {
    nonisolated private static let hour: TimeInterval = 3_600

    private let rig: ReturnRig

    private var client: FakeActivityClient { rig.rig.client }
    private var follow: FollowController { rig.rig.follow }

    init() async throws {
        rig = try ReturnRig()
        try await rig.follow("claude", "codex")
        await watches("new-1")
    }

    private func settles(_ isDone: () -> Bool) async {
        for _ in 0..<100 where !isDone() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    private func watches(_ id: String, count: Int = 1) async {
        await settles { client.watched.count { $0 == id } >= count }
        #expect(client.watched.count { $0 == id } == count)
    }

    private func end(_ end: FollowEnd) {
        switch end {
        case .ended: client.endAll()
        case .dismissed: client.swipeAll()
        case .notListed: client.dismissAll()
        }
    }

    @Test(arguments: [FollowEnd.ended, .dismissed, .notListed])
    func anEndedActivityStopsSayingFollowing(_ end: FollowEnd) async {
        var told: [Bool] = []
        follow.onFollowing = { told.append($0) }
        rig.rig.advance(44)

        self.end(end)
        await settles { told == [false] }

        #expect(follow.status == .stoppedBySystem)
        #expect(told == [false])
        #expect(client.started.count == 1)
        #expect(rig.rig.defaults.object(forKey: FollowStorage.choiceKey) != nil)
    }

    @Test func theWorkAfterAnEndIsNotCancelled() async {
        var isCancelled: Bool?
        follow.onFollowing = { _ in isCancelled = Task.isCancelled }
        client.endAll()
        await settles { isCancelled != nil }
        #expect(isCancelled == false)
    }

    @Test func anEndedActivityIsNotStartedAgainByItself() async throws {
        client.endAll()
        await settles { follow.status != .following }
        #expect(follow.status == .stoppedBySystem)
        await rig.mode.appBecameActive()
        try await rig.read(["claude": .init(used: 91), "codex": .init()])
        #expect(follow.status == .stoppedBySystem)
        #expect(client.started.count == 1)
    }

    @Test func startingAgainAfterAnEndIsWatchedToo() async {
        client.endAll()
        await settles { follow.status != .following }
        #expect(await rig.rig.start("claude") == .started)
        #expect(follow.status == .following)
        await watches("new-2")

        client.endAll()
        await settles { follow.status != .following }
        #expect(follow.status == .stoppedBySystem)
    }

    @Test(arguments: [FollowEnd.ended, .dismissed])
    func anActivityThatEndsWhileItStartsIsNotFollowed(_ end: FollowEnd) async {
        await follow.stop()
        client.endNextStart(end)
        #expect(await rig.rig.start("claude") == .started)
        #expect(follow.status == .stoppedBySystem)
        #expect(client.started.count == 2)
    }

    @Test func anActivityFoundAtLaunchIsWatched() async {
        rig.relaunch()
        await rig.mode.resumeFollowing()
        #expect(follow.status == .following)
        await watches("new-1", count: 2)

        client.endAll()
        await settles { follow.status != .following }

        #expect(follow.status == .stoppedBySystem)
    }

    @Test func anActivityIsWatchedOnce() async throws {
        try await rig.read(["claude": .init(used: 91), "codex": .init()])
        await rig.mode.appBecameActive()
        await watches("new-1")
    }

    @Test func aRenewedActivityIsWatchedInsteadOfTheOldOne() async {
        rig.rig.advance(2 * Self.hour)
        await rig.mode.appBecameActive()
        await watches("new-2")
        client.tellWatchers(.dismissed, of: "new-1")
        await settles { follow.status != .following }
        #expect(follow.status == .following)

        client.endAll()
        await settles { follow.status != .following }
        #expect(follow.status == .stoppedBySystem)
        #expect(client.started.count == 2)
    }

    @Test(arguments: [false, true])
    func aTimeLimitStillStartsAgainWhenOpened(_ isInBackground: Bool) async {
        rig.rig.advance(9 * Self.hour)
        rig.rig.place.isInBackground = isInBackground
        client.endAll()
        await settles { follow.status != .following }
        #expect(follow.status == .stoppedBySystem)
        #expect(client.started.count == 1)
        #expect(client.removed == (isInBackground ? ["new-1"] : []))

        rig.rig.place.isInBackground = false
        await rig.mode.appBecameActive()

        #expect(client.running.map(\.id) == ["new-2"])
        #expect(follow.status == .following)
    }

    @Test(arguments: [300, 9 * hour])
    func aSwipeIsNeverStartedAgain(_ age: TimeInterval) async {
        rig.rig.advance(age)
        client.swipeAll()
        await settles { follow.status != .following }
        #expect(follow.status == .stoppedBySystem)
        await rig.mode.appBecameActive()
        #expect(client.started.count == 1)
        #expect(follow.status == .stoppedBySystem)
    }

    @Test func turningLiveActivitiesOffIsNamed() async {
        client.allow(false)
        client.dismissAll()
        await settles { follow.status != .following }
        #expect(follow.status == .notAllowed)
    }

    @Test(arguments: [false, true])
    func stoppingNeverLooksLikeAnEnd(_ usesTheLockScreen: Bool) async {
        if usesTheLockScreen { await rig.mode.stopFollowing(isSample: false) } else { await follow.stop() }
        await settles { follow.status != .off }
        #expect(follow.status == .off)
    }

    @Test func anotherAccountNeverLooksLikeAnEnd() async {
        rig.rig.account.signIn("B")
        await follow.checkAccount()
        await settles { follow.status != .off }
        #expect(follow.status == .off)
    }

    @Test func theSampleNoticesItsOwnEndOnly() async {
        rig.mode.start()
        #expect(await rig.mode.startFollowing(FollowChoice(["codex"])) == .started)
        await watches("new-2")
        client.tellWatchers(.dismissed, of: "new-1")
        client.endAll()
        await settles { rig.mode.sampleFollow.status != .following }
        #expect(rig.mode.sampleFollow.status == .stoppedBySystem)
    }

    @Test func theLineHasTheStateAndTheAgeOnly() {
        let line = FollowListing.line(.dismissed, age: 44.6, canRenew: false)
        #expect(line == "Live Activity is gone: dismissed, age 44 s, can renew: false")
        #expect(FollowListing.line(.notListed, age: 28_800, canRenew: true) == "Live Activity is gone: not listed, age 28800 s, can renew: true")
    }
}
