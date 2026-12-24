#if os(macOS)
import CloudKit
import Foundation
import Synchronization
@testable import NisabCore

final class FakeAlertStore: AlertStore {
    private struct State {
        var records: [String: CKRecord] = [:]
        var saveCalls: [[String]] = []
        var created: [String] = []
        var deleted: [String] = []
        var subscriptions: [CKSubscription.ID] = []
        var armedSaveFailures: [Int: any Error] = [:]
        var failingRecords: Set<String> = []
        var lookupFailure: (any Error)?
        var settingsFailure: (any Error)?
        var fetchFailures: [String: [any Error]] = [:]
        var lookupsSuspended = false
        var lookupCount = 0
        var suspendedLookups: [CheckedContinuation<Void, Never>] = []
        var lookupWaiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())
    private let readThrough: FakeCloudStore?

    init(readingThrough cloud: FakeCloudStore? = nil) {
        readThrough = cloud
    }

    var records: [String: CKRecord] { state.withLock { $0.records } }
    var saveCalls: [[String]] { state.withLock { $0.saveCalls } }
    var created: [String] { state.withLock { $0.created } }
    var deleted: [String] { state.withLock { $0.deleted } }
    var subscriptions: [CKSubscription.ID] { state.withLock { $0.subscriptions } }

    func seed(_ record: CKRecord) {
        state.withLock { $0.records[record.recordID.recordName] = record }
    }

    func failSave(number: Int, with error: any Error = FakeStoreError(description: "save failed")) {
        state.withLock { $0.armedSaveFailures[number] = error }
    }

    func failRecords(named names: Set<String>) {
        state.withLock { $0.failingRecords = names }
    }

    func failLookups(with error: any Error = FakeStoreError(description: "lookup failed")) {
        state.withLock { $0.lookupFailure = error }
    }

    func failSettingsFetch(with error: any Error = FakeStoreError(description: "settings failed")) {
        state.withLock { $0.settingsFailure = error }
    }

    func failNextFetch(of recordName: String, with error: any Error = FakeStoreError(description: "fetch failed")) {
        state.withLock { $0.fetchFailures[recordName, default: []].append(error) }
    }

    func suspendLookups() {
        state.withLock { $0.lookupsSuspended = true }
    }

    func resumeLookups() {
        let waiting = state.withLock { s in
            s.lookupsSuspended = false
            defer { s.suspendedLookups = [] }
            return s.suspendedLookups
        }
        waiting.forEach { $0.resume() }
    }

    func waitUntilLookupStarted() async {
        await withCheckedContinuation { continuation in
            let started = state.withLock { s in
                if s.lookupCount > 0 { return true }
                s.lookupWaiters.append(continuation)
                return false
            }
            if started { continuation.resume() }
        }
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        let local = try state.withLock { s in
            if recordName == CloudRecords.AlertSettings.recordName, let error = s.settingsFailure { throw error }
            if let error = s.fetchFailures[recordName]?.first {
                s.fetchFailures[recordName]?.removeFirst()
                throw error
            }
            return s.records[recordName]
        }
        return local ?? readThrough?.records[recordName]
    }

    func existingRecordNames(among names: [String]) async throws -> Set<String> {
        let waiters = state.withLock { s in
            s.lookupCount += 1
            defer { s.lookupWaiters = [] }
            return s.lookupWaiters
        }
        waiters.forEach { $0.resume() }
        await withCheckedContinuation { continuation in
            let suspended = state.withLock { s in
                if s.lookupsSuspended { s.suspendedLookups.append(continuation) }
                return s.lookupsSuspended
            }
            if !suspended { continuation.resume() }
        }
        return try state.withLock { s in
            if let error = s.lookupFailure { throw error }
            return Set(names.filter { s.records[$0] != nil })
        }
    }

    func save(_ records: [CKRecord]) async throws {
        try state.withLock { s in
            let names = records.map(\.recordID.recordName)
            s.saveCalls.append(names)
            if let error = s.armedSaveFailures.removeValue(forKey: s.saveCalls.count) { throw error }
            let failed = s.failingRecords.intersection(names)
            s.failingRecords.subtract(failed)
            for record in records where !failed.contains(record.recordID.recordName) {
                let name = record.recordID.recordName
                if s.records[name] == nil { s.created.append(name) }
                s.records[name] = record
            }
            if !failed.isEmpty { throw FakeStoreError(description: "partial failure") }
        }
    }

    func recordNames(ofType type: String, firedBefore date: Date) async throws -> [String] {
        state.withLock { s in
            s.records.values
                .filter { $0.recordType == type && (($0["firedAt"] as? Date) ?? .distantFuture) < date }
                .map(\.recordID.recordName)
        }
    }

    func delete(recordNames: [String]) async throws {
        state.withLock { s in
            s.deleted.append(contentsOf: recordNames)
            for name in recordNames { s.records[name] = nil }
        }
    }

    func fetchAlerts(firedAfter date: Date) async throws -> [CKRecord] {
        state.withLock { s in
            s.records.values
                .filter { $0.recordType == CloudRecords.Alert.type && (($0["firedAt"] as? Date) ?? .distantPast) > date }
                .sorted { (($0["firedAt"] as? Date) ?? .distantPast) > (($1["firedAt"] as? Date) ?? .distantPast) }
        }
    }

    func saveSubscription(_ subscription: CKSubscription) async throws {
        state.withLock { $0.subscriptions.append(subscription.subscriptionID) }
    }

    func hasSubscription(_ id: CKSubscription.ID) async throws -> Bool {
        state.withLock { $0.subscriptions.contains(id) }
    }
}

final class FakeObservationStorage: ObservationStorage {
    private let stored: Mutex<[String: SessionObservation]?>

    init(_ observations: [String: SessionObservation]? = nil) {
        stored = Mutex(observations)
    }

    var observations: [String: SessionObservation]? { stored.withLock { $0 } }

    func load() throws -> [String: SessionObservation]? {
        stored.withLock { $0 }
    }

    func save(_ observations: [String: SessionObservation]) throws {
        stored.withLock { $0 = observations }
    }
}
#endif
