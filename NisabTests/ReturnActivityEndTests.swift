import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct ReturnActivityEndTests {
    private typealias Usage = ReturnRig.Usage

    nonisolated private static let choices = [ReturnSound.activity, .notification]

    private static func shownAndWaiting(_ sound: ReturnSound = .choice) async throws -> ReturnRig {
        let rig = try ReturnRig(sound: sound)
        try await rig.follow("claude", "codex", usages: ["claude": Usage(), "codex": Usage(resetsIn: 12_000)])
        rig.center.deliver("claude")
        rig.rig.advance(7_260)
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.map(\.item.provider) == ["claude", "codex"])
        return rig
    }

    private static func endFollowing(_ rig: ReturnRig) async {
        rig.rig.client.endAll()
        await rig.mode.resumeFollowing()
        rig.rig.follow.dismissStopped()
    }

    @Test(arguments: choices, [false, true])
    func stopEndsWaitingAndShownReturns(_ sound: ReturnSound, _ relaunches: Bool) async throws {
        let rig = try await Self.shownAndWaiting(sound)
        if relaunches { rig.relaunch() }
        rig.isActive = false
        await rig.mode.stopFollowing(isSample: false)
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.center.pending.isEmpty)
        #expect(await rig.reminders.pending.values.map(\.provider) == ["codex"])
        #expect(!rig.macAlertHasSound())
    }

    @Test func stoppingTheSampleKeepsTheReturns() async throws {
        let rig = try await Self.shownAndWaiting()
        await rig.mode.stopFollowing(isSample: true)
        #expect(rig.rig.client.returns.count == 2)
    }

    @Test func eightHourLimitKeepsTheActivities() async throws {
        let rig = try await Self.shownAndWaiting()
        await Self.endFollowing(rig)
        rig.relaunch()
        await rig.mode.resumeFollowing()
        #expect(rig.rig.client.returns.map(\.item.provider) == ["claude", "codex"])
        #expect(rig.rig.client.scheduled.count == 2)
        #expect(rig.sounds("codex") == 1)
    }

    @Test(arguments: choices)
    func afterFollowingEndedAMoveKeepsOneSoundAndNothingIsAdded(_ sound: ReturnSound) async throws {
        let rig = try await Self.shownAndWaiting(sound)
        await Self.endFollowing(rig)
        try await rig.read(["claude": Usage(resetsIn: 25_200), "codex": Usage(resetsIn: 12_240)])
        #expect(rig.rig.client.returns.map(\.item) == [ReturnRig.item("codex", at: ReturnRig.start + 12_240)])
        #expect(rig.sounds("codex") == 1)

        rig.rig.client.dismissReturns()
        await rig.returns?.plan()
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.sounds("codex") == 1)
    }

    @Test(arguments: [false, true])
    func anotherAccountEndsTheReturns(_ hasEnded: Bool) async throws {
        let rig = try await Self.shownAndWaiting()
        if hasEnded { await Self.endFollowing(rig) }
        rig.isActive = false
        rig.rig.account.signIn("B")
        await rig.rig.follow.checkAccount()
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.saved == AnnouncedReturns())
    }

    @Test(arguments: [false, true], [false, true])
    func aShownReturnAloneIsStillTiedToItsAccount(_ isSignedOut: Bool, _ relaunches: Bool) async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        rig.center.deliver("claude")
        rig.isActive = false
        rig.rig.advance(7_260)
        await rig.returns?.plan()
        await Self.endFollowing(rig)
        if relaunches { rig.relaunch() }
        #expect(rig.rig.client.returns.count == 1)

        if isSignedOut {
            rig.rig.cloud.failFetches(with: CKError(.notAuthenticated))
            await rig.rig.repository.refresh()
        } else {
            rig.rig.account.signIn("B")
            await rig.mode.resumeFollowing()
        }
        #expect(rig.rig.client.returns.isEmpty)
    }

    @Test func deletedDataEndsTheReturns() async throws {
        let rig = try await Self.shownAndWaiting()
        await rig.rig.follow.forget()
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.saved == AnnouncedReturns())
    }

    @Test func aProviderThatIsNoLongerFollowedLosesItsWaitingActivity() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", "codex")
        #expect(await rig.mode.startFollowing(FollowChoice(["codex"])) == .started)
        #expect(rig.rig.client.returns.map(\.item.provider) == ["codex"])
        #expect(rig.sounds() == 0)
        #expect(await rig.reminders.pending.values.map(\.provider) == ["claude"])
    }

    @Test(arguments: choices)
    func stopWhileAnActivityIsBeingScheduledWins(_ sound: ReturnSound) async throws {
        let rig = try ReturnRig(sound: sound)
        try await rig.follow("claude", usages: ["claude": Usage(used: 40)])
        let gate = Gate()
        rig.rig.client.holdNextSchedule(at: gate)
        rig.rig.advance(300)
        try rig.publish(["claude": Usage()])
        let refresh = Task { await rig.rig.repository.refresh() }
        await gate.waitUntilReached()
        let stop = Task { await rig.mode.stopFollowing(isSample: false) }
        for _ in 0..<100 { await Task.yield() }
        await gate.open()
        _ = await (refresh.value, stop.value)
        #expect(rig.rig.client.returns.isEmpty)
        #expect(rig.center.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.reset])
    }
}
