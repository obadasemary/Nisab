import CloudKit
import Foundation

extension CloudRecords {
    public enum AlertSettings {
        public static let type = "AlertSettings"
        public static let recordName = "alert-settings"
    }

    public enum AlertState {
        public static let type = "AlertState"
        public static let prefix = "state-"
    }

    public enum Alert {
        public static let type = "Alert"
        public static let prefix = "alert-"
    }

    public static func record(_ s: NisabCore.AlertSettings) -> CKRecord {
        let c = s.clamped()
        let r = CKRecord(recordType: AlertSettings.type, recordID: CKRecord.ID(recordName: AlertSettings.recordName))
        r["weeklyDeficitEnabled"] = Int64(c.weeklyDeficitEnabled ? 1 : 0)
        r["weeklyDeficitPoints"] = Int64(c.weeklyDeficitPoints)
        r["runsOutEnabled"] = Int64(c.runsOutEnabled ? 1 : 0)
        r["runsOutLeadHours"] = Int64(c.runsOutLeadHours)
        r["sessionThresholds"] = c.sessionThresholds.map(Int64.init)
        r["sessionResetEnabled"] = Int64(c.sessionResetEnabled ? 1 : 0)
        r["disabledProviders"] = c.disabledProviders
        r["updatedAt"] = c.updatedAt
        if let zone = c.quietTimeZone {
            r["quietHoursEnabled"] = Int64(c.quietHoursEnabled ? 1 : 0)
            r["quietStartMinute"] = Int64(c.quietStartMinute)
            r["quietEndMinute"] = Int64(c.quietEndMinute)
            r["quietTimeZone"] = zone
        }
        return r
    }

    public static func alertSettings(from r: CKRecord) -> NisabCore.AlertSettings {
        let d = NisabCore.AlertSettings.defaults
        func int(_ name: String) -> Int? {
            (r[name] as? Int64).map(Int.init) ?? (r[name] as? Int)
        }
        func flag(_ name: String, default fallback: Bool) -> Bool {
            int(name).map { $0 != 0 } ?? fallback
        }
        let thresholds: [Int] = (r["sessionThresholds"] as? [Int64])?.map(Int.init)
            ?? (r["sessionThresholds"] as? [Int])
            ?? []
        return NisabCore.AlertSettings(
            weeklyDeficitEnabled: flag("weeklyDeficitEnabled", default: d.weeklyDeficitEnabled),
            weeklyDeficitPoints: int("weeklyDeficitPoints") ?? d.weeklyDeficitPoints,
            runsOutEnabled: flag("runsOutEnabled", default: d.runsOutEnabled),
            runsOutLeadHours: int("runsOutLeadHours") ?? d.runsOutLeadHours,
            sessionThresholds: thresholds,
            sessionResetEnabled: flag("sessionResetEnabled", default: d.sessionResetEnabled),
            disabledProviders: r["disabledProviders"] as? [String] ?? [],
            updatedAt: r["updatedAt"] as? Date,
            quietHoursEnabled: flag("quietHoursEnabled", default: d.quietHoursEnabled),
            quietStartMinute: int("quietStartMinute") ?? d.quietStartMinute,
            quietEndMinute: int("quietEndMinute") ?? d.quietEndMinute,
            quietTimeZone: r["quietTimeZone"] as? String
        ).clamped()
    }

    public static func record(_ e: AlertEvent) -> CKRecord {
        let r = CKRecord(recordType: Alert.type, recordID: CKRecord.ID(recordName: Alert.prefix + e.key))
        r["firedAt"] = e.firedAt
        r["provider"] = e.provider
        r["kind"] = e.kind.rawValue
        r["threshold"] = e.threshold
        r["title"] = e.title
        r["body"] = e.body
        r["windowResetsAt"] = e.windowResetsAt
        return r
    }

    public static func stateRecord(key: String, firedAt: Date) -> CKRecord {
        let r = CKRecord(recordType: AlertState.type, recordID: CKRecord.ID(recordName: AlertState.prefix + key))
        r["key"] = key
        r["firedAt"] = firedAt
        return r
    }

    public static func alertEvent(from r: CKRecord) throws -> AlertEvent {
        guard let kind = (r["kind"] as? String).flatMap(AlertRule.init(rawValue:)) else {
            throw CloudRecordError.missingField("kind")
        }
        return try AlertEvent(
            key: String(r.recordID.recordName.dropFirst(Alert.prefix.count)),
            firedAt: alertField("firedAt", in: r, as: Date.self),
            provider: alertField("provider", in: r, as: String.self),
            kind: kind,
            threshold: alertField("threshold", in: r, as: Double.self),
            title: alertField("title", in: r, as: String.self),
            body: alertField("body", in: r, as: String.self),
            windowResetsAt: r["windowResetsAt"] as? Date
        )
    }

    private static func alertField<Value>(_ name: String, in r: CKRecord, as type: Value.Type) throws -> Value {
        guard let value = r[name] as? Value else { throw CloudRecordError.missingField(name) }
        return value
    }
}
