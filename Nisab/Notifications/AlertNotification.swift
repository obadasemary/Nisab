import CloudKit
import NisabCore

struct AlertPush: Equatable, Sendable {
    let recordName: String
    let provider: String
    let kind: AlertRule?
    let windowResetsAt: Date?
    let threshold: Double?
    let firedAt: Date?
}

enum AlertNotification {
    private static let millisecondThreshold: Double = 1e11

    static func provider(from userInfo: [AnyHashable: Any]) -> String? {
        AlertSubscription.provider(fromUserInfo: userInfo)
    }

    static func push(from userInfo: [AnyHashable: Any]) -> AlertPush? {
        guard let notification = CKNotification(fromRemoteNotificationDictionary: userInfo) as? CKQueryNotification,
              let recordName = notification.recordID?.recordName,
              let provider = provider(from: userInfo)
        else { return nil }
        let fields = notification.recordFields ?? [:]
        let parsed = parsedKey(recordName)
        return AlertPush(
            recordName: recordName,
            provider: provider,
            kind: (fields["kind"] as? String).flatMap(AlertRule.init(rawValue:)) ?? parsed?.rule,
            windowResetsAt: date(fields["windowResetsAt"]),
            threshold: (fields["threshold"] as? NSNumber)?.doubleValue ?? parsed?.threshold.map(Double.init),
            firedAt: date(fields["firedAt"])
        )
    }

    private static func parsedKey(_ recordName: String) -> (rule: AlertRule, threshold: Int?)? {
        let prefix = CloudRecords.Alert.prefix
        guard recordName.hasPrefix(prefix) else { return nil }
        return AlertKey.parse(String(recordName.dropFirst(prefix.count)))
    }

    private static func date(_ value: Any?) -> Date? {
        if let date = value as? Date { return date }
        guard let seconds = (value as? NSNumber)?.doubleValue else { return nil }
        return Date(timeIntervalSince1970: seconds > millisecondThreshold ? seconds / 1000 : seconds)
    }
}
