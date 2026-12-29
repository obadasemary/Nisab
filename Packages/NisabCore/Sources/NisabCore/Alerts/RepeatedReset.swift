import CloudKit
import Foundation
import UserNotifications

public enum RepeatedReset {
    public static func quiet(_ content: UNNotificationContent, announced: AnnouncedReturns, now: Date) -> UNNotificationContent {
        guard matches(content.userInfo, announced: announced, now: now),
              let quiet = content.mutableCopy() as? UNMutableNotificationContent
        else { return content }
        quiet.sound = nil
        quiet.interruptionLevel = .passive
        return quiet
    }

    public static func matches(_ userInfo: [AnyHashable: Any], announced: AnnouncedReturns, now: Date) -> Bool {
        guard !announced.entries.isEmpty,
              let alert = CKNotification(fromRemoteNotificationDictionary: userInfo) as? CKQueryNotification,
              let provider = AlertSubscription.provider(fromUserInfo: userInfo),
              let recordName = alert.recordID?.recordName, recordName.hasPrefix(CloudRecords.Alert.prefix)
        else { return false }
        return announced.contains(
            provider: provider, alertKey: String(recordName.dropFirst(CloudRecords.Alert.prefix.count)),
            resetsAt: PushDate.parse(alert.recordFields?["windowResetsAt"]), now: now
        )
    }
}

public enum PushDate {
    private static let millisecondThreshold: Double = 1e11

    public static func parse(_ value: Any?) -> Date? {
        if let date = value as? Date { return date }
        guard let seconds = (value as? NSNumber)?.doubleValue else { return nil }
        return Date(timeIntervalSince1970: seconds > millisecondThreshold ? seconds / 1000 : seconds)
    }
}
