import Foundation
import NisabCore

struct FollowUpdates: Equatable {
    enum Action: Equatable { case openSettings, openNotificationSettings, askForNotifications, openAlerts }

    let notice: FollowNotice
    let action: Action
    private let isQuietSometimes: Bool
    private let missesReturns: Bool

    init(
        choice: FollowChoice, snapshot: UsageSnapshot?, settings: AlertSettings?, permission: NotificationPermission.State, canRefreshInBackground: Bool,
        announce: FollowSettings.Announce = .both
    ) {
        notice = FollowNotice.make(
            choice: choice, usages: snapshot?.providers ?? [], settings: settings, canNotify: permission.mayNotify,
            canRefreshInBackground: canRefreshInBackground
        )
        action = switch notice {
        case .notificationsOff: permission == .notDetermined ? .askForNotifications : .openNotificationSettings
        case .backgroundRefreshOff: .openSettings
        case .alertsOff, .providersOff, .normal: .openAlerts
        }
        isQuietSometimes = settings?.hasQuietHours == true && notice != .alertsOff
        missesReturns = notice == .notificationsOff && announce != .liveActivity && ReturnPlan.canAnnounce(choice, usages: snapshot?.providers ?? [])
    }

    var isLimited: Bool { notice != .normal }

    var text: String {
        switch notice {
        case .notificationsOff:
            String(localized: "Notifications are off, so numbers may only update when you open Nisab.", locale: DisplayLocale.current)
        case .alertsOff:
            String(localized: "Alerts are off, so numbers may only update when you open Nisab.", locale: DisplayLocale.current)
        case .backgroundRefreshOff:
            String(
                localized: "Background App Refresh is off, so numbers may only update when you open Nisab.", locale: DisplayLocale.current,
                comment: "Background App Refresh is the name of the iOS setting"
            )
        case .providersOff(let providers):
            String(
                localized: "Alerts are off for \(Self.names(providers)), so numbers update less often.", locale: DisplayLocale.current,
                comment: "One or more AI providers, such as Claude and Codex"
            )
        case .normal:
            String(
                localized: "Numbers update with your alerts and when you open Nisab. Turn on more alert levels to update more often.",
                locale: DisplayLocale.current, comment: "Alert levels are the percentages in the Alerts tab"
            )
        }
    }

    var quietText: String? {
        guard isQuietSometimes else { return nil }
        return String(localized: "In quiet hours, numbers may only update when you open Nisab.", locale: DisplayLocale.current)
    }

    var returnText: String? {
        guard missesReturns else { return nil }
        return String(
            localized: "You won’t be told when a session should be back.", locale: DisplayLocale.current,
            comment: "Shown while notifications are off. A session is back when its limit resets"
        )
    }

    private static func names(_ providers: [String]) -> String {
        providers.map { ProviderCardModel.title(for: $0) }.formatted(.list(type: .and).locale(DisplayLocale.current))
    }
}
