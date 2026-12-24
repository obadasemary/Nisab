import CloudKit
import Foundation

public enum CloudRecordError: Error, Equatable, LocalizedError {
    case schemaVersion(Int)
    case missingField(String)

    public var errorDescription: String? {
        switch self {
        case .schemaVersion:
            String(localized: LocalizedStringResource(
                "Update Nisab on this device to read data from this Mac.", locale: DisplayLocale.current, bundle: .core
            ))
        case .missingField(let name):
            String(localized: LocalizedStringResource(
                "The data from the Mac is missing \(name).", locale: DisplayLocale.current, bundle: .core, comment: "The name of a data field, always in English"
            ))
        }
    }
}

public enum CloudRecords {
    public static let container = "iCloud.com.SamuraiStudios.Nisab"
    public static let schemaVersion = 1

    public enum Snapshot {
        public static let type = "Snapshot"
        public static let recordName = "snapshot-latest"
    }

    public enum Heartbeat {
        public static let type = "Heartbeat"
        public static let recordName = "heartbeat"
    }

    public enum History {
        public static let type = "SnapshotHistory"
    }

    public static func record(_ s: UsageSnapshot) -> CKRecord {
        let r = CKRecord(recordType: Snapshot.type, recordID: CKRecord.ID(recordName: Snapshot.recordName))
        r["generatedAt"] = s.generatedAt
        r["cliVersion"] = s.cliVersion
        r["schemaVersion"] = schemaVersion
        r["usageJSON"] = String(bytes: s.usageJSON, encoding: .utf8) ?? ""
        r["macName"] = s.macName
        return r
    }

    public static func snapshot(from r: CKRecord) throws -> UsageSnapshot {
        let version = try field("schemaVersion", in: r, as: Int.self)
        guard version <= schemaVersion else { throw CloudRecordError.schemaVersion(version) }
        return try UsageSnapshot(
            generatedAt: field("generatedAt", in: r, as: Date.self),
            cliVersion: field("cliVersion", in: r, as: String.self),
            macName: field("macName", in: r, as: String.self),
            usageJSON: Data(field("usageJSON", in: r, as: String.self).utf8)
        )
    }

    public static func record(_ h: NisabCore.Heartbeat) -> CKRecord {
        let r = CKRecord(recordType: Heartbeat.type, recordID: CKRecord.ID(recordName: Heartbeat.recordName))
        r["lastSeenAt"] = h.lastSeenAt
        r["macName"] = h.macName
        r["helperVersion"] = h.helperVersion
        r["lastError"] = h.lastError
        r["cliVersion"] = h.cliVersion
        r["previousCliVersion"] = h.previousCliVersion
        r["cliUpdatedAt"] = h.cliUpdatedAt
        r["compatibility"] = h.compatibility?.rawValue
        r["compatibilityIssues"] = h.compatibilityIssues.isEmpty ? nil : h.compatibilityIssues
        return r
    }

    public static func heartbeat(from r: CKRecord) throws -> NisabCore.Heartbeat {
        try NisabCore.Heartbeat(
            lastSeenAt: field("lastSeenAt", in: r, as: Date.self),
            macName: field("macName", in: r, as: String.self),
            helperVersion: field("helperVersion", in: r, as: String.self),
            lastError: r["lastError"] as? String,
            cliVersion: r["cliVersion"] as? String,
            previousCliVersion: r["previousCliVersion"] as? String,
            cliUpdatedAt: r["cliUpdatedAt"] as? Date,
            compatibility: (r["compatibility"] as? String).flatMap(CompatibilityVerdict.init(rawValue:)),
            compatibilityIssues: r["compatibilityIssues"] as? [String] ?? []
        )
    }

    public static func record(_ p: HistoryPoint) -> CKRecord {
        let r = CKRecord(recordType: History.type, recordID: CKRecord.ID(recordName: p.recordName))
        r["capturedAt"] = p.capturedAt
        r["provider"] = p.provider
        r["sessionUsed"] = p.sessionUsed
        r["weeklyUsed"] = p.weeklyUsed
        r["extraUsed"] = p.extraUsed.isEmpty ? nil : p.extraUsed
        r["sessionResetsAt"] = p.sessionResetsAt
        r["weeklyResetsAt"] = p.weeklyResetsAt
        r["paceDelta"] = p.paceDelta
        return r
    }

    private static func field<Value>(_ name: String, in r: CKRecord, as type: Value.Type) throws -> Value {
        guard let value = r[name] as? Value else { throw CloudRecordError.missingField(name) }
        return value
    }
}
