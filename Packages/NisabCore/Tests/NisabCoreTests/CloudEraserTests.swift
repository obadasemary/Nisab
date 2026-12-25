import CloudKit
import Foundation
import Synchronization
import Testing
@testable import NisabCore

@Suite(.timeLimit(.minutes(1)))
struct CloudEraserTests {
    private let store = FakeEraseStore()
    private let waits = Log<Duration>()
    private var eraser: CloudEraser { CloudEraser(store: store) { [waits] in waits.add($0) } }

    @Test func coversEveryTypeInTheSchema() throws {
        let schema = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../CloudKit/nisab.ckdb").standardized
        let text = try String(contentsOf: schema, encoding: .utf8)
        let types = Set(text.matches(of: /RECORD TYPE (\w+)/).map { String($0.1) }).subtracting(["Users"])
        #expect(types.count == 10)
        #expect(Set(CloudEraser.recordTypes) == types)
        #expect(CloudEraser.recordTypes.count == types.count)
    }

    @Test func deletesEveryTypeAndLeavesOtherRecordsAlone() async throws {
        for type in CloudEraser.recordTypes { store.seed(type, ["\(type)-1", "\(type)-2"]) }
        store.seed("SomethingElse", ["keep"])

        try await eraser.erase(eraser.recordNames())

        #expect(store.names == ["keep"])
    }

    @Test func deletesMoreThanOneBatch() async throws {
        store.seed(CloudRecords.History.type, (0..<201).map { "h\($0)" })
        try await eraser.erase(eraser.recordNames())
        #expect(store.names.isEmpty)
        #expect(store.deleteCalls.map(\.count) == [100, 100, 1])
    }

    @Test func aTypeTheContainerDoesNotKnowIsEmpty() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        store.failListing(CloudRecords.RemoteDevice.type, with: CKError(.unknownItem))
        try await eraser.erase(eraser.recordNames())
        #expect(store.names.isEmpty)
    }

    @Test func offlineListingFailsBeforeAnythingIsDeleted() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        store.failListing(CloudRecords.RemoteDevice.type, with: CKError(.networkUnavailable))
        await #expect(throws: CKError.self) { try await eraser.recordNames() }
        #expect(store.deleteCalls.isEmpty)
    }

    @Test func oneFailedBatchDoesNotStopTheOthersAndIsTriedAgain() async throws {
        store.seed(CloudRecords.History.type, (0..<150).map { "h\($0)" })
        store.failDeletes([CKError(.serverRejectedRequest)])
        try await eraser.erase(eraser.recordNames())
        #expect(store.names.isEmpty)
        #expect(store.deleteCalls.map(\.count) == [100, 50, 100])
    }

    @Test func aRecordThatNeverGoesIsReported() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1", "alert-2"])
        store.refuse(["alert-1"])
        let names = try await eraser.recordNames()
        await #expect(throws: CKError.self) { try await eraser.erase(names) }
        #expect(store.names == ["alert-1"])
    }

    @Test func losingTheConnectionStopsAndARetryFinishes() async throws {
        store.seed(CloudRecords.History.type, (0..<900).map { "h\($0)" })
        store.failDeletes([nil, CKError(.networkFailure)])
        let names = try await eraser.recordNames()
        await #expect(throws: CKError.self) { try await eraser.erase(names) }
        #expect(store.deleteCalls.count == 2)
        #expect(store.names.count == 800)

        try await eraser.erase(eraser.recordNames())
        #expect(store.names.isEmpty)
    }

    @Test func waitsWhenICloudIsBusyAndCarriesOn() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        store.failListsOnce(with: Self.busy(2))
        store.failDeletes([Self.busy(3), Self.busy(90)])
        try await eraser.erase(eraser.recordNames())
        #expect(store.names.isEmpty)
        #expect(waits.all == [.seconds(2), .seconds(3), .seconds(90)])
    }

    @Test func neverTriesBeforeICloudAllows() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        let names = try await eraser.recordNames()
        store.failDeletes([Self.busy(600)])
        await #expect(throws: CKError.self) { try await eraser.erase(names) }
        #expect(store.deleteCalls.count == 1)
        #expect(waits.all.isEmpty)
    }

    @Test func givesUpWhenICloudStaysBusy() async throws {
        store.seed(CloudRecords.History.type, (0..<500).map { "h\($0)" })
        let names = try await eraser.recordNames()
        store.failDeletes(Array(repeating: Self.busy(1), count: 100))
        await #expect(throws: CKError.self) { try await eraser.erase(names) }
        #expect(waits.all.count == 4)
    }

    @Test func offlineIsReportedAtOnce() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        let names = try await eraser.recordNames()
        store.failDeletes([CKError(.networkUnavailable, userInfo: [CKErrorRetryAfterKey: 30.0])])
        await #expect(throws: CKError.self) { try await eraser.erase(names) }
        #expect(waits.all.isEmpty)
    }

    @Test func reportsProgress() async throws {
        store.seed(CloudRecords.History.type, (0..<250).map { "h\($0)" })
        let steps = Log<Double>()
        try await eraser.erase(eraser.recordNames()) { steps.add($0) }
        #expect(steps.all == [0.4, 0.8, 1])
    }

    private static func busy(_ seconds: Double) -> CKError {
        CKError(.zoneBusy, userInfo: [CKErrorRetryAfterKey: seconds])
    }

    @Test func aFailedCheckIsNotASuccess() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        let names = try await eraser.recordNames()
        store.failListing(CloudRecords.Alert.type, with: CKError(.networkFailure))
        await #expect(throws: CKError.self) { try await eraser.erase(names) }
    }

    @Test func aMacThatKeepsPublishingIsReported() async throws {
        store.seed(CloudRecords.Heartbeat.type, [CloudRecords.Heartbeat.recordName])
        store.republish(CloudRecords.Heartbeat.type, CloudRecords.Heartbeat.recordName)
        let names = try await eraser.recordNames()
        await #expect(throws: CloudEraseError.recordsLeft) { try await eraser.erase(names) }
    }

    @Test func aDeletedRecordStillInTheIndexIsNotLeft() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        store.keepListingDeleted()
        try await eraser.erase(eraser.recordNames())
        #expect(store.deleteCalls.count == 1)
    }

    @Test(arguments: [
        CloudRecords.Snapshot.recordName, CloudRecords.Heartbeat.recordName,
        CloudRecords.AlertSettings.recordName, CloudRecords.RemoteRequest.syncRecordName,
    ])
    func aNewRecordNotYetInTheIndexIsFound(_ name: String) async throws {
        store.seed(CloudRecords.Snapshot.type, [name])
        store.hideFromListing([name])
        try await eraser.erase(eraser.recordNames())
        #expect(store.names.isEmpty)
    }

    @Test func aKnownRecordNotYetInTheIndexIsFound() async throws {
        store.seed(CloudRecords.RemoteDevice.type, ["remote-device-A"])
        store.hideFromListing(["remote-device-A"])
        let eraser = CloudEraser(store: store, knownNames: ["remote-device-A"])
        try await eraser.erase(eraser.recordNames())
        #expect(store.names.isEmpty)
    }

    @Test func aRecordThatLeavesTheIndexButNotICloudIsStillChecked() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        let names = try await eraser.recordNames()
        store.hideFromListing(["alert-1"])
        store.refuse(["alert-1"])
        await #expect(throws: CKError.self) { try await eraser.erase(names) }
    }

    @Test func aRecordFoundByALaterCheckIsStillCheckedAtTheEnd() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        let names = try await eraser.recordNames()
        store.republish(CloudRecords.Alert.type, "alert-2")
        store.refuse(["alert-2"])
        store.listOnlyOnce("alert-2")
        await #expect(throws: CKError.self) { try await eraser.erase(names) }
        #expect(store.names == ["alert-2"])
    }

    @Test func namesAreReportedEvenIfTheirCheckFails() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        let found = Log<[String]>()
        let eraser = CloudEraser(store: store, found: { found.add($0) })
        let names = try await eraser.recordNames()
        store.republish(CloudRecords.Alert.type, "alert-2")
        store.failChecks(with: CKError(.networkFailure))
        await #expect(throws: CKError.self) { try await eraser.erase(names) }
        #expect(found.all == [["alert-1"], ["alert-2"]])
    }

    @Test func namesAreReportedEvenIfALaterListingFails() async throws {
        store.seed(CloudRecords.Alert.type, ["alert-1"])
        let found = Log<[String]>()
        let eraser = CloudEraser(store: store, found: { found.add($0) })
        let names = try await eraser.recordNames()
        store.republish(CloudRecords.Alert.type, "alert-2")
        store.refuse(["alert-2"])
        store.listOnlyOnce("alert-2")
        store.failListing(CloudRecords.RemoteDevice.type, with: CKError(.networkFailure))
        await #expect(throws: CKError.self) { try await eraser.erase(names) }
        #expect(found.all == [["alert-1"], ["alert-2"]])

        store.failListing(CloudRecords.RemoteDevice.type, with: CKError(.unknownItem))
        let retry = CloudEraser(store: store, knownNames: Set(found.all.joined()))
        let left = try await retry.recordNames()
        #expect(left == ["alert-2"])
        await #expect(throws: CKError.self) { try await retry.erase(left) }
    }

    @Test func nothingToDeleteIsASuccess() async throws {
        let names = try await eraser.recordNames()
        #expect(names.isEmpty)
        try await eraser.erase(names)
        #expect(store.deleteCalls.isEmpty)
    }
}

struct RecordNamePagesTests {
    @Test func readsEveryPage() async throws {
        let pages: [Int: ([String], Int?)] = [0: (["a"], 1), 1: ([], 2), 2: (["b", "c"], nil)]
        let names = try await CloudKitEraseStore.collect(first: { try #require(pages[0]) }, next: { try #require(pages[$0]) })
        #expect(names == ["a", "b", "c"])
    }

    @Test func aFailedPageIsNotAShorterList() async {
        await #expect(throws: CKError.self) {
            try await CloudKitEraseStore.collect(first: { (["a"], 1) }, next: { _ in throw CKError(.networkFailure) })
        }
    }

    @Test func aRecordAlreadyGoneCountsAsDeleted() throws {
        let gone = CKRecord.ID(recordName: "gone"), done = CKRecord.ID(recordName: "done")
        try CloudKitEraseStore.check([gone: .failure(CKError(.unknownItem)), done: .success(())], for: [gone, done])
        #expect(throws: CKError.self) { try CloudKitEraseStore.check([gone: .failure(CKError(.zoneBusy))], for: [gone]) }
        #expect(throws: AlertStoreError.missingResult("done")) { try CloudKitEraseStore.check([:], for: [done]) }
    }
}

private final class Log<Value: Sendable>: Sendable {
    private let values = Mutex<[Value]>([])

    var all: [Value] { values.withLock { $0 } }

    func add(_ value: Value) { values.withLock { $0.append(value) } }
}

private final class FakeEraseStore: CloudEraseStore {
    private struct State {
        var records: [String: String] = [:]
        var deleted: [String: String] = [:]
        var deleteCalls: [[String]] = []
        var nextListFailure: (any Error)?
        var listingFailures: [String: any Error] = [:]
        var deleteFailures: [(any Error)?] = []
        var checkFailure: (any Error)?
        var refused: Set<String> = []
        var hidden: Set<String> = []
        var listedOnce: Set<String> = []
        var republished: [String: String] = [:]
        var listsDeleted = false
    }

    private let state = Mutex(State())

    var names: Set<String> { state.withLock { Set($0.records.keys) } }
    var deleteCalls: [[String]] { state.withLock { $0.deleteCalls } }

    func seed(_ type: String, _ names: [String]) {
        state.withLock { s in for name in names { s.records[name] = type } }
    }

    func failListing(_ type: String, with error: any Error) { state.withLock { $0.listingFailures[type] = error } }
    func failListsOnce(with error: any Error) { state.withLock { $0.nextListFailure = error } }
    func failDeletes(_ errors: [(any Error)?]) { state.withLock { $0.deleteFailures = errors } }
    func failChecks(with error: any Error) { state.withLock { $0.checkFailure = error } }
    func refuse(_ names: Set<String>) { state.withLock { $0.refused = names } }
    func hideFromListing(_ names: Set<String>) { state.withLock { $0.hidden = names } }
    func listOnlyOnce(_ name: String) { state.withLock { _ = $0.listedOnce.insert(name) } }
    func republish(_ type: String, _ name: String) { state.withLock { $0.republished[name] = type } }
    func keepListingDeleted() { state.withLock { $0.listsDeleted = true } }

    func recordNames(ofType type: String) async throws -> [String] {
        try state.withLock { s in
            if let error = s.nextListFailure {
                s.nextListFailure = nil
                throw error
            }
            if let error = s.listingFailures[type] { throw error }
            let listed = s.listsDeleted ? s.records.merging(s.deleted) { first, _ in first } : s.records
            let names = listed.filter { $0.value == type && !s.hidden.contains($0.key) }.map(\.key).sorted()
            s.hidden.formUnion(s.listedOnce.intersection(names))
            return names
        }
    }

    func existingRecordNames(among names: [String]) async throws -> Set<String> {
        try state.withLock { s in
            if let error = s.checkFailure { throw error }
            return Set(names).intersection(s.records.keys)
        }
    }

    func delete(_ names: [String]) async throws {
        try state.withLock { s in
            s.deleteCalls.append(names)
            if !s.deleteFailures.isEmpty, let error = s.deleteFailures.removeFirst() { throw error }
            for name in names where !s.refused.contains(name) {
                s.deleted[name] = s.records.removeValue(forKey: name)
            }
            s.records.merge(s.republished) { first, _ in first }
            if !s.refused.isDisjoint(with: names) { throw CKError(.serverRejectedRequest) }
        }
    }
}
