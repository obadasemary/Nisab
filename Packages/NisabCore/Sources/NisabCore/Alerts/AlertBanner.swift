import Foundation
import UserNotifications

public enum AlertBanner {
    public enum Outcome: String, Sendable { case rewritten, english, noProvider, unknownText }

    public static func make(from original: UNNotificationContent, locale: Locale = DisplayLocale.current) -> (content: UNNotificationContent, outcome: Outcome) {
        guard locale.language.languageCode != .english else { return (original, .english) }
        guard let provider = AlertSubscription.provider(fromUserInfo: original.userInfo) else { return (original, .noProvider) }
        let text = wireText(of: original)
        guard let message = AlertMessage(provider: provider, title: text.title, body: text.body),
              let content = original.mutableCopy() as? UNMutableNotificationContent
        else { return (original, .unknownText) }
        content.title = message.title(locale: locale)
        content.body = message.body(locale: locale)
        return (content, .rewritten)
    }

    private static func wireText(of content: UNNotificationContent) -> (title: String, body: String) {
        let alert = (content.userInfo["aps"] as? [String: Any])?["alert"] as? [String: Any]
        guard let title = (alert?["title-loc-args"] as? [Any])?.first as? String,
              let body = (alert?["loc-args"] as? [Any])?.first as? String
        else { return (content.title, content.body) }
        return (title, body)
    }
}
