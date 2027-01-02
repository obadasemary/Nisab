import CloudKit
import Foundation
import NisabCore
import Testing
import UIKit
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct ReturnSchedulerTests {
    private typealias Usage = ReturnRig.Usage

    @Test func acceptedReturnRemovesTheLateReminder() async throws {
        let rig = try ReturnRig()
        try rig.publish(["claude": Usage()])
        await rig.rig.repository.refresh()
        await rig.reconcile()
        #expect(await rig.reminderResets() == [ReturnRig.reset])

        try await rig.follow("claude")

        #expect(rig.center.pending == [ReturnRig.item()])
        #expect(rig.saved.entries.map(\.state) == [.pending])
        #expect(await rig.reminderResets().isEmpty)
        await rig.reconcile()
        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.alertPayload(.sessionThreshold, firedAt: rig.rig.now), to: rig.delegate)
        #expect(await rig.reminderResets().isEmpty)
        #expect(rig.center.added.count == 1)
        rig.rig.advance(7_260)
        #expect(!rig.macAlertHasSound())
    }

    @Test func refusedReturnKeepsTheReminderAndTheSound() async throws {
        let rig = try ReturnRig()
        rig.center.refuse("claude")
        try await rig.follow("claude")

        #expect(rig.center.pending.isEmpty)
        #expect(rig.saved.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.reset])
        rig.rig.advance(7_260)
        #expect(rig.macAlertHasSound())
    }

    @Test func usageBelowTheLevelPlansNothingUntilItIsReached() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", usages: ["claude": Usage(used: 40)])
        #expect(rig.center.added.isEmpty)

        try await rig.read(["claude": Usage(used: 90)])
        #expect(rig.center.pending == [ReturnRig.item()])

        try await rig.read(["claude": Usage(used: 30)])
        #expect(rig.center.pending.isEmpty)
        #expect(rig.saved.pending.isEmpty)
    }

    @Test(arguments: [5, -5, 1_200, -1_200] as [TimeInterval])
    func movedResetMovesTheNotification(_ shift: TimeInterval) async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")

        try await rig.read(["claude": Usage(resetsIn: 7_200 + shift)])

        #expect(rig.center.pending == [ReturnRig.item(at: ReturnRig.reset + shift)])
        #expect(rig.center.removed.isEmpty)
        #expect(rig.saved.pending.map(\.item) == [ReturnRig.item(at: ReturnRig.reset + shift)])
        #expect(await rig.reminderResets().isEmpty)
    }

    @Test func aRefusedMoveGivesTheNormalAlertsBack() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        rig.center.refuse("claude")

        try await rig.read(["claude": Usage(resetsIn: 9_000)])

        #expect(rig.center.pending.isEmpty)
        #expect(rig.saved.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.start + 9_000])
        rig.rig.advance(9_000)
        #expect(rig.macAlertHasSound(at: ReturnRig.start + 9_000))
    }

    @Test func aResetThatMovedIntoThePastIsNotAnnouncedLate() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        try await rig.read(["claude": Usage(resetsIn: 6_000)], after: 6_300)
        #expect(rig.center.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.reset])
        #expect(rig.macAlertHasSound())
        #expect(rig.macAlertHasSound(at: ReturnRig.start + 6_000))
    }

    @Test func aProviderThatIsMissingOrFailingKeepsItsReturn() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", "codex")
        rig.relaunch()
        try await rig.read(["codex": Usage()], failed: ["claude"])
        try await rig.read(["codex": Usage()])
        #expect(rig.center.pending == [ReturnRig.item(), ReturnRig.item("codex")])
        #expect(rig.center.added.count == 2)
    }

    @Test(arguments: [false, true])
    func anOlderReadingChangesNothing(_ relaunches: Bool) async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        if relaunches { rig.relaunch() }
        try rig.publish(["claude": Usage(used: 20)], at: ReturnRig.start - 600)
        await rig.rig.repository.refresh()
        #expect(rig.center.pending == [ReturnRig.item()])
    }

    @Test func weeklyBlockRemovesTheLateReminder() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        try await rig.read(["claude": Usage(used: 100, week: 100)])

        #expect(rig.center.pending.isEmpty)
        #expect(await rig.reminderResets().isEmpty)
        rig.relaunch()
        await rig.reconcile()
        #expect(await rig.reminderResets().isEmpty)
        rig.rig.advance(7_000)
        await rig.returns?.plan()
        await rig.reconcile()
        #expect(await rig.reminderResets().isEmpty)
        #expect(rig.macAlertHasSound())
    }

    @Test func aWeekThatOpensAgainPlansTheReturn() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", usages: ["claude": Usage(week: 100)])
        #expect(rig.center.added.isEmpty)
        try await rig.read(["claude": Usage(week: 5)])
        #expect(rig.center.pending == [ReturnRig.item()])
        #expect(rig.saved.blocked.isEmpty)
    }

    @Test func failedFetchKeepsTheLateReminder() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", usages: ["claude": Usage(used: 40)])
        rig.rig.advance(300)
        rig.rig.cloud.failFetches(with: CKError(.networkUnavailable))

        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.alertPayload(.sessionThreshold, firedAt: rig.rig.now), to: rig.delegate)

        #expect(await rig.reminderResets() == [ReturnRig.reset])
        #expect(rig.center.added.isEmpty)
    }

    @Test func anAlertInTheBackgroundPlansTheReturn() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", usages: ["claude": Usage(used: 40)])
        rig.relaunch()
        rig.rig.advance(300)
        try rig.publish(["claude": Usage(used: 81)])

        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.alertPayload(.sessionThreshold, firedAt: rig.rig.now), to: rig.delegate)

        #expect(rig.center.pending == [ReturnRig.item()])
        #expect(await rig.reminderResets().isEmpty)
    }

    @Test func aPassedReturnIsAnnouncedOnce() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        rig.center.deliver("claude")
        try await rig.read(["claude": Usage(used: 100, resetsIn: 7_205)], after: 7_202)
        #expect(rig.center.added.count == 1)
        #expect(rig.saved.entries.map(\.state) == [.passed])

        try await rig.read(["claude": Usage(used: 90, resetsIn: 25_200)], after: 120)
        #expect(rig.center.pending == [ReturnRig.item(at: ReturnRig.start + 25_200)])
        #expect(rig.saved.entries.map(\.state) == [.passed, .pending])
        rig.relaunch()
        await rig.reconcile()
        #expect(await rig.reminderResets().isEmpty)
        #expect(!rig.macAlertHasSound())
        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.resetPayload(), to: rig.delegate)
        #expect(!rig.macAlertHasSound())

        rig.rig.advance(1_800)
        #expect(rig.macAlertHasSound())
        await rig.returns?.plan()
        #expect(rig.saved.entries.map(\.state) == [.pending])
    }

    @Test func aMacAlertBeforeTheReturnCancelsIt() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        rig.rig.advance(7_190)
        #expect(rig.macAlertHasSound())

        rig.rig.cloud.failFetches(with: CKError(.networkUnavailable))
        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.resetPayload(), to: rig.delegate)

        #expect(rig.center.pending.isEmpty)
        #expect(await rig.reminderResets().isEmpty)
    }

    @Test func fiveReturnsInTheSameMinuteDoNotDependOnEachOther() async throws {
        let rig = try ReturnRig()
        rig.center.refuse("codex", "zai")
        let names = ["claude", "codex", "droid", "gemini", "zai"]
        let usages = Dictionary(uniqueKeysWithValues: zip(names, 0...).map { ($0, Usage(resetsIn: 7_200 + TimeInterval($1 * 10))) })
        try rig.publish(usages)
        #expect(await rig.mode.startFollowing(FollowChoice(names)) == .started)

        #expect(rig.center.pending.map(\.provider) == ["claude", "droid", "gemini"])
        #expect(rig.saved.pending.map(\.item.provider).sorted() == ["claude", "droid", "gemini"])
        #expect(await rig.reminders.pending.values.map(\.provider).sorted() == ["codex", "zai"])
        rig.rig.advance(7_300)
        #expect(!rig.macAlertHasSound("gemini", at: ReturnRig.reset + 30))
        #expect(rig.macAlertHasSound("zai", at: ReturnRig.reset + 40))
    }

    @Test(.comparesWithEnglish) func theNotificationNamesTheProviderAndTheTime() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        let request = try #require(rig.center.requests.first)
        #expect(request.title == "Claude should be back")
        #expect(request.body == "Its session was due to reset at \(ReadingTimestamp(ReturnRig.reset, now: ReturnRig.reset).time)")
    }

    @Test func textInAnEarlierLanguageIsWrittenAgain() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        let request = try #require(rig.center.requests.first)
        rig.center.seed(ReturnRequest(item: request.item, title: "Claude 应该可以用了", body: "x", hasSound: true))
        await rig.returns?.plan()
        #expect(rig.center.requests == [request])
        await rig.returns?.plan()
        #expect(rig.center.added.count == 2)
    }
}
