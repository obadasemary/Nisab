import NisabCore
import OSLog
import UserNotifications

final class NotificationService: UNNotificationServiceExtension {
    private static let logger = Logger(subsystem: "com.SamuraiStudios.Nisab", category: "push")

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        let bundleLanguage = Bundle.main.preferredLocalizations.first
        let locale = SavedLanguage.locale(in: UserDefaults(suiteName: SavedLanguage.appGroup), bundleLanguage: bundleLanguage)
        let banner = AlertBanner.make(from: request.content, locale: locale)
        let language = locale.language.languageCode?.identifier ?? "none"
        Self.logger.notice(
            """
            alert banner: \(banner.outcome.rawValue, privacy: .public), language \(language, privacy: .public), \
            extension \(bundleLanguage ?? "none", privacy: .public)
            """
        )
        contentHandler(banner.content)
    }
}
