import CloudKit
import Foundation

public struct RemoteRequest: Sendable, Equatable {
    public let id: String
    public let sentAt: Date

    public init(id: String, sentAt: Date) {
        self.id = id
        self.sentAt = sentAt
    }
}

public struct RemoteMac: Sendable, Equatable {
    public let id: String
    public let name: String
    public let helperVersion: String
    public let allowsSync: Bool
    public let lastRequestID: String?
    public let updatedAt: Date

    public init(id: String, name: String, helperVersion: String, allowsSync: Bool, lastRequestID: String?, updatedAt: Date) {
        self.id = id
        self.name = name
        self.helperVersion = helperVersion
        self.allowsSync = allowsSync
        self.lastRequestID = lastRequestID
        self.updatedAt = updatedAt
    }
}

public struct RemoteDevice: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let model: String
    public let system: String
    public let appVersion: String
    public let updatedAt: Date

    public init(id: String, name: String, model: String, system: String, appVersion: String, updatedAt: Date) {
        self.id = id
        self.name = name
        self.model = model
        self.system = system
        self.appVersion = appVersion
        self.updatedAt = updatedAt
    }
}

extension RemoteDevice {
    public static func newestFirst(_ records: [CKRecord]) -> [RemoteDevice] {
        records.compactMap { try? CloudRecords.remoteDevice(from: $0) }.sorted { $0.updatedAt > $1.updatedAt }
    }
}

extension CloudRecords {
    private static let syncCommand = "sync"

    public enum RemoteRequest {
        public static let type = "RemoteRequest"
        public static let syncRecordName = "remote-request-sync"
    }

    public enum RemoteMac {
        public static let type = "RemoteMac"
        public static let prefix = "remote-mac-"
    }

    public enum RemoteDevice {
        public static let type = "RemoteDevice"
        public static let prefix = "remote-device-"
    }

    public static func record(_ request: NisabCore.RemoteRequest) -> CKRecord {
        let r = CKRecord(recordType: RemoteRequest.type, recordID: CKRecord.ID(recordName: RemoteRequest.syncRecordName))
        r["requestID"] = request.id
        r["requestedAt"] = request.sentAt
        return r
    }

    public static func record(_ mac: NisabCore.RemoteMac) -> CKRecord {
        let r = CKRecord(recordType: RemoteMac.type, recordID: CKRecord.ID(recordName: RemoteMac.prefix + mac.id))
        r["name"] = mac.name
        r["helperVersion"] = mac.helperVersion
        r["commands"] = mac.allowsSync ? syncCommand : ""
        r["lastRequestID"] = mac.lastRequestID
        r["updatedAt"] = mac.updatedAt
        return r
    }

    public static func record(_ device: NisabCore.RemoteDevice) -> CKRecord {
        let r = CKRecord(recordType: RemoteDevice.type, recordID: CKRecord.ID(recordName: RemoteDevice.prefix + device.id))
        r["name"] = device.name
        r["model"] = device.model
        r["system"] = device.system
        r["appVersion"] = device.appVersion
        r["updatedAt"] = device.updatedAt
        return r
    }

    public static func remoteRequest(from record: CKRecord) throws -> NisabCore.RemoteRequest {
        let requestedAt = try field("requestedAt", in: record, as: Date.self)
        return try NisabCore.RemoteRequest(
            id: field("requestID", in: record, as: String.self),
            sentAt: requestDate(savedAt: record.modificationDate, requestedAt: requestedAt)
        )
    }

    static func requestDate(savedAt: Date?, requestedAt: Date) -> Date {
        savedAt ?? requestedAt
    }

    public static func remoteMac(from record: CKRecord) throws -> NisabCore.RemoteMac {
        let commands = (record["commands"] as? String ?? "").split(separator: " ")
        return try NisabCore.RemoteMac(
            id: String(record.recordID.recordName.dropFirst(RemoteMac.prefix.count)),
            name: field("name", in: record, as: String.self),
            helperVersion: field("helperVersion", in: record, as: String.self),
            allowsSync: commands.contains { $0 == syncCommand },
            lastRequestID: record["lastRequestID"] as? String,
            updatedAt: field("updatedAt", in: record, as: Date.self)
        )
    }

    public static func remoteDevice(from record: CKRecord) throws -> NisabCore.RemoteDevice {
        try NisabCore.RemoteDevice(
            id: String(record.recordID.recordName.dropFirst(RemoteDevice.prefix.count)),
            name: field("name", in: record, as: String.self),
            model: field("model", in: record, as: String.self),
            system: field("system", in: record, as: String.self),
            appVersion: field("appVersion", in: record, as: String.self),
            updatedAt: field("updatedAt", in: record, as: Date.self)
        )
    }
}
