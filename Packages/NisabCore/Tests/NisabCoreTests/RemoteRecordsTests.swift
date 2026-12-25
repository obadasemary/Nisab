import CloudKit
import Foundation
import Testing
@testable import NisabCore

private final class SavedRecord: CKRecord, @unchecked Sendable {
    static let savedAt = Date(timeIntervalSince1970: 1_793_210_400)

    override var modificationDate: Date? { Self.savedAt }
}

struct RemoteRecordsTests {
    private let date = Date(timeIntervalSince1970: 1_793_214_000)

    private func mac(allowsSync: Bool = true, lastRequestID: String? = "r") -> RemoteMac {
        RemoteMac(id: "a", name: "Mac", helperVersion: "0.2", allowsSync: allowsSync, lastRequestID: lastRequestID, updatedAt: date)
    }

    private var device: RemoteDevice {
        RemoteDevice(id: "d", name: "iPhone", model: "iPhone", system: "iOS 26.3", appVersion: "0.1.13 (13)", updatedAt: date)
    }

    @Test func requestRoundTrips() throws {
        let request = RemoteRequest(id: "r1", sentAt: date)
        let record = CloudRecords.record(request)
        #expect(record.recordType == "RemoteRequest")
        #expect(record["requestID"] as? String == "r1")
        #expect(record["requestedAt"] as? Date == date)
        #expect(try CloudRecords.remoteRequest(from: record) == request)
    }

    @Test(arguments: [true, false], ["r", nil] as [String?]) func macRoundTrips(allowsSync: Bool, lastRequestID: String?) throws {
        let mac = mac(allowsSync: allowsSync, lastRequestID: lastRequestID)
        let record = CloudRecords.record(mac)
        #expect(record.recordType == "RemoteMac")
        #expect(try CloudRecords.remoteMac(from: record) == mac)
    }

    @Test func deviceRoundTrips() throws {
        let record = CloudRecords.record(device)
        #expect(record.recordType == "RemoteDevice")
        #expect(record.recordID.recordName == "remote-device-d")
        #expect(try CloudRecords.remoteDevice(from: record) == device)
    }

    @Test func switchedOffWritesEmptyCommands() {
        let record = CloudRecords.record(mac(allowsSync: false, lastRequestID: nil))
        #expect(record["commands"] as? String == "")
        #expect(record.recordID.recordName == "remote-mac-a")
    }

    @Test func missingCommandsMeansOff() throws {
        let record = CloudRecords.record(mac())
        record["commands"] = nil
        #expect(try !CloudRecords.remoteMac(from: record).allowsSync)
    }

    @Test func laterCommandsDoNotHideSync() throws {
        let record = CloudRecords.record(mac())
        record["commands"] = "sync refresh"
        #expect(try CloudRecords.remoteMac(from: record).allowsSync)
    }

    @Test func everyRequestUsesTheSameRecord() {
        let names = ["1", "2"].map { CloudRecords.record(RemoteRequest(id: $0, sentAt: date)).recordID.recordName }
        #expect(names == ["remote-request-sync", "remote-request-sync"])
    }

    @Test func requestAgeIgnoresThePhoneClock() throws {
        let record = SavedRecord(recordType: "RemoteRequest", recordID: CKRecord.ID(recordName: "remote-request-sync"))
        record["requestID"] = "r1"
        record["requestedAt"] = date
        #expect(try CloudRecords.remoteRequest(from: record).sentAt == SavedRecord.savedAt)
    }

    @Test func newestFirstSkipsUnreadableRecords() {
        let records = [("old", -60.0), ("broken", 0), ("new", -30)].map { id, age in
            CloudRecords.record(RemoteDevice(
                id: id, name: "iPhone", model: "iPhone", system: "iOS 26.3", appVersion: "1", updatedAt: date.addingTimeInterval(age)
            ))
        }
        records[1]["updatedAt"] = nil
        #expect(RemoteDevice.newestFirst(records).map(\.id) == ["new", "old"])
    }

    @Test(arguments: ["requestID", "requestedAt"]) func requestMissingFieldIsReported(field: String) {
        let record = CloudRecords.record(RemoteRequest(id: "r1", sentAt: date))
        record[field] = nil
        #expect(throws: CloudRecordError.missingField(field)) { try CloudRecords.remoteRequest(from: record) }
    }

    @Test(arguments: ["name", "helperVersion", "updatedAt"]) func macMissingFieldIsReported(field: String) {
        let record = CloudRecords.record(mac())
        record[field] = nil
        #expect(throws: CloudRecordError.missingField(field)) { try CloudRecords.remoteMac(from: record) }
    }

    @Test(arguments: ["name", "model", "system", "appVersion", "updatedAt"]) func deviceMissingFieldIsReported(field: String) {
        let record = CloudRecords.record(device)
        record[field] = nil
        #expect(throws: CloudRecordError.missingField(field)) { try CloudRecords.remoteDevice(from: record) }
    }
}
