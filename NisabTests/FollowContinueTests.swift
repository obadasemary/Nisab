import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang, .changesLaunchHooks)
struct FollowContinueTests {
    nonisolated private static let hour: TimeInterval = 3_600
    nonisolated private static let nearTheEnd = 7 * hour
    nonisolated private static let ages = [nearTheEnd, 9 * hour]
    nonisolated private static let look = FollowLook(shows: .week, compact: .rings, besideOne: .nothing, layout: .columns)

    private let rig: ReturnRig

    private var client: FakeActivityClient { rig.rig.client }
    private var follow: FollowController { rig.rig.follow }

    init() async throws {
        rig = try ReturnRig()
        try await rig.follow("claude", "codex")
    }

    private func age(_ seconds: TimeInterval) {
        rig.rig.advance(seconds)
        if seconds >= FollowListing.lifetime { client.endAll() }
        rig.rig.place.isInBackground = true
    }

    private func tap() async { await rig.mode.continueFollowing() }

    private func offers(_ card: RunningFollow?) throws -> Bool {
        let card = try #require(card)
        return card.state.offersContinue(since: card.continuesSince, isStale: false)
    }

    @Test(arguments: ages)
    func continuingInTheBackgroundStartsAFreshCard(_ age: TimeInterval) async throws {
        await follow.change(FollowSettings(look: Self.look)).value
        self.age(age)

        await tap()

        #expect(client.started.count == 2)
        let card = try #require(client.running.first)
        #expect(client.running.count == 1)
        #expect(card.id == "new-2" && card.startedAt == rig.rig.now)
        #expect(card.state.providers == ["claude", "codex"])
        #expect(card.state.look == Self.look)
        #expect(try !offers(card))
        #expect(client.removed == ["new-1"])
        #expect(follow.status == .following)
        #expect(follow.choice.providers == ["claude", "codex"])
    }

    @Test(arguments: ages)
    func twoQuickTapsStartOneCard(_ age: TimeInterval) async {
        self.age(age)
        async let first: Void = tap()
        async let second: Void = tap()
        _ = await (first, second)
        #expect(client.started.count == 2)
        #expect(client.running.map(\.id) == ["new-2"])
    }

    @Test func aTapWhileNisabOpensStartsOneCard() async {
        age(Self.nearTheEnd)
        rig.rig.place.isInBackground = false
        async let opening: Void = rig.mode.appBecameActive()
        async let tapping: Void = tap()
        _ = await (opening, tapping)
        #expect(client.started.count == 2)
        #expect(client.running.map(\.id) == ["new-2"])
    }

    @Test func theOldCardStaysUntilTheNewOneIsThere() async {
        age(Self.nearTheEnd)
        let gate = Gate()
        client.holdNextStart(at: gate)
        let tapping = Task { await tap() }
        await gate.waitUntilReached()
        #expect(client.running.map(\.id) == ["new-1"])
        await gate.open()
        await tapping.value
        #expect(client.running.map(\.id) == ["new-2"])
    }

    @Test func aRefusedRequestKeepsTheRunningCard() async throws {
        age(Self.nearTheEnd)
        client.refuse(true)
        let card = client.running

        await tap()

        #expect(client.running == card)
        #expect(client.removed.isEmpty)
        #expect(follow.status == .following)

        client.refuse(false)
        await tap()
        #expect(client.running.map(\.id) == ["new-2"])
    }

    @Test func aRefusedRequestAfterTheEndDoesNotPretendToFollow() async {
        age(9 * Self.hour)
        client.refuse(true)

        await tap()

        #expect(client.running.isEmpty)
        #expect(client.removed.isEmpty)
        #expect(follow.status == .stoppedBySystem)

        client.refuse(false)
        await tap()
        #expect(client.running.map(\.id) == ["new-2"])
        #expect(client.removed == ["new-1"])
        #expect(follow.status == .following)
    }

    @Test(arguments: ages, [false, true])
    func neverAfterStop(_ age: TimeInterval, _ isLost: Bool) async {
        self.age(age)
        if isLost {
            StopFollowingIntent.clearChoice(isSample: false, in: rig.rig.defaults)
            rig.relaunch()
        } else {
            await rig.mode.stopFollowing(isSample: false)
        }
        await tap()
        #expect(client.started.count == 1)
        #expect(client.running.isEmpty)
        #expect(follow.status == .off)
    }

    @Test func stopDuringTheRequestLeavesNoCard() async {
        age(Self.nearTheEnd)
        let gate = Gate()
        client.holdNextStart(at: gate)
        let tapping = Task { await tap() }
        await gate.waitUntilReached()
        let stop = Task { await rig.mode.stopFollowing(isSample: false) }
        while follow.status != .off { await Task.yield() }
        await gate.open()
        await tapping.value
        await stop.value
        #expect(client.running.isEmpty)
        #expect(follow.status == .off)
    }

    @Test(arguments: ages, [false, true])
    func neverAfterASwipe(_ age: TimeInterval, _ isStillListed: Bool) async {
        rig.rig.advance(age)
        rig.rig.place.isInBackground = true
        if isStillListed { client.swipeAll() } else { client.dismissAll() }
        await tap()
        #expect(client.started.count == 1)
        #expect(client.running.isEmpty)
    }

    @Test(arguments: ages)
    func neverForAnotherAccount(_ age: TimeInterval) async {
        self.age(age)
        rig.rig.account.signIn("B")
        await tap()
        #expect(client.started.count == 1)
        #expect(client.running.isEmpty)
        #expect(follow.status == .off)
    }

    @Test func anUnknownAccountKeepsTheOldCard() async {
        age(Self.nearTheEnd)
        rig.rig.account.signIn(nil)
        await tap()
        #expect(client.started.count == 1)
        #expect(client.running.map(\.id) == ["new-1"])
    }

    @Test func neverWhileLiveActivitiesAreOff() async {
        age(Self.nearTheEnd)
        client.allow(false)
        await tap()
        #expect(client.started.count == 1)
    }

    @Test func theFreshCardGetsTheNewestReading() async throws {
        age(Self.nearTheEnd)
        try rig.publish(["claude": .init(used: 12, resetsIn: 9 * Self.hour), "codex": .init(used: 34, resetsIn: 9 * Self.hour)])
        await tap()
        #expect(client.running.first?.state.used == ["claude": 12, "codex": 34])
    }

    @Test func returnsAreNeitherLostNorRepeated() async throws {
        try await rig.read(["claude": .init(resetsIn: 10 * Self.hour), "codex": .init(resetsIn: 10 * Self.hour)])
        let scheduled = client.scheduled.count
        let returns = client.returns
        age(Self.nearTheEnd)
        await tap()
        #expect(client.running.count == 1)
        #expect(client.returns == returns)
        #expect(client.scheduled.count == scheduled)
    }

    @Test func anUnchangedReadingStillBringsTheButton() async throws {
        #expect(try !offers(client.running.first))
        age(Self.nearTheEnd)
        #expect(try !offers(client.running.first))

        await rig.rig.repository.refresh()
        #expect(try offers(client.running.first))
        #expect(client.started.count == 1)

        let updates = client.updates.count
        await rig.rig.repository.refresh()
        #expect(client.updates.count == updates)
    }

    @Test func aBackgroundWakeAloneNeverContinues() async {
        age(Self.nearTheEnd)
        await rig.mode.resumeFollowing()
        await rig.mode.renewFollowing()
        #expect(client.started.count == 1)
    }

    @Test(arguments: ages)
    func aTapWorksBeforeAnyWindow(_ age: TimeInterval) async throws {
        self.age(age)
        rig.relaunch()

        FollowWiring(demoMode: rig.mode).connect()
        _ = try await ContinueFollowingIntent().perform()

        #expect(client.started.count == 2)
        #expect(client.running.map(\.id) == ["new-2"])
        #expect(client.running.first?.state.providers == ["claude", "codex"])
        #expect(follow.status == .following)
    }

    @Test func nothingHappensWhenTheAppIsNotConnected() async throws {
        ContinueFollowingIntent.continueFollowing = nil
        _ = try await ContinueFollowingIntent().perform()
        #expect(client.started.count == 1)
        #expect(client.running.map(\.id) == ["new-1"])
    }

    @Test func shortcutsDoesNotOfferIt() {
        #expect(!ContinueFollowingIntent.isDiscoverable)
    }
}
