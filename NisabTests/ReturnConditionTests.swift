import Foundation
import NisabCore
import SwiftData
import Testing
import UserNotifications
@testable import Nisab

@MainActor @Suite(.serialized, .endsAHang)
struct ReturnConditionTests {
    private typealias Usage = ReturnRig.Usage

    @Test func changedAlertSettingsPlanAgain() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        for off in [AlertSettings(sessionResetEnabled: false), AlertSettings(disabledProviders: ["claude"]), AlertSettings(sessionThresholds: [100])] {
            await rig.change(off)
            #expect(rig.center.pending.isEmpty)
            await rig.change(.defaults)
            #expect(rig.center.pending == [ReturnRig.item()])
        }
    }

    @Test func quietHoursThatStartLaterCancelWithoutANewReading() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        rig.relaunch()
        await rig.change(AlertSettings(quietHoursEnabled: true, quietStartMinute: 0, quietEndMinute: 1_439, quietTimeZone: "GMT"))
        #expect(rig.center.pending.isEmpty)
        rig.rig.advance(7_260)
        #expect(rig.macAlertHasSound())
    }

    @Test func settingsThatArriveAfterTheReadingDecide() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude", usages: ["claude": Usage(used: 40)])
        rig.rig.alertStore.settingsRecordToReturn = CloudRecords.record(AlertSettings(sessionResetEnabled: false, updatedAt: rig.rig.now))
        rig.rig.advance(300)
        try rig.publish(["claude": Usage()])
        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.alertPayload(.sessionThreshold, firedAt: rig.rig.now), to: rig.delegate)
        #expect(rig.center.pending.isEmpty)
    }

    @Test func settingsThatWereNeverLoadedPlanNothing() async throws {
        let rig = try ReturnRig(settings: nil)
        try await rig.follow("claude")
        #expect(rig.center.added.isEmpty)
        #expect(rig.saved == AnnouncedReturns())
        await rig.change(.defaults)
        #expect(rig.center.pending == [ReturnRig.item()])
    }

    @Test func withoutPermissionNothingIsAnnounced() async throws {
        let rig = try ReturnRig()
        rig.permission.set(.denied)
        try await rig.follow("claude")
        #expect(rig.center.added.isEmpty)

        rig.permission.set(.authorized)
        await rig.returns?.plan()
        #expect(rig.center.pending == [ReturnRig.item()])

        rig.permission.set(.denied)
        await rig.returns?.plan()
        #expect(rig.center.pending.isEmpty)
        #expect(rig.saved.pending.isEmpty)
        #expect(await rig.reminderResets() == [ReturnRig.reset])
    }

    @Test func anotherChoicePlansAgain() async throws {
        let rig = try ReturnRig()
        try rig.publish(["claude": Usage(), "codex": Usage()])
        #expect(await rig.mode.startFollowing(FollowChoice(["claude"])) == .started)
        #expect(rig.center.pending == [ReturnRig.item()])
        #expect(await rig.mode.startFollowing(FollowChoice(["codex"])) == .started)
        #expect(rig.center.pending == [ReturnRig.item("codex")])
        #expect(await rig.reminders.pending.values.map(\.provider) == ["claude"])
    }

    @Test func savedReturnsAreKnownBeforeTheFirstReconcile() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        let start = ReturnRig.start
        let fresh = ResetFallbackScheduler(center: rig.reminders, defaults: rig.rig.defaults) { start }
        await fresh.reconcile(snapshot: rig.rig.repository.snapshot, settings: .defaults)
        #expect(await rig.reminderResets().isEmpty)
    }

    @Test func aHalfFinishedChangeIsRepairedAtLaunch() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        let request = try #require(rig.center.requests.first)

        AnnouncedReturns().save(to: rig.rig.defaults)
        try await rig.read(["claude": Usage()])
        #expect(rig.saved.pending.map(\.item) == [ReturnRig.item()])

        rig.center.deliver("claude")
        rig.relaunch()
        try await rig.read(["claude": Usage()])
        #expect(rig.center.requests == [request])

        rig.rig.defaults.set(Data("x".utf8), forKey: AnnouncedReturns.key)
        #expect(rig.macAlertHasSound())
        await rig.mode.stopFollowing(isSample: false)
        #expect(rig.center.pending.isEmpty)
    }

    @Test func aDemoPlansNothing() async throws {
        let rig = try ReturnRig()
        rig.mode.start()
        #expect(await rig.mode.startFollowing(FollowChoice(["claude", "codex"])) == .started)
        await rig.returns?.plan()
        #expect(rig.center.added.isEmpty)
        #expect(rig.saved == AnnouncedReturns())
        #expect(rig.mode.activeSession.returns == nil)
    }

    @Test func leavingADemoKeepsTheRealReturn() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        rig.mode.start()
        #expect(await rig.mode.startFollowing(FollowChoice(["claude"])) == .started)
        await rig.mode.stopFollowing(isSample: true)
        rig.mode.stop()
        await rig.mode.leaving?.value
        #expect(rig.center.pending == [ReturnRig.item()])
    }

    @Test(arguments: [true, false])
    func whoDoesNotFollowSeesNoChange(_ isEnabled: Bool) async throws {
        let rig = try ReturnRig(isEnabled: isEnabled)
        #expect((rig.returns == nil) == !isEnabled)
        try rig.publish(["claude": Usage()])
        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.alertPayload(.sessionThreshold, firedAt: rig.rig.now), to: rig.delegate)
        await rig.reconcile()

        #expect(await rig.reminders.added.map(\.resetsAt) == [ReturnRig.reset])
        #expect(await rig.reminders.removed.isEmpty)
        #expect(rig.center.added.isEmpty)
        #expect(rig.rig.defaults.object(forKey: AnnouncedReturns.key) == nil)
        rig.rig.advance(7_260)
        #expect(rig.macAlertHasSound())
        #expect(rig.delegate.presentationOptions(for: ReturnRig.resetPayload(), now: rig.rig.now) == [.banner, .list, .sound])
        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.resetPayload(), to: rig.delegate)
        #expect(await rig.reminders.pending.isEmpty)
    }

    @Test func withoutTheFeatureStartingPlansNothing() async throws {
        let rig = try ReturnRig(isEnabled: false)
        try rig.publish(["claude": Usage()])
        #expect(await rig.mode.startFollowing(FollowChoice(["claude"])) == .failed)
        #expect(rig.center.added.isEmpty)
    }

    @Test func theLiveSessionHasNoReturnsWithoutTheFeature() throws {
        let rig = try FollowRig()
        let live = AppSession.live(container: rig.container, defaults: rig.defaults)
        #expect((live.returns != nil) == FollowFeature.isEnabled)
    }

    @Test func aRepeatedAlertInTheForegroundOnlyJoinsTheList() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        #expect(rig.delegate.presentationOptions(for: ReturnRig.resetPayload(), now: ReturnRig.reset - 1) == [.banner, .list, .sound])
        #expect(rig.delegate.presentationOptions(for: ReturnRig.resetPayload(), now: ReturnRig.reset + 60) == [.list])
        #expect(rig.delegate.presentationOptions(for: ["provider": "claude"], now: ReturnRig.reset + 60) == [.banner, .list, .sound])
        #expect(rig.delegate.presentationOptions(for: ReturnRig.resetPayload("codex"), now: ReturnRig.reset + 60) == [.banner, .list, .sound])
    }

    @Test func theSystemRequestKeepsTheReturn() throws {
        let request = ReturnRequest(item: ReturnRig.item(at: ReturnRig.reset + 0.123456), title: "Claude should be back", body: "x", hasSound: true)
        let system = SystemReturnCenter.notification(for: request, now: ReturnRig.start)
        #expect(system.identifier == "follow-return.claude")
        #expect(system.content.sound == .default)
        #expect(system.content.interruptionLevel == .active)
        let trigger = try #require(system.trigger as? UNTimeIntervalNotificationTrigger)
        #expect(abs(trigger.timeInterval - 7_200.123456) < 0.001)
        #expect(!trigger.repeats)
        #expect(SystemReturnCenter.request(from: system) == request)
        #expect(AlertNotification.provider(from: system.content.userInfo) == "claude")
        #expect(AlertNotification.push(from: system.content.userInfo) == nil)
        let reminder = UNNotificationRequest(identifier: "session-reset-fallback.claude", content: system.content, trigger: nil)
        #expect(SystemReturnCenter.request(from: reminder) == nil)
    }
}
