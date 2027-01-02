import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor
struct FollowUpdatesTests {
    private static let everythingOff = AlertSettings(
        weeklyDeficitEnabled: false, runsOutEnabled: false, sessionThresholds: [], sessionResetEnabled: false
    )

    private func updates(
        _ providers: [String] = ["claude"], settings: AlertSettings? = .defaults, permission: NotificationPermission.State = .granted,
        refreshes: Bool = true
    ) throws -> FollowUpdates {
        let used = ["claude": 20.0, "codex": 30, "cursor": 40]
        let snapshot = try FollowRig.snapshot(used, at: FollowRig.start, resetsAt: FollowRig.start + 7_200)
        return FollowUpdates(
            choice: FollowChoice(providers), snapshot: snapshot, settings: settings, permission: permission, canRefreshInBackground: refreshes
        )
    }

    @Test(.comparesWithEnglish) func normalUpdatesPointToTheAlerts() throws {
        let updates = try updates()
        #expect(updates.text == "Numbers update with your alerts and when you open Nisab. Turn on more alert levels to update more often.")
        #expect(updates.action == .openAlerts)
        #expect(updates.quietText == nil)
        #expect(!updates.isLimited)
    }

    @Test(.comparesWithEnglish) func deniedNotificationsPointToSettings() throws {
        let updates = try updates(permission: .denied)
        #expect(updates.text == "Notifications are off, so numbers may only update when you open Nisab.")
        #expect(updates.action == .openNotificationSettings)
        #expect(updates.isLimited)
    }

    @Test(.comparesWithEnglish) func notificationsThatWereNeverAskedForCanBeTurnedOnHere() throws {
        let updates = try updates(permission: .notDetermined)
        #expect(updates.text == "Notifications are off, so numbers may only update when you open Nisab.")
        #expect(updates.action == .askForNotifications)
    }

    @Test func anUnknownPermissionClaimsNothing() throws {
        #expect(try updates(permission: .unknown).notice == .normal)
    }

    @Test(.comparesWithEnglish) func allAlertsOffPointToTheAlerts() throws {
        let updates = try updates(settings: Self.everythingOff)
        #expect(updates.text == "Alerts are off, so numbers may only update when you open Nisab.")
        #expect(updates.action == .openAlerts)
    }

    @Test(.comparesWithEnglish) func backgroundAppRefreshOffPointsToSettings() throws {
        let updates = try updates(refreshes: false)
        #expect(updates.text == "Background App Refresh is off, so numbers may only update when you open Nisab.")
        #expect(updates.action == .openSettings)
    }

    @Test(.comparesWithEnglish) func providersThatAreOffAreNamed() throws {
        let one = try updates(["claude", "codex"], settings: AlertSettings(disabledProviders: ["codex"]))
        #expect(one.text == "Alerts are off for Codex, so numbers update less often.")
        #expect(one.action == .openAlerts)
        let two = try updates(["claude", "codex"], settings: AlertSettings(disabledProviders: ["codex", "claude"]))
        #expect(two.text == "Alerts are off for Claude and Codex, so numbers update less often.")
    }

    @Test(.comparesWithEnglish, arguments: [NotificationPermission.State.denied, .notDetermined])
    func notificationsThatAreOffAlsoMeanNoReturn(_ permission: NotificationPermission.State) throws {
        #expect(try updates(permission: permission).returnText == "You won’t be told when a session should be back.")
        #expect(try updates(["gemini"], permission: permission).returnText == nil)
    }

    @Test func theReturnIsOnlyMentionedWhileNotificationsAreOff() throws {
        #expect(try updates().returnText == nil)
        #expect(try updates(permission: .unknown).returnText == nil)
        #expect(try updates(settings: Self.everythingOff).returnText == nil)
        #expect(try updates(refreshes: false).returnText == nil)
    }

    @Test(.comparesWithEnglish) func quietHoursAddALine() throws {
        let quiet = AlertSettings(quietHoursEnabled: true)
        let line = "In quiet hours, numbers may only update when you open Nisab."
        #expect(try updates(settings: quiet).quietText == line)
        #expect(try updates(settings: quiet, permission: .denied).quietText == line)
        #expect(try updates(settings: quiet, refreshes: false).quietText == line)
        #expect(try updates(settings: nil).quietText == nil)
    }

    @Test func quietHoursAddNothingWhenAllAlertsAreOff() throws {
        var settings = Self.everythingOff
        settings.quietHoursEnabled = true
        #expect(try updates(settings: settings).quietText == nil)
    }

    @Test func theSheetReadsTheRealAccountAndSaysNothingInDemo() async throws {
        let rig = try FollowRig()
        try rig.publish(["claude": 20, "codex": 30])
        rig.alertStore.settingsRecordToReturn = CloudRecords.record(AlertSettings(disabledProviders: ["codex"], updatedAt: rig.now))
        let mode = rig.mode()
        let choice = FollowChoice(["codex"])
        #expect(mode.followUpdates(for: choice, canRefreshInBackground: true)?.notice == .normal)

        await rig.repository.refresh()
        await mode.live.alerts.refresh()

        #expect(mode.followUpdates(for: choice, canRefreshInBackground: true)?.notice == .providersOff(["codex"]))
        #expect(mode.followUpdates(for: choice, canRefreshInBackground: false)?.notice == .backgroundRefreshOff)
        mode.start()
        #expect(mode.followUpdates(for: choice, canRefreshInBackground: true) == nil)
        mode.stop()
        rig.client.allow(false)
        await rig.follow.resume()
        #expect(mode.followUpdates(for: choice, canRefreshInBackground: true) == nil)
    }

    @Test func openingTheAlertsShowsTheirList() {
        let router = AppRouter()
        router.open(provider: "claude")
        router.selection = .limits

        router.openAlerts()

        #expect(router.selection == .alerts)
        #expect(router.alertsPath.isEmpty)
    }
}
