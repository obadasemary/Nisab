import CloudKit
import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct FollowRefreshTests {
    private let rig: RefreshRig

    init() throws {
        rig = try RefreshRig()
    }

    @Test func startSchedulesOneRefresh() async {
        await rig.start()
        #expect(rig.scheduler.submissions == [rig.base.now + FollowRefresh.interval])
    }

    @Test func aFailedStartSchedulesNothing() async {
        rig.base.client.refuse(true)
        #expect(await rig.base.start("claude") == .failed)
        #expect(rig.scheduler.submissions.isEmpty)
    }

    @Test func updatesDoNotPostponeTheRefresh() async throws {
        await rig.start()
        rig.base.advance(300)
        try rig.base.publish(["claude": 40, "cursor": 90])
        await rig.base.repository.refresh()
        #expect(await rig.base.start("cursor", "claude") == .started)
        #expect(rig.scheduler.submissions.count == 1)
        #expect(rig.scheduler.pending != nil)
    }

    @Test func aRelaunchWhileFollowingKeepsThePlannedRefresh() async {
        await rig.start()
        rig.base.advance(60)
        rig.relaunch()
        await rig.base.follow.resume()
        #expect(rig.scheduler.submissions.count == 1)
        #expect(rig.scheduler.pending != nil)
    }

    @Test func aRelaunchAfterThePlannedTimeSchedulesAgain() async {
        await rig.start()
        rig.base.advance(FollowRefresh.interval + 60)
        rig.relaunch()
        await rig.base.follow.resume()
        #expect(rig.scheduler.pending == rig.base.now + FollowRefresh.interval)
    }

    enum Ending: CaseIterable { case stopped, signedOut, noRecord, anotherAccount, dismissed, endedBySystem, liveActivitiesOff, dataDeleted }

    @Test(arguments: Ending.allCases)
    func everyEndCancels(_ ending: Ending) async throws {
        await rig.start()
        #expect(rig.scheduler.pending != nil)

        switch ending {
        case .stopped:
            await rig.base.follow.stop()
        case .signedOut:
            rig.base.cloud.failFetches(with: CKError(.notAuthenticated))
            await rig.base.repository.refresh()
        case .noRecord:
            try await rig.base.cloud.delete(recordNames: [CloudRecords.Snapshot.recordName])
            await rig.base.repository.refresh()
        case .anotherAccount:
            rig.base.account.signIn("B")
            await rig.base.follow.checkAccount()
        case .dismissed:
            rig.base.client.dismissAll()
            await rig.base.repository.refresh()
        case .endedBySystem:
            rig.base.client.endAll()
            await rig.base.follow.resume()
        case .liveActivitiesOff:
            rig.base.client.dismissAll()
            rig.base.client.allow(false)
            await rig.base.follow.resume()
        case .dataDeleted:
            await rig.base.follow.forget()
        }

        #expect(rig.scheduler.pending == nil)
        #expect(rig.scheduler.submissions.count == 1)
    }

    @Test func stopFromTheActivityInANewProcessCancels() async {
        await rig.start()
        #expect(rig.scheduler.pending != nil)
        rig.relaunch()
        await rig.base.mode().stopFollowing(isSample: false)
        #expect(rig.scheduler.pending == nil)
    }

    @Test func aRefusedRequestChangesNothingElseAndIsTriedAgain() async {
        rig.scheduler.refuses = true
        await rig.start()
        #expect(rig.base.follow.status == .following)
        #expect(rig.base.client.running.count == 1)
        #expect(rig.scheduler.pending == nil)

        rig.scheduler.refuses = false
        await rig.base.follow.resume()

        #expect(rig.scheduler.pending == rig.base.now + FollowRefresh.interval)
    }

    @Test func registeringTwiceRegistersOnce() {
        rig.refresh?.register()
        #expect(rig.scheduler.registrations == 1)
    }

    @Test func aSampleSchedulesNothing() async throws {
        let mode = rig.base.mode()
        mode.start()
        #expect(await mode.startFollowing(FollowChoice(["codex"])) == .started)
        await mode.resumeFollowing()
        mode.stop()
        await mode.leaving?.value
        #expect(rig.scheduler.submissions.isEmpty)
        #expect(try AppSession.demo(now: rig.base.now).followRefresh == nil)
    }

    @Test func registrationForPushesStillHearsAboutFollowing() async {
        let registered = CallCounter()
        let unregistered = CallCounter()
        rig.base.relaunch()
        let registrar = PushRegistrar(
            store: rig.base.alertStore, account: { "A" }, registerForRemoteNotifications: { registered.count += 1 },
            unregisterForRemoteNotifications: { unregistered.count += 1 }
        )
        let permission = NotificationPermission(client: FakeNotificationCenter(status: .denied)) { true }
        let registration = FollowRegistration(registrar: registrar, permission: permission, defaults: rig.base.defaults)
        registration.connect(to: rig.base.follow)
        rig.connect()

        await rig.start()
        await registration.saving?.value
        #expect(registered.count == 1)
        #expect(rig.scheduler.pending != nil)
        await rig.base.follow.stop()
        #expect(unregistered.count == 1)
        #expect(rig.scheduler.pending == nil)
    }

    @Test func theInfoPlistAllowsTheRefresh() {
        let identifiers = Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String]
        #expect(identifiers == [SystemRefreshScheduler.identifier])
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String]
        #expect(modes?.sorted() == ["fetch", "remote-notification"])
    }
}

@MainActor
struct FollowRefreshWiringTests {
    @Test func launchRegistersOnceAndSharesTheRefreshOfAnAlert() async throws {
        let rig = try FollowRig()
        try rig.publish(["claude": 20])
        #expect(await rig.start("claude") == .started)
        let scheduler = FakeRefreshScheduler()
        let refresh = FollowRefresh(scheduler: scheduler, follow: rig.follow, defaults: rig.defaults, now: { rig.now })
        let mode = rig.mode(followRefresh: refresh)
        let delegate = AppDelegate()
        delegate.settingsDefaults = rig.defaults
        delegate.scheduler = ResetFallbackScheduler(center: FakeFallbackCenter())
        let wiring = DelegateWiring(demoMode: mode, setupProgress: SetupProgress(defaults: rig.defaults))

        wiring.connect(delegate)
        #expect(scheduler.registrations == 0)
        wiring.launch(delegate)
        wiring.connect(delegate)
        #expect(scheduler.registrations == 1)

        rig.advance(300)
        try rig.publish(["claude": 82])
        #expect(await scheduler.launch().result() == true)
        #expect(rig.client.updates.map(\.used) == [["claude": 82]])
        #expect(mode.live.alerts.hasKnownSettings)
    }

    @Test func theRunningAppRegisteredAtLaunchAndCannotDoItTwice() throws {
        try #require(SystemRefreshScheduler.isRegistered)
        #expect(!SystemRefreshScheduler().register { _ in })
    }
}
