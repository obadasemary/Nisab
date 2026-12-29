import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct FollowKeptRowsTests {
    private let rig: FollowRig

    init() async throws {
        rig = try FollowRig()
        try rig.publish(["claude": 20, "cursor": 90])
        #expect(await rig.start("claude", "cursor") == .started)
        rig.advance(300)
    }

    @Test func aRefreshBeforeTheAccountIsKnownHoldsBackKeptRows() async throws {
        rig.account.signIn("B")
        try rig.publish(["claude": 25])
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let refresh = Task { await rig.repository.refresh() }
        await gate.waitUntilReached()

        #expect(rig.client.updates.isEmpty)

        await gate.open()
        await refresh.value
        #expect(rig.client.running.isEmpty)
        #expect(rig.client.updates.isEmpty)
        #expect(rig.follow.status == .off)
    }

    @Test func aCompleteReadingDoesNotWaitForTheAccount() async throws {
        try rig.publish(["claude": 25, "cursor": 95])
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let refresh = Task { await rig.repository.refresh() }
        await gate.waitUntilReached()

        #expect(rig.client.updates.map(\.used) == [["claude": 25, "cursor": 95]])

        await gate.open()
        await refresh.value
        #expect(rig.client.running.count == 1)
    }

    @Test func aFailedLookupShowsTheNewRowsWithoutTheKeptOnes() async throws {
        rig.account.signIn(nil)
        try rig.publish(["claude": 25])

        await rig.repository.refresh()

        #expect(rig.client.updates.map(\.used) == [["claude": 25]])
        #expect(rig.client.running.count == 1)

        rig.account.signIn("A")
        rig.advance(300)
        try rig.publish(["claude": 30])
        await rig.repository.refresh()
        #expect(rig.client.updates.last?.used == ["claude": 30, "cursor": 90])
    }

    @Test func aSlowLookupShowsTheNewRowsAndThenTheKeptOnes() async throws {
        rig.setPatience(.zero)
        try rig.publish(["claude": 25])
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let refresh = Task { await rig.repository.refresh() }
        while rig.client.updates.isEmpty { await Task.yield() }

        #expect(rig.client.updates.map(\.used) == [["claude": 25]])

        await gate.open()
        await refresh.value
        #expect(rig.client.updates.map(\.used) == [["claude": 25], ["claude": 25, "cursor": 90]])
    }

    @Test func aSlowLookupInAnotherAccountNeverShowsTheKeptRows() async throws {
        rig.setPatience(.zero)
        rig.account.signIn("B")
        try rig.publish(["claude": 5])
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let refresh = Task { await rig.repository.refresh() }
        while rig.client.updates.isEmpty { await Task.yield() }
        await gate.open()
        await refresh.value

        #expect(rig.client.updates.map(\.used) == [["claude": 5]])
        #expect(rig.client.running.isEmpty)
        #expect(await rig.start("cursor", "claude") == .started)
        #expect(rig.client.started.last?.state.used == ["claude": 5])
    }

    @Test(arguments: [false, true])
    func anUpdateFromAnEarlierFollowNeverReachesTheNextActivity(_ endedBySystem: Bool) async throws {
        rig.setPatience(.zero)
        let resetsAt = rig.now + 7_200
        let earlier = try FollowRig.snapshot(["claude": 25], at: rig.now, resetsAt: resetsAt).followReadings
        let other = try FollowRig.snapshot(["claude": 5, "cursor": 50], at: rig.now - 100, resetsAt: resetsAt).followReadings
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        let update = Task { await rig.follow.update(earlier) }
        while rig.client.updates.isEmpty { await Task.yield() }
        await gate.waitUntilReached()

        if endedBySystem {
            rig.client.dismissAll()
            await rig.follow.resume()
            #expect(rig.follow.status == .stoppedBySystem)
            rig.follow.dismissStopped()
        } else {
            await rig.follow.stop()
        }
        rig.account.signIn("B")
        #expect(await rig.follow.start(FollowChoice(["claude", "cursor"])) { other } == .started)
        await rig.follow.update(other)
        await gate.open()
        await update.value

        #expect(rig.client.updates.map(\.used) == [["claude": 25]])
        #expect(rig.client.running.map(\.state.used) == [["claude": 5, "cursor": 50]])
    }

    @Test func aQuickLookupUpdatesOnce() async throws {
        try rig.publish(["claude": 25])
        await rig.repository.refresh()
        #expect(rig.client.updates.map(\.used) == [["claude": 25, "cursor": 90]])
    }

    @Test func anOlderFetchNeverHidesANewerRow() async throws {
        rig.advance(600)
        let resetsAt = rig.now + 7_200
        try rig.publish(["claude": 25])
        await rig.repository.refresh()
        rig.account.signIn(nil)

        await rig.follow.update(try FollowRig.snapshot(["cursor": 95], at: rig.now - 300, resetsAt: resetsAt).followReadings)

        #expect(rig.client.updates.map(\.used) == [["claude": 25, "cursor": 90]])
    }

    @Test func aLookupThatIsReplacedWaitsForTheNewestOne() async throws {
        let first = Gate()
        rig.account.holdNextAnswer(at: first)
        let older = Task { await rig.follow.checkAccount() }
        await first.waitUntilReached()
        let second = Gate()
        rig.account.holdNextAnswer(at: second)
        let newer = Task { await rig.follow.checkAccount() }
        await second.waitUntilReached()
        await first.open()
        await second.open()

        #expect(await older.value)
        #expect(await newer.value)
    }
}
