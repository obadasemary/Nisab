import CloudKit
import Foundation
import NisabCore
import Synchronization

struct FakeAlertStoreError: LocalizedError, Equatable {
    let message: String

    var errorDescription: String? { message }
}

final class FakeAlertStore: AlertStore {
    private struct State {
        var alertRecords: [String: CKRecord] = [:]
        var settingsRecordToReturn: CKRecord?
        var savedSettings: [AlertSettings] = []
        var saveAttempts = 0
        var saveFailure: (any Error)?
        var nextSaveFailure: (any Error)?
        var fetchFailure: (any Error)?
        var savesSuspended = false
        var fetchesSuspended = false
        var suspendedSaves: [CheckedContinuation<Void, Never>] = []
        var suspendedFetches: [CheckedContinuation<Void, Never>] = []
        var saveWaiters: [CheckedContinuation<Void, Never>] = []
        var fetchWaiters: [CheckedContinuation<Void, Never>] = []
        var savedSubscriptionIDs: [String] = []
        var subscriptionOwner: FakeAccount?
        var subscribedAccounts: [String] = []
        var subscriptionSaveAttempts = 0
        var subscriptionSaveFailure: (any Error)?
        var subscriptionGate: Gate?
        var seededSubscriptionIDs: Set<String> = []
        var subscriptionLookupFailure: (any Error)?
    }

    private let state = Mutex(State())

    var settingsRecordToReturn: CKRecord? {
        get { state.withLock { $0.settingsRecordToReturn } }
        set { state.withLock { $0.settingsRecordToReturn = newValue } }
    }

    var savedSettings: [AlertSettings] { state.withLock { $0.savedSettings } }
    var saveAttempts: Int { state.withLock { $0.saveAttempts } }
    var savedSubscriptionIDs: [String] { state.withLock { $0.savedSubscriptionIDs } }
    var subscribedAccounts: [String] { state.withLock { $0.subscribedAccounts } }
    var subscriptionSaveAttempts: Int { state.withLock { $0.subscriptionSaveAttempts } }

    func seed(_ event: AlertEvent) {
        let record = CloudRecords.record(event)
        state.withLock { $0.alertRecords[record.recordID.recordName] = record }
    }

    func seed(_ record: CKRecord) {
        state.withLock { $0.alertRecords[record.recordID.recordName] = record }
    }

    func failSaves(with error: any Error) {
        state.withLock { $0.saveFailure = error }
    }

    func failNextSave(with error: any Error) {
        state.withLock { $0.nextSaveFailure = error }
    }

    func stopFailingSaves() {
        state.withLock { $0.saveFailure = nil }
    }

    func failSubscriptionSaves(with error: any Error) {
        state.withLock { $0.subscriptionSaveFailure = error }
    }

    func stopFailingSubscriptionSaves() {
        state.withLock { $0.subscriptionSaveFailure = nil }
    }

    func holdSubscriptionSaves(at gate: Gate) {
        state.withLock { $0.subscriptionGate = gate }
    }

    func saveSubscriptions(in account: FakeAccount) {
        state.withLock { $0.subscriptionOwner = account }
    }

    func seedSubscription(_ id: CKSubscription.ID) {
        state.withLock { _ = $0.seededSubscriptionIDs.insert(id) }
    }

    func failSubscriptionLookups(with error: any Error) {
        state.withLock { $0.subscriptionLookupFailure = error }
    }

    func failFetches(with error: any Error) {
        state.withLock { $0.fetchFailure = error }
    }

    func suspendSaves() {
        state.withLock { $0.savesSuspended = true }
    }

    func resumeSaves() {
        let waiting = state.withLock { s in
            s.savesSuspended = false
            defer { s.suspendedSaves = [] }
            return s.suspendedSaves
        }
        waiting.forEach { $0.resume() }
    }

    func suspendFetches() {
        state.withLock { $0.fetchesSuspended = true }
    }

    func resumeFetches() {
        let waiting = state.withLock { s in
            s.fetchesSuspended = false
            defer { s.suspendedFetches = [] }
            return s.suspendedFetches
        }
        waiting.forEach { $0.resume() }
    }

    func waitUntilSaveSuspended() async {
        await withCheckedContinuation { continuation in
            let ready = state.withLock { s in
                if !s.suspendedSaves.isEmpty { return true }
                s.saveWaiters.append(continuation)
                return false
            }
            if ready { continuation.resume() }
        }
    }

    func waitUntilFetchSuspended() async {
        await withCheckedContinuation { continuation in
            let ready = state.withLock { s in
                if !s.suspendedFetches.isEmpty { return true }
                s.fetchWaiters.append(continuation)
                return false
            }
            if ready { continuation.resume() }
        }
    }

    func fetch(recordName: String) async throws -> CKRecord? {
        await pauseIfFetchesSuspended()
        return try state.withLock { s in
            if let error = s.fetchFailure { throw error }
            return recordName == CloudRecords.AlertSettings.recordName ? s.settingsRecordToReturn : s.alertRecords[recordName]
        }
    }

    func existingRecordNames(among names: [String]) async throws -> Set<String> {
        state.withLock { s in Set(names.filter { s.alertRecords[$0] != nil }) }
    }

    func save(_ records: [CKRecord]) async throws {
        await withCheckedContinuation { continuation in
            let (suspended, waiters) = state.withLock { s in
                s.saveAttempts += 1
                guard s.savesSuspended else { return (false, [CheckedContinuation<Void, Never>]()) }
                s.suspendedSaves.append(continuation)
                defer { s.saveWaiters = [] }
                return (true, s.saveWaiters)
            }
            waiters.forEach { $0.resume() }
            if !suspended { continuation.resume() }
        }
        try state.withLock { s in
            if let error = s.nextSaveFailure {
                s.nextSaveFailure = nil
                throw error
            }
            if let error = s.saveFailure { throw error }
            for record in records where record.recordType == CloudRecords.AlertSettings.type {
                s.savedSettings.append(CloudRecords.alertSettings(from: record))
            }
        }
    }

    func recordNames(ofType type: String, firedBefore date: Date) async throws -> [String] {
        []
    }

    func delete(recordNames: [String]) async throws {
        state.withLock { s in
            for name in recordNames { s.alertRecords[name] = nil }
        }
    }

    func fetchAlerts(firedAfter date: Date) async throws -> [CKRecord] {
        await pauseIfFetchesSuspended()
        return try state.withLock { s in
            if let error = s.fetchFailure { throw error }
            return s.alertRecords.values
                .filter { (($0["firedAt"] as? Date) ?? .distantPast) > date }
                .sorted { (($0["firedAt"] as? Date) ?? .distantPast) > (($1["firedAt"] as? Date) ?? .distantPast) }
        }
    }

    func saveSubscription(_ subscription: CKSubscription) async throws {
        let id = subscription.subscriptionID
        let owner = Result { try state.withLock(\.subscriptionOwner)?.current() }
        await state.withLock(\.subscriptionGate)?.pass()
        try state.withLock { s in
            s.subscriptionSaveAttempts += 1
            if let error = s.subscriptionSaveFailure { throw error }
            if let owner = try owner.get() { s.subscribedAccounts.append(owner) }
            s.savedSubscriptionIDs.append(id)
        }
    }

    func hasSubscription(_ id: CKSubscription.ID) async throws -> Bool {
        try state.withLock { s in
            if let error = s.subscriptionLookupFailure { throw error }
            if let owner = s.subscriptionOwner { return s.subscribedAccounts.contains(try owner.current()) }
            return s.savedSubscriptionIDs.contains(id) || s.seededSubscriptionIDs.contains(id)
        }
    }

    private func pauseIfFetchesSuspended() async {
        await withCheckedContinuation { continuation in
            let (suspended, waiters) = state.withLock { s in
                guard s.fetchesSuspended else { return (false, [CheckedContinuation<Void, Never>]()) }
                s.suspendedFetches.append(continuation)
                defer { s.fetchWaiters = [] }
                return (true, s.fetchWaiters)
            }
            waiters.forEach { $0.resume() }
            if !suspended { continuation.resume() }
        }
    }
}
