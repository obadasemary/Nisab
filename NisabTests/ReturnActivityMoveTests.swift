import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct ReturnActivityMoveTests {
    private typealias Usage = ReturnRig.Usage

    nonisolated private static let choices = [ReturnSound.activity, .notification]

    @Test(arguments: choices, [30, -30] as [TimeInterval])
    func aResetThatMovesBySecondsKeepsTheActivity(_ sound: ReturnSound, _ shift: TimeInterval) async throws {
        for isActive in [false, true] {
            let rig = try await ReturnActivityTests.following("claude", sound: sound)
            rig.isActive = isActive
            try await rig.read(["claude": Usage(resetsIn: 7_200 + shift)])
            #expect(rig.rig.client.returns.map(\.item) == [ReturnRig.item()])
            #expect(rig.rig.client.scheduled.count == 1)
            #expect(rig.center.pending == [ReturnRig.item(at: ReturnRig.reset + shift)])
            #expect(rig.sounds() == 1)
        }
    }

    @Test func manySmallMovesAreMeasuredFromTheWaitingActivity() async throws {
        let rig = try await ReturnActivityTests.following("claude")
        rig.isActive = false
        try await rig.read(["claude": Usage(resetsIn: 7_240)])
        #expect(rig.rig.client.returns.count == 1)
        try await rig.read(["claude": Usage(resetsIn: 7_280)])
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.sounds() == 1)
    }

    @Test(arguments: choices, [1_200, -1_200, 18_000] as [TimeInterval])
    func movedResetInTheBackgroundEndsTheActivity(_ sound: ReturnSound, _ shift: TimeInterval) async throws {
        let rig = try await ReturnActivityTests.following("claude", sound: sound)
        rig.isActive = false
        try await rig.read(["claude": Usage(resetsIn: 7_200 + shift)])
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.rig.client.endedReturns == [ReturnRig.item()])
        #expect(rig.center.requests.map(\.hasSound) == [true])
        #expect(rig.center.pending == [ReturnRig.item(at: ReturnRig.reset + shift)])

        rig.isActive = true
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.map(\.item) == [ReturnRig.item(at: ReturnRig.reset + shift)])
        #expect(rig.sounds() == 1)
    }

    @Test(arguments: choices)
    func movedResetWhileTheAppIsActiveMovesTheActivity(_ sound: ReturnSound) async throws {
        let rig = try await ReturnActivityTests.following("claude", sound: sound)
        try await rig.read(["claude": Usage(resetsIn: 8_400)])
        #expect(rig.rig.client.returns.map(\.item) == [ReturnRig.item(at: ReturnRig.start + 8_400)])
        #expect(rig.sounds() == 1)

        rig.rig.client.refuseReturns("claude")
        try await rig.read(["claude": Usage(resetsIn: 9_600)])
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.sounds() == 1)
    }

    @Test(arguments: choices)
    func theSoundMovesBeforeItsOwnerIsGone(_ sound: ReturnSound) async throws {
        let rig = try await ReturnActivityTests.following("claude", sound: sound)
        let gate = Gate()
        rig.rig.client.holdNextSchedule(at: gate)
        rig.rig.advance(300)
        try rig.publish(["claude": Usage(resetsIn: 8_400)])
        let refresh = Task { await rig.rig.repository.refresh() }
        await gate.waitUntilReached()
        #expect(rig.center.requests.map(\.hasSound) == [true])
        await gate.open()
        _ = await refresh.value
        #expect(rig.sounds() == 1)
    }

    @Test(arguments: choices)
    func aSmallMoveAroundTheResetNeitherRepeatsNorLosesTheReturn(_ sound: ReturnSound) async throws {
        let later = try await ReturnActivityTests.following("claude", sound: sound)
        try await later.read(["claude": Usage(resetsIn: 7_220)])
        later.rig.advance(6_905)
        await later.returns?.plan()
        #expect(later.rig.client.scheduled.count == 1)
        #expect(later.rig.client.returns.count == 1)

        let earlier = try await ReturnActivityTests.following("claude", sound: sound)
        try await earlier.read(["claude": Usage(resetsIn: 7_180)])
        earlier.center.deliver("claude")
        try await earlier.read(["claude": Usage(used: 2, resetsIn: 25_180)], after: 6_890)
        #expect(earlier.rig.client.returns.map(\.item) == [ReturnRig.item()])
    }

    @Test(arguments: choices)
    func aResetThatPassesWhilePlanningGetsNoActivity(_ sound: ReturnSound) async throws {
        let rig = try ReturnRig(sound: sound)
        try rig.publish(["claude": Usage()])
        let gate = Gate()
        rig.center.holdNextAdd(at: gate)
        let start = Task { await rig.mode.startFollowing(FollowChoice(["claude"])) }
        await gate.waitUntilReached()
        rig.rig.advance(7_201)
        await gate.open()
        _ = await start.value
        #expect(rig.rig.client.scheduled.isEmpty)
        #expect(rig.center.requests.map(\.hasSound) == [true])
    }
}
