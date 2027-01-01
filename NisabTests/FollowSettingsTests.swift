import Foundation
import NisabCore
import Testing
import UserNotifications
@testable import Nisab

@MainActor @Suite(.endsAHang)
struct FollowSettingsTests {
    private static let key = "follow.settings"
    private static let other = FollowSettings(announce: .liveActivity, timing: .everyReset, oldReadingShows: .readingTime)

    private func following(_ providers: String...) async throws -> FollowRig {
        let rig = try FollowRig()
        try rig.publish(Dictionary(uniqueKeysWithValues: providers.map { ($0, 20.0) }))
        #expect(await rig.follow.start(FollowChoice(providers)) { await rig.repository.newFollowReadings() } == .started)
        return rig
    }

    private func updates(_ announce: FollowSettings.Announce, permission: NotificationPermission.State) throws -> FollowUpdates {
        FollowUpdates(
            choice: FollowChoice(["claude"]), snapshot: try FollowRig.snapshot(["claude": 20], at: FollowRig.start, resetsAt: FollowRig.start + 7_200),
            settings: .defaults, permission: permission, canRefreshInBackground: true, announce: announce
        )
    }

    @Test func defaultsMatchTheSpec() throws {
        let settings = try FollowRig().follow.settings
        #expect(settings.announce == .both)
        #expect(settings.timing == .afterAlertLevel)
        #expect(settings.oldReadingShows == .resetTimer)
    }

    @Test func theChoiceIsSavedOnTheDevice() async throws {
        let rig = try FollowRig()
        await rig.follow.change(Self.other).value
        rig.relaunch()
        #expect(rig.follow.settings == Self.other)
        await rig.follow.forget()
        rig.relaunch()
        #expect(rig.follow.settings == Self.other)
    }

    @Test(arguments: [
        (#"{"announce":"siren","timing":"everyReset","oldReadingShows":"readingTime"}"#, FollowSettings(timing: .everyReset, oldReadingShows: .readingTime)),
        (#"{"announce":"liveActivity","timing":"never","oldReadingShows":"readingTime"}"#, FollowSettings(announce: .liveActivity, oldReadingShows: .readingTime)),
        (#"{"announce":"liveActivity","timing":"everyReset","oldReadingShows":7}"#, FollowSettings(announce: .liveActivity, timing: .everyReset)),
        (#"{"announce":"notification"}"#, FollowSettings(announce: .notification)),
        ("{}", FollowSettings()), ("not JSON", FollowSettings()),
    ])
    func unknownSavedValueFallsBackToTheDefault(_ saved: String, _ expected: FollowSettings) throws {
        let rig = try FollowRig()
        rig.defaults.set(Data(saved.utf8), forKey: Self.key)
        rig.relaunch()
        #expect(rig.follow.settings == expected)
    }

    @Test func oldReadingChoiceUpdatesTheActivity() async throws {
        let rig = try await following("claude")
        #expect(rig.client.published.map(\.oldReadingShows) == [.resetTimer])

        await rig.follow.change(FollowSettings(oldReadingShows: .readingTime)).value
        #expect(rig.client.updates.map(\.oldReadingShows) == [.readingTime])
        #expect(rig.client.running.map(\.state.used) == [["claude": 20]])

        rig.advance(300)
        try rig.publish(["claude": 40])
        await rig.repository.refresh()
        #expect(rig.client.updates.last?.used == ["claude": 40])
        #expect(rig.client.updates.last?.oldReadingShows == .readingTime)

        await rig.follow.change(FollowSettings()).value
        #expect(rig.client.updates.last?.oldReadingShows == .resetTimer)
    }

    @Test func theSmallViewChangesOnlyWithOneProvider() async throws {
        let rig = try await following("claude", "codex")
        await rig.follow.change(FollowSettings(oldReadingShows: .readingTime)).value
        #expect(rig.client.updates.isEmpty)

        #expect(await rig.start("claude") == .started)
        #expect(rig.client.running.map(\.state.oldReadingShows) == [.readingTime])
        #expect(await rig.start("claude", "codex") == .started)
        #expect(rig.client.running.map(\.state.oldReadingShows) == [.resetTimer])
    }

    @Test func aRowHeldBackDoesNotCountAsOneProvider() async throws {
        let rig = try await following("claude", "codex")
        await rig.follow.change(FollowSettings(oldReadingShows: .readingTime)).value
        rig.setPatience(.zero)
        let gate = Gate()
        rig.account.holdNextAnswer(at: gate)
        rig.advance(300)
        try rig.publish(["claude": 40], failed: ["codex"])
        let refresh = Task { await rig.repository.refresh() }
        await eventually { rig.client.updates.last?.providers == ["claude"] }
        #expect(rig.client.updates.last?.providers == ["claude"])
        #expect(rig.client.updates.last?.oldReadingShows == .resetTimer)
        let held = rig.client.updates.count
        await rig.follow.change(FollowSettings(announce: .notification, oldReadingShows: .readingTime)).value
        #expect(rig.client.updates.count == held)
        await gate.open()
        _ = await refresh.value
        #expect(rig.client.updates.last?.providers == ["claude", "codex"])
    }

    @Test func aChangeWithoutFollowingStartsNothing() async throws {
        let rig = try FollowRig()
        await rig.follow.change(Self.other).value
        #expect(rig.client.published.isEmpty)
        #expect(rig.follow.status == .off)
        #expect(rig.account.lookupCount == 0)
    }

    @Test func theSampleHasItsOwnSettings() async throws {
        let rig = try ReturnRig()
        try await rig.follow("claude")
        let added = rig.center.added.count
        rig.mode.start()
        #expect(await rig.mode.startFollowing(FollowChoice(["claude"])) == .started)
        await rig.mode.sampleFollow.change(Self.other).value

        #expect(rig.rig.client.updates.map(\.oldReadingShows) == [.readingTime])
        #expect(rig.rig.follow.settings == FollowSettings())
        #expect(rig.center.added.count == added)
        #expect(rig.center.pending == [ReturnRig.item()])
        #expect(rig.rig.defaults.data(forKey: Self.key) == nil)
    }

    @Test(.comparesWithEnglish) func theNoteSaysWhatHappensWithoutAnActivity() {
        let notification = "The Live Activity can only be planned while Nisab is open. Otherwise you get the notification."
        #expect(FollowSettings().note(canNotify: true) == notification)
        #expect(FollowSettings(announce: .notification).note(canNotify: true) == nil)
        #expect(FollowSettings(announce: .liveActivity).note(canNotify: true)
            == "The Live Activity can only be planned while Nisab is open. Otherwise you get the normal reset alert.")
        #expect(FollowSettings(announce: .liveActivity, timing: .everyReset).note(canNotify: true) == notification)
    }

    @Test(.comparesWithEnglish, arguments: [ReturnTiming.afterAlertLevel, .everyReset])
    func withoutNotificationsTheNoteDoesNotPromiseOne(_ timing: ReturnTiming) {
        #expect(FollowSettings(announce: .both, timing: timing).note(canNotify: false) == nil)
        #expect(FollowSettings(announce: .notification, timing: timing).note(canNotify: false) == nil)
        #expect(FollowSettings(announce: .liveActivity, timing: timing).note(canNotify: false)
            == "The Live Activity can only be planned while Nisab is open. Otherwise you won’t be told.")
    }

    @Test func onlyAnnouncementsThatNeedNotificationsAreMissedWithoutThem() throws {
        #expect(try updates(.both, permission: .denied).returnText != nil)
        #expect(try updates(.notification, permission: .denied).returnText != nil)
        #expect(try updates(.liveActivity, permission: .denied).returnText == nil)
        #expect(try updates(.liveActivity, permission: .granted).returnText == nil)
    }

    @Test func whoNeverFollowsKeepsTodaysBehaviour() async throws {
        let rig = try FollowRig()
        try rig.publish(["claude": 85])
        let store = FakeAlertStore()
        let registered = CallCounter()
        let unregistered = CallCounter()
        let registrar = PushRegistrar(
            store: store, account: { "A" }, registerForRemoteNotifications: { registered.count += 1 },
            unregisterForRemoteNotifications: { unregistered.count += 1 }
        )
        let permission = NotificationPermission(client: FakeNotificationCenter(status: .denied)) { await registrar.register() }
        FollowRegistration(registrar: registrar, permission: permission, defaults: rig.defaults).connect(to: rig.follow)
        let scheduler = FakeRefreshScheduler()
        let refresh = FollowRefresh(scheduler: scheduler, follow: rig.follow, defaults: rig.defaults, now: { rig.now })
        refresh.connect()
        let center = FakeReturnCenter()
        let mode = rig.mode(permission: permission, followRefresh: refresh) { live in
            let returns = ReturnScheduler(center: center, activities: rig.client, session: live, defaults: rig.defaults, isActive: { true }, now: { rig.now })
            returns.connect()
            return returns
        }
        let delegate = AppDelegate()
        delegate.settingsDefaults = rig.defaults
        delegate.scheduler = ResetFallbackScheduler(center: FakeFallbackCenter(), defaults: rig.defaults, now: { MainActor.assumeIsolated { rig.now } })
        DelegateWiring(demoMode: mode, setupProgress: SetupProgress(defaults: rig.defaults)).launch(delegate)

        await mode.appBecameActive()
        await rig.repository.refresh()
        _ = await AppDelegateBackgroundTests.deliver(ReturnRig.alertPayload(.sessionThreshold, firedAt: rig.now), to: delegate)
        let fetches = rig.cloud.fetchCount
        let task = scheduler.launch()
        #expect(await task.result() == true)

        #expect(rig.cloud.fetchCount == fetches)
        #expect(registered.count == 0)
        #expect(unregistered.count == 0)
        #expect(store.subscriptionSaveAttempts == 0)
        #expect(scheduler.submissions.isEmpty)
        #expect(center.added.isEmpty)
        #expect(center.removed.isEmpty)
        #expect(rig.client.published.isEmpty)
        #expect(rig.client.scheduled.isEmpty)
        #expect(rig.account.lookupCount == 0)
        #expect(rig.defaults.dictionaryRepresentation().keys.filter { $0.hasPrefix("follow.") }.isEmpty)
    }
}
