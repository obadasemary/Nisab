import Foundation
import Testing
@testable import NisabCore

struct FollowNoticeTests {
    private static let weeklyOnly = FollowFixture.usage("cursor", primary: FollowFixture.week(30, minutes: 43_200), secondary: nil)
    private static let usages = [FollowFixture.usage("claude"), FollowFixture.usage("codex"), weeklyOnly]
    private static let nothingOn = AlertSettings(
        weeklyDeficitEnabled: false, runsOutEnabled: false, sessionThresholds: [], sessionResetEnabled: false
    )

    private func notice(
        _ providers: [String] = ["claude"], usages: [ProviderUsage] = usages, settings: AlertSettings? = .defaults, canNotify: Bool = true,
        refreshes: Bool = true
    ) -> FollowNotice {
        FollowNotice.make(
            choice: FollowChoice(providers), usages: usages, settings: settings, canNotify: canNotify, canRefreshInBackground: refreshes
        )
    }

    @Test func nothingLimitsTheUpdates() {
        #expect(notice() == .normal)
    }

    @Test func notificationsOffComesFirst() {
        #expect(notice(settings: Self.nothingOn, canNotify: false, refreshes: false) == .notificationsOff)
    }

    @Test func everyKindOfAlertIsOff() {
        #expect(notice(settings: Self.nothingOn) == .alertsOff)
        #expect(notice(settings: Self.nothingOn, refreshes: false) == .alertsOff)
    }

    @Test(arguments: [
        AlertSettings(weeklyDeficitEnabled: true, runsOutEnabled: false, sessionThresholds: [], sessionResetEnabled: false),
        AlertSettings(weeklyDeficitEnabled: false, runsOutEnabled: true, sessionThresholds: [], sessionResetEnabled: false),
        AlertSettings(weeklyDeficitEnabled: false, runsOutEnabled: false, sessionThresholds: [90], sessionResetEnabled: false),
        AlertSettings(weeklyDeficitEnabled: false, runsOutEnabled: false, sessionThresholds: [], sessionResetEnabled: true),
    ])
    func oneKindOfAlertIsEnough(_ settings: AlertSettings) {
        #expect(notice(settings: settings) == .normal)
    }

    @Test func everyProviderIsOff() {
        let settings = AlertSettings(disabledProviders: ["claude", "codex", "cursor"])
        #expect(notice(settings: settings) == .alertsOff)
    }

    @Test func aProviderThatIsNotFollowedStillUpdatesTheOthers() {
        let settings = AlertSettings(disabledProviders: ["claude", "cursor"])
        #expect(notice(["claude", "cursor"], settings: settings) == .providersOff(["claude", "cursor"]))
    }

    @Test func alertsThatNoProviderHasDoNotCount() {
        let sessionsOnly = AlertSettings(weeklyDeficitEnabled: false, runsOutEnabled: false)
        #expect(notice(["cursor"], usages: [Self.weeklyOnly], settings: sessionsOnly) == .alertsOff)
        #expect(notice(["cursor"], settings: sessionsOnly) == .normal)
        let weeklyAlertsOnly = AlertSettings(sessionThresholds: [], sessionResetEnabled: false)
        #expect(notice(["cursor"], usages: [Self.weeklyOnly], settings: weeklyAlertsOnly) == .normal)
    }

    @Test func aProviderWithAnErrorMayStillAlert() {
        let failed = FollowFixture.usage("claude", primary: nil, secondary: nil, error: "Timed out")
        #expect(notice(usages: [failed]) == .normal)
        #expect(notice(usages: [failed], settings: AlertSettings(disabledProviders: ["claude"])) == .alertsOff)
    }

    @Test(arguments: 1...5)
    func namesOnlyTheChosenProvidersThatAreOff(_ count: Int) {
        let all = ["claude", "codex", "cursor", "gemini", "antigravity"]
        let chosen = Array(all.prefix(count))
        let usages = (all + ["copilot"]).map { FollowFixture.usage($0) }
        let settings = AlertSettings(disabledProviders: ["copilot", chosen[count - 1]])
        #expect(notice(chosen, usages: usages, settings: settings) == .providersOff([chosen[count - 1]]))
    }

    @Test func aProviderThatIsOffAndNotChosenIsNotNamed() {
        #expect(notice(["claude"], settings: AlertSettings(disabledProviders: ["codex"])) == .normal)
    }

    @Test func backgroundRefreshOffComesBeforeProviders() {
        #expect(notice(refreshes: false) == .backgroundRefreshOff)
        #expect(notice(settings: AlertSettings(disabledProviders: ["claude"]), refreshes: false) == .backgroundRefreshOff)
    }

    @Test func unknownSettingsClaimNothing() {
        #expect(notice(settings: nil) == .normal)
        #expect(notice(settings: nil, canNotify: false) == .notificationsOff)
    }

    @Test func noReadingClaimsNothingAboutTheProviders() {
        #expect(notice(usages: []) == .normal)
        #expect(notice(usages: [], settings: Self.nothingOn) == .alertsOff)
    }

    @Test func quietHoursCountOnlyWhenTheyLast() {
        #expect(!AlertSettings.defaults.hasQuietHours)
        #expect(AlertSettings(quietHoursEnabled: true).hasQuietHours)
        #expect(!AlertSettings(quietHoursEnabled: true, quietStartMinute: 60, quietEndMinute: 60).hasQuietHours)
    }
}
