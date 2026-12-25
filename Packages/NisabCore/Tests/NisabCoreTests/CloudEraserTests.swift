import CloudKit
import Foundation
import Synchronization
import Testing
@testable import NisabCore

struct CloudEraserTests {
    private let store = FakeEraseStore()
    private var eraser: CloudEraser { CloudEraser(store: store) }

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
        store.seed(CloudRecords.History.type, (0..<901).map { "h\($0)" })
        try await eraser.erase(eraser.recordNames())
        #expect(store.names.isEmpty)
        #expect(store.deleteCalls.map(\.count) == [400, 400, 101])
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
        store.seed(CloudRecords.History.type, (0..<500).map { "h\($0)" })
        store.failDeletes([CKError(.serviceUnavailable)])
        try await eraser.erase(eraser.recordNames())
        #expect(store.names.isEmpty)
        #expect(store.deleteCalls.map(\.count) == [400, 100, 400])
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
        #expect(store.names.count == 500)

        try await eraser.erase(eraser.recordNames())
        #expect(store.names.isEmpty)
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

private final class FakeEraseStore: CloudEraseStore {
    private struct State {
        var records: [String: String] = [:]
        var deleted: [String: String] = [:]
        var deleteCalls: [[String]] = []
        var listingFailures: [String: any Error] = [:]
        var deleteFailures: [(any Error)?] = []
        var refused: Set<String> = []
        var hidden: Set<String> = []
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
    func failDeletes(_ errors: [(any Error)?]) { state.withLock { $0.deleteFailures = errors } }
    func refuse(_ names: Set<String>) { state.withLock { $0.refused = names } }
    func hideFromListing(_ names: Set<String>) { state.withLock { $0.hidden = names } }
    func republish(_ type: String, _ name: String) { state.withLock { $0.republished[name] = type } }
    func keepListingDeleted() { state.withLock { $0.listsDeleted = true } }

    func recordNames(ofType type: String) async throws -> [String] {
        try state.withLock { s in
            if let error = s.listingFailures[type] { throw error }
            let listed = s.listsDeleted ? s.records.merging(s.deleted) { first, _ in first } : s.records
            return listed.filter { $0.value == type && !s.hidden.contains($0.key) }.map(\.key).sorted()
        }
    }

    func existingRecordNames(among names: [String]) async throws -> Set<String> {
        state.withLock { s in Set(names).intersection(s.records.keys) }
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
