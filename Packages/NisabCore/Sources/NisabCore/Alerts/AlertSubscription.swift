import CloudKit
import Foundation

public enum AlertSubscription {
    public static let id = "alert-created"
    public static let titleKey = "ALERT_TITLE"
    public static let bodyKey = "ALERT_BODY"

    public static func make() -> CKQuerySubscription {
        let subscription = CKQuerySubscription(
            recordType: CloudRecords.Alert.type,
            predicate: NSPredicate(value: true),
            subscriptionID: id,
            options: .firesOnRecordCreation
        )
        let info = CKSubscription.NotificationInfo()
        info.titleLocalizationKey = titleKey
        info.titleLocalizationArgs = ["title"]
        info.alertLocalizationKey = bodyKey
        info.alertLocalizationArgs = ["body"]
        info.soundName = "default"
        info.shouldSendContentAvailable = true
        info.shouldSendMutableContent = true
        info.desiredKeys = ["provider", "windowResetsAt", "firedAt"]
        subscription.notificationInfo = info
        return subscription
    }

    public static func provider(fromRecordName name: String) -> String? {
        let prefix = CloudRecords.Alert.prefix
        guard name.hasPrefix(prefix) else { return nil }
        let provider = name.dropFirst(prefix.count).prefix { $0 != "." }
        return provider.isEmpty ? nil : String(provider)
    }

    public static func provider(fromUserInfo userInfo: [AnyHashable: Any]) -> String? {
        guard let notification = CKNotification(fromRemoteNotificationDictionary: userInfo) as? CKQueryNotification else {
            guard let provider = userInfo["provider"] as? String, !provider.isEmpty else { return nil }
            return provider
        }
        return provider(from: notification)
    }

    private static func provider(from notification: CKQueryNotification) -> String? {
        if let provider = notification.recordFields?["provider"] as? String, !provider.isEmpty {
            return provider
        }
        guard let recordName = notification.recordID?.recordName else { return nil }
        return provider(fromRecordName: recordName)
    }
}
