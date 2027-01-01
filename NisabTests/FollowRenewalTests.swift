import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct FollowRenewalTests {
    nonisolated private static let hour: TimeInterval = 3_600

    private let rig: ReturnRig

    private var client: FakeActivityClient { rig.rig.client }
    private var follow: FollowController { rig.rig.follow }

    init() async throws {
        rig = try ReturnRig()
        try await rig.follow("claude", "codex")
    }

    private func open() async { await rig.mode.appBecameActive() }

    private func expectNotRenewed() {
        #expect(client.started.count == 1)
        #expect(client.running.isEmpty)
        #expect(follow.status != .following)
    }

    @Test func openingAfterAnHourStartsAFreshCard() async throws {
        rig.rig.advance(Self.hour)

        await open()

        #expect(client.started.count == 2)
        #expect(client.running.map(\.id) == ["new-2"])
        #expect(client.running.first?.startedAt == rig.rig.now)
        #expect(client.running.first?.state.providers == ["claude", "codex"])
        #expect(client.removed == ["new-1"])
        #expect(follow.status == .following)
        #expect(follow.choice.providers == ["claude", "codex"])
    }

    @Test func openingAgainWithinAnHourKeepsTheCard() async {
        rig.rig.advance(Self.hour - 1)
        await open()
        await open()
        #expect(client.started.count == 1)
        #expect(client.removed.isEmpty)
    }

    @Test func openingTwiceAtOnceRenewsOnce() async {
        rig.rig.advance(2 * Self.hour)
        async let first: Void = open()
        async let second: Void = rig.mode.renewFollowing()
        _ = await (first, second)
        #expect(client.started.count == 2)
        #expect(client.running.count == 1)
        #expect(follow.status == .following)
    }

    @Test(arguments: [false, true])
    func openingAfterTheTimeLimitStartsAgain(_ relaunches: Bool) async {
        rig.rig.advance(9 * Self.hour)
        client.endAll()
        if relaunches {
            rig.relaunch()
            await rig.mode.resumeFollowing()
            #expect(client.removed.isEmpty)
        }

        await open()

        #expect(client.started.count == 2)
        #expect(client.running.count == 1)
        #expect(client.removed == ["new-1"])
        #expect(follow.status == .following)
        #expect(follow.choice.providers == ["claude", "codex"])
    }

    @Test func theCardThatTimedOutStaysUntilTheNewOneIsThere() async {
        rig.rig.advance(9 * Self.hour)
        client.endAll()
        let gate = Gate()
        client.holdNextStart(at: gate)
        let opening = Task { await open() }
        await gate.waitUntilReached()
        #expect(client.removed.isEmpty)
        await gate.open()
        await opening.value
        #expect(client.removed == ["new-1"])
    }

    @Test(arguments: [2 * hour, 9 * hour])
    func aRefusedRenewalKeepsTheOldCardAndTriesAgain(_ age: TimeInterval) async {
        let hasEnded = age > FollowListing.lifetime
        rig.rig.advance(age)
        if hasEnded { client.endAll() }
        client.refuse(true)
        let returns = client.returns

        await open()

        #expect(client.started.count == 1)
        #expect(client.removed.isEmpty)
        #expect(follow.status == (hasEnded ? .stoppedBySystem : .following))
        if !hasEnded { #expect(client.returns == returns) }

        follow.dismissStopped()
        client.refuse(false)
        await open()
        #expect(client.running.map(\.id) == ["new-2"])
        #expect(client.removed == ["new-1"])
        #expect(follow.status == .following)
    }

    @Test func aTimeLimitSeenInTheBackgroundStartsAgainWhenOpened() async {
        rig.rig.advance(9 * Self.hour)
        client.endAll()
        rig.rig.place.isInBackground = true
        #expect(await !follow.isRunning())
        #expect(client.removed == ["new-1"])
        #expect(client.started.count == 1)
        #expect(follow.status == .stoppedBySystem)
        rig.rig.advance(20 * Self.hour)
        rig.rig.place.isInBackground = false
        rig.relaunch()

        await open()

        #expect(client.running.map(\.id) == ["new-2"])
        #expect(client.running.first?.state.providers == ["claude", "codex"])
        #expect(follow.status == .following)
    }

    @Test func aBackgroundWakeNeverRenews() async {
        rig.rig.advance(2 * Self.hour)
        rig.rig.place.isInBackground = true
        await rig.mode.resumeFollowing()
        await rig.delegate.onAlertReceived?()
        await rig.mode.renewFollowing()
        #expect(client.started.count == 1)
        #expect(client.running.count == 1)
    }

    enum Stop: CaseIterable { case app, lockScreen, notConnected }

    @Test(arguments: Stop.allCases, [2 * hour, 9 * hour])
    func neverAfterStop(_ stop: Stop, _ age: TimeInterval) async throws {
        rig.rig.advance(age)
        if age > FollowListing.lifetime {
            client.endAll()
            rig.rig.place.isInBackground = true
            _ = await follow.isRunning()
            rig.rig.place.isInBackground = false
        }
        switch stop {
        case .app: await follow.stop()
        case .lockScreen: await rig.mode.stopFollowing(isSample: false)
        case .notConnected:
            client.dismissAll()
            StopFollowingIntent.clearChoice(isSample: false, in: rig.rig.defaults)
            rig.relaunch()
        }
        await open()
        expectNotRenewed()
    }

    @Test(arguments: [2, 9, 13].map { $0 * hour }, [false, true])
    func neverAfterASwipe(_ age: TimeInterval, _ isStillListed: Bool) async {
        rig.rig.advance(age)
        if isStillListed { client.swipeAll() } else { client.dismissAll() }
        await open()
        expectNotRenewed()
        #expect(follow.status == .stoppedBySystem)
        rig.rig.advance(12 * Self.hour)
        await open()
        expectNotRenewed()
    }

    @Test func neverWhenItEndedBeforeTheTimeLimit() async {
        rig.rig.advance(7 * Self.hour)
        client.endAll()
        await open()
        expectNotRenewed()
    }

    @Test(arguments: [2 * hour, 9 * hour])
    func neverWhileLiveActivitiesAreOff(_ age: TimeInterval) async {
        rig.rig.advance(age)
        client.endAll()
        client.allow(false)
        await open()
        expectNotRenewed()
        #expect(follow.status == .notAllowed)
    }

    @Test(arguments: [2 * hour, 9 * hour])
    func neverForAnotherAccount(_ age: TimeInterval) async {
        rig.rig.advance(age)
        if age > FollowListing.lifetime { client.endAll() }
        rig.rig.account.signIn("B")
        await open()
        expectNotRenewed()
        #expect(follow.status == .off)
        #expect(rig.rig.defaults.object(forKey: FollowStorage.choiceKey) == nil)
        #expect(rig.rig.defaults.object(forKey: "follow.timedOut") == nil)
    }

    @Test func anUnknownAccountKeepsTheOldCard() async {
        rig.rig.advance(2 * Self.hour)
        rig.rig.account.signIn(nil)
        await open()
        #expect(client.started.count == 1)
        #expect(client.running.count == 1)
        rig.rig.account.signIn("A")
        await open()
        #expect(client.running.map(\.id) == ["new-2"])
    }

    @Test func stopDuringTheRenewalLeavesNoCard() async {
        rig.rig.advance(2 * Self.hour)
        let gate = Gate()
        client.holdNextStart(at: gate)
        let opening = Task { await open() }
        await gate.waitUntilReached()
        let stop = Task { await follow.stop() }
        while follow.status != .off { await Task.yield() }
        await gate.open()
        await opening.value
        await stop.value
        #expect(client.running.isEmpty)
        #expect(follow.status == .off)
        #expect(rig.rig.defaults.object(forKey: FollowStorage.choiceKey) == nil)
        await open()
        #expect(client.running.isEmpty)
    }

    @Test func theFreshCardShowsTheNewestSavedReading() async throws {
        client.dismissAll()
        try await rig.follow("claude")
        rig.rig.advance(9 * Self.hour)
        client.endAll()
        rig.rig.cloud.failFetches(with: CKError(.networkUnavailable))

        await open()

        let state = try #require(client.started.last?.state)
        #expect(state.rows.map(\.observedAt) == [ReturnRig.start])
        #expect(state.phase(of: state.rows[0], isStale: false) == .resetPassed)
        #expect(state.preparedAt == rig.rig.now)
    }
}

extension FollowRenewalTests {
    @Test func returnsAreNeitherLostNorRepeated() async {
        rig.rig.advance(Self.hour)
        let returns = client.returns
        let added = rig.center.added.count
        #expect(returns.count == 2)

        await open()

        #expect(client.started.count == 2)
        #expect(client.returns == returns)
        #expect(client.scheduled.count == 2)
        #expect(client.endedReturns.isEmpty)
        #expect(rig.center.added.count == added)
        #expect(rig.center.pending == [ReturnRig.item("claude"), ReturnRig.item("codex")])
        #expect(rig.sounds() == 1)
    }

    @Test func returnsOutliveTheTimeLimit() async throws {
        try await rig.read(["claude": .init(resetsIn: 10 * Self.hour), "codex": .init(resetsIn: 10 * Self.hour)])
        rig.rig.advance(9 * Self.hour)
        client.endAll()
        await open()
        #expect(client.running.count == 1)
        #expect(rig.center.pending.count == 2)
        #expect(client.returns.count == 2)
        #expect(rig.sounds() == 1)
    }

    @Test func aRenewedCardKeepsUpdating() async throws {
        rig.rig.advance(2 * Self.hour)
        await open()
        try await rig.read(["claude": .init(used: 91), "codex": .init()])
        #expect(client.running.map(\.id) == ["new-2"])
        #expect(client.running.first?.state.used["claude"] == 91)
    }

    @Test(arguments: [2 * hour, 9 * hour])
    func theSampleIsNotRenewed(_ age: TimeInterval) async {
        await follow.stop()
        rig.mode.start()
        #expect(await rig.mode.startFollowing(FollowChoice(["codex"])) == .started)
        let started = client.started.count
        rig.rig.advance(age)
        let hasEnded = age > FollowListing.lifetime
        if hasEnded { client.endAll() }
        await open()
        #expect(client.started.count == started)
        #expect(rig.mode.sampleFollow.status == (hasEnded ? .stoppedBySystem : .following))
    }

    @Test func openingDuringTheSampleRenewsOnlyTheRealCard() async {
        rig.mode.start()
        #expect(await rig.mode.startFollowing(FollowChoice(["codex"])) == .started)
        rig.rig.advance(2 * Self.hour)
        await open()
        #expect(client.running.filter(\.isSample).map(\.id) == ["new-2"])
        #expect(client.running.filter { !$0.isSample }.map(\.id) == ["new-3"])
    }
}

extension FollowRenewalTests {
    private static let look = FollowLook(shows: .week, compact: .rings, besideOne: .nothing, layout: .columns)

    @Test(arguments: [2 * hour, 9 * hour], [false, true])
    func aRenewedCardKeepsTheChosenLook(_ age: TimeInterval, _ isSeenInTheBackground: Bool) async {
        await follow.change(FollowSettings(look: Self.look)).value
        #expect(client.running.map(\.state.look) == [Self.look])
        rig.rig.advance(age)
        if age > FollowListing.lifetime { client.endAll() }
        rig.rig.place.isInBackground = isSeenInTheBackground
        rig.relaunch()
        await rig.mode.resumeFollowing()
        rig.rig.place.isInBackground = false

        await open()

        #expect(client.started.count == 2)
        #expect(client.running.map(\.state.look) == [Self.look])
        #expect(client.running.first?.state.providers == ["claude", "codex"])
    }

    @Test func aLookChosenAfterTheTimeLimitIsOnTheFreshCard() async {
        rig.rig.advance(9 * Self.hour)
        client.endAll()
        await follow.change(FollowSettings(look: Self.look)).value
        await open()
        #expect(client.running.map(\.state.look) == [Self.look])
    }

    @Test func aLookChosenDuringTheRenewalReachesTheFreshCard() async {
        rig.rig.advance(2 * Self.hour)
        let gate = Gate()
        client.holdNextStart(at: gate)
        let opening = Task { await open() }
        await gate.waitUntilReached()
        let change = follow.change(FollowSettings(look: Self.look))
        await gate.open()
        await opening.value
        await change.value
        #expect(client.running.count == 1)
        #expect(client.running.first?.state.look == Self.look)
    }
}
