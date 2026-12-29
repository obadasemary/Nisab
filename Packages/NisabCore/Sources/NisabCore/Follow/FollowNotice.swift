public enum FollowNotice: Equatable, Sendable {
    case notificationsOff, alertsOff, backgroundRefreshOff, providersOff([String]), normal

    public static func make(
        choice: FollowChoice, usages: [ProviderUsage], settings: AlertSettings?, canNotify: Bool, canRefreshInBackground: Bool
    ) -> FollowNotice {
        guard canNotify else { return .notificationsOff }
        if let settings, !canAnyAlert(usages, settings: settings) { return .alertsOff }
        guard canRefreshInBackground else { return .backgroundRefreshOff }
        let off = choice.providers.filter { settings?.isEnabled(provider: $0) == false }
        return off.isEmpty ? .normal : .providersOff(off)
    }

    private static func canAnyAlert(_ usages: [ProviderUsage], settings: AlertSettings) -> Bool {
        guard !usages.isEmpty else { return settings.alertsOnSessions || settings.alertsOnLongWindows }
        return usages.contains { AlertRules.canAlert($0, settings: settings) }
    }
}
