import CloudKit
import Foundation

public enum CostRecordError: Error, Equatable, LocalizedError {
    case unreadableAsset

    public var errorDescription: String? {
        String(localized: LocalizedStringResource(
            "The cost data from the Mac could not be read.", locale: DisplayLocale.current, bundle: .core
        ))
    }
}

extension CloudRecords {
    public enum CostHistory {
        public static let type = "CostHistory"

        public static func recordName(provider: String) -> String {
            "cost-\(provider)"
        }
    }

    public static func writeCostAsset(_ history: NisabCore.CostHistory, in directory: URL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("cost-\(history.provider)-\(UUID().uuidString).json.gz")
        try Gzip.compress(history.encoded()).write(to: url, options: .atomic)
        return url
    }

    public static func record(_ history: NisabCore.CostHistory, assetURL: URL) -> CKRecord {
        let record = CKRecord(
            recordType: CostHistory.type,
            recordID: CKRecord.ID(recordName: CostHistory.recordName(provider: history.provider))
        )
        record["provider"] = history.provider
        record["updatedAt"] = history.capturedAt
        record["days"] = history.cost.historyDays ?? 365
        record["schemaVersion"] = NisabCore.CostHistory.currentSchemaVersion
        record["costJSON"] = CKAsset(fileURL: assetURL)
        return record
    }

    public static func costHistory(from record: CKRecord) throws -> NisabCore.CostHistory {
        guard let version = record["schemaVersion"] as? Int else { throw CloudRecordError.missingField("schemaVersion") }
        guard version <= NisabCore.CostHistory.currentSchemaVersion else { throw CloudRecordError.schemaVersion(version) }
        guard let asset = record["costJSON"] as? CKAsset, let url = asset.fileURL else {
            throw CloudRecordError.missingField("costJSON")
        }
        do {
            let history = try NisabCore.CostHistory.decode(Gzip.decompress(Data(contentsOf: url)))
            guard history.schemaVersion <= NisabCore.CostHistory.currentSchemaVersion else {
                throw CostRecordError.unreadableAsset
            }
            return history
        } catch {
            throw CostRecordError.unreadableAsset
        }
    }
}
