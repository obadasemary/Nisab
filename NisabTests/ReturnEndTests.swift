import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct ReturnEndTests {
    private typealias Usage = ReturnRig.Usage

    private static func following(_ providers: String...) async throws -> ReturnRig {
        let rig = try ReturnRig()
        try rig.publish(Dictionary(uniqueKeysWithValues: providers.map { ($0, Usage()) }))
        #expect(await rig.mode.startFollowing(FollowChoice(providers)) == .started)
        #expect(rig.center.pending.count == providers.count)
        #expect(await rig.reminderResets().isEmpty)
        return rig
    }

    @Test(arguments: [false, true])
    func stopCancelsAndTheMacAlertHasSoundAgain(_ relaunches: Bool) async throws {
        let rig = try await Self.following("claude")
        if relaunches { rig.relaunch() }

        await rig.mode.stopFollowing(isSample: false)

        #expect(rig.center.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.reset])
        rig.rig.advance(7_260)
        #expect(rig.macAlertHasSound())
    }

    @Test func stopAfterTheReturnStaysQuiet() async throws {
        let rig = try await Self.following("claude")
        rig.center.deliver("claude")
        rig.rig.advance(7_260)
        await rig.mode.stopFollowing(isSample: false)
        #expect(!rig.macAlertHasSound())
        #expect(await rig.reminderResets().isEmpty)
    }

    @Test func stopGivesABlockedResetItsReminderBack() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", usages: ["claude": Usage(week: 100)])
        #expect(await rig.reminderResets().isEmpty)
        await rig.mode.stopFollowing(isSample: false)
        #expect(await rig.reminderResets() == [ReturnRig.reset])
    }

    @Test func theIntentCancelsTheReturnsWhenNothingIsConnected() async throws {
        let rig = try await Self.following("claude")
        #expect(StopFollowingIntent.cancelReturns(isSample: true, in: rig.rig.defaults, now: rig.rig.now).isEmpty)
        #expect(rig.saved.pending.count == 1)
        #expect(StopFollowingIntent.cancelReturns(isSample: false, in: rig.rig.defaults, now: rig.rig.now) == ["follow-return.claude"])
        #expect(rig.saved.entries.map(\.state) == [.cancelled])

        StopFollowingIntent.clearChoice(isSample: false, in: rig.rig.defaults)
        rig.relaunch()
        await rig.returns?.plan()
        #expect(rig.center.pending.isEmpty)
    }

    @Test func eightHourLimitKeeps() async throws {
        let rig = try await Self.following("claude")
        rig.rig.client.endAll()
        await rig.mode.resumeFollowing()
        #expect(rig.rig.follow.status == .stoppedBySystem)
        rig.rig.follow.dismissStopped()
        rig.relaunch()
        await rig.mode.resumeFollowing()
        #expect(rig.center.pending == [ReturnRig.item()])

        try await rig.read(["claude": Usage(resetsIn: 7_260), "codex": Usage()])
        #expect(rig.center.pending == [ReturnRig.item(at: ReturnRig.reset + 60)])
        rig.center.deliver("claude")
        try await rig.read(["claude": Usage(resetsIn: 25_200)], after: 7_300)
        #expect(rig.center.pending.isEmpty)
        #expect(!rig.macAlertHasSound(at: ReturnRig.reset + 60))
    }

    @Test func aSessionThatResetEarlyAfterFollowingEndedIsNotAnnounced() async throws {
        let rig = try await Self.following("claude")
        rig.rig.client.dismissAll()
        try await rig.read(["claude": Usage(resetsIn: 18_600)], after: 600)
        #expect(rig.rig.follow.status == .stoppedBySystem)
        #expect(rig.center.pending.isEmpty)
    }

    @Test(arguments: [false, true])
    func anotherAccountForgetsEverything(_ hasEnded: Bool) async throws {
        let rig = try await Self.following("claude", "codex")
        if hasEnded {
            rig.rig.client.endAll()
            await rig.mode.resumeFollowing()
            rig.rig.follow.dismissStopped()
        }
        rig.rig.account.signIn("B")
        await rig.rig.follow.checkAccount()
        #expect(rig.center.pending.isEmpty)
        #expect(rig.saved == AnnouncedReturns())
        #expect(await rig.reminderResets().isEmpty)
    }

    @Test(arguments: [false, true])
    func anotherAccountIsNoticedAfterFollowingEnded(_ opensTheApp: Bool) async throws {
        let rig = try await Self.following("claude")
        rig.rig.client.endAll()
        await rig.mode.resumeFollowing()
        rig.rig.follow.dismissStopped()
        rig.relaunch()
        rig.rig.account.signIn("B")
        if opensTheApp {
            await rig.mode.resumeFollowing()
        } else {
            try await rig.read(["claude": Usage()])
        }
        #expect(rig.center.pending.isEmpty)
        #expect(rig.saved == AnnouncedReturns())
    }

    @Test func startInAnotherAccountAfterTheLastReturnAnnouncesTheNewOne() async throws {
        let rig = try await Self.following("claude")
        rig.rig.client.endAll()
        await rig.mode.resumeFollowing()
        rig.rig.follow.dismissStopped()
        rig.center.deliver("claude")
        rig.rig.advance(7_300)
        rig.rig.account.signIn("B")
        try rig.publish(["claude": Usage(resetsIn: 25_200)])

        #expect(await rig.mode.startFollowing(FollowChoice(["claude"])) == .started)

        #expect(rig.center.pending == [ReturnRig.item(at: ReturnRig.start + 25_200)])
    }

    @Test func aFailedAccountLookupKeepsTheReturns() async throws {
        let rig = try await Self.following("claude")
        rig.rig.account.signIn(nil)
        await rig.rig.follow.checkAccount()
        #expect(rig.center.pending.count == 1)
    }

    @Test(arguments: [false, true], [false, true])
    func signingOutOrAMissingRecordCancels(_ isSignedOut: Bool, _ hasEnded: Bool) async throws {
        let rig = try await Self.following("claude")
        if hasEnded {
            rig.rig.client.endAll()
            await rig.mode.resumeFollowing()
            rig.rig.follow.dismissStopped()
        }
        if isSignedOut {
            rig.rig.cloud.failFetches(with: CKError(.notAuthenticated))
        } else {
            try await rig.rig.cloud.delete(recordNames: [CloudRecords.Snapshot.recordName])
        }
        await rig.rig.repository.refresh()
        #expect(rig.center.pending.isEmpty)
        #expect(rig.saved.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.reset])
    }

    @Test func deletedDataForgetsEverything() async throws {
        let rig = try await Self.following("claude")
        await rig.rig.follow.forget()
        #expect(rig.center.pending.isEmpty)
        #expect(rig.rig.defaults.object(forKey: AnnouncedReturns.key) == nil)
        #expect(await rig.reminderResets().isEmpty)
        await rig.returns?.plan()
        #expect(rig.center.pending.isEmpty)
    }

    @Test func stopGivesTheReminderBackWhenTheProviderIsFailing() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", "codex")
        try await rig.read(["codex": ReturnRig.Usage()], failed: ["claude"])
        #expect(await rig.reminderResets().isEmpty)

        await rig.mode.stopFollowing(isSample: false)
        #expect(rig.center.pending.isEmpty)
        #expect(await rig.reminders.pending.values.map(\.provider).sorted() == ["claude", "codex"])

        await rig.reconcile()
        #expect(await rig.reminderResets() == [ReturnRig.reset, ReturnRig.reset])
    }

    @Test func stopDuringAPlanWins() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", usages: ["claude": Usage(used: 40)])
        let gate = Gate()
        rig.center.holdNextAdd(at: gate)
        rig.rig.advance(300)
        try rig.publish(["claude": Usage()])
        let refresh = Task { await rig.rig.repository.refresh() }
        await gate.waitUntilReached()
        let submitted = CallCounter()
        let stop = Task {
            submitted.count += 1
            await rig.mode.stopFollowing(isSample: false)
        }
        let late = Task {
            submitted.count += 1
            await rig.returns?.plan()
        }
        for _ in 0..<1_000 where submitted.count < 2 { await Task.yield() }
        #expect(submitted.count == 2)
        await gate.open()
        _ = await (refresh.value, stop.value, late.value)

        #expect(rig.center.pending.isEmpty)
        #expect(rig.saved.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.reset])
    }

    @Test func startingAgainDuringASlowStopKeepsTheNewActivity() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", usages: ["claude": Usage(used: 40)])
        let gate = Gate()
        rig.center.holdNextAdd(at: gate)
        rig.rig.advance(300)
        try rig.publish(["claude": Usage()])
        let refresh = Task { await rig.rig.repository.refresh() }
        await gate.waitUntilReached()
        let stop = Task { await rig.mode.stopFollowing(isSample: false) }
        for _ in 0..<1_000 where rig.rig.follow.status == .following { await Task.yield() }
        #expect(rig.rig.follow.status == .off)
        let start = Task { await rig.rig.start("claude") }
        await gate.open()
        _ = await (refresh.value, stop.value)

        #expect(await start.value == .started)
        #expect(rig.rig.client.running.count == 1)
        #expect(rig.center.pending == [ReturnRig.item()])
    }

    @Test func aReminderWaitsForThePlanInProgress() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", usages: ["claude": Usage(used: 40)])
        let gate = Gate()
        rig.center.holdNextAdd(at: gate)
        rig.rig.advance(300)
        try rig.publish(["claude": Usage()])
        let refresh = Task { await rig.rig.repository.refresh() }
        await gate.waitUntilReached()
        let submitted = CallCounter()
        let reconcile = Task {
            submitted.count += 1
            await rig.reconcile()
        }
        for _ in 0..<1_000 where submitted.count == 0 { await Task.yield() }
        #expect(submitted.count == 1)
        await gate.open()
        _ = await (refresh.value, reconcile.value)
        #expect(await rig.reminders.added.isEmpty)
        #expect(rig.center.pending == [ReturnRig.item()])
    }

    @Test func overlappingRefreshesAlertsAndRemindersEndWithOneAnnouncement() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", usages: ["claude": Usage(used: 40)])
        rig.rig.advance(300)
        try rig.publish(["claude": Usage()])
        let gate = Gate()
        rig.center.holdNextAdd(at: gate)
        async let first = rig.rig.repository.refresh()
        await gate.waitUntilReached()
        async let second = rig.rig.repository.refresh()
        async let alert = AppDelegateBackgroundTests.deliver(ReturnRig.alertPayload(.sessionThreshold, firedAt: rig.rig.now), to: rig.delegate)
        async let window: Void = rig.reconcile()
        await gate.open()
        _ = await (first, second, alert, window)

        #expect(rig.center.pending == [ReturnRig.item()])
        #expect(rig.center.added.count == 1)
        #expect(await rig.reminderResets().isEmpty)
    }
}
