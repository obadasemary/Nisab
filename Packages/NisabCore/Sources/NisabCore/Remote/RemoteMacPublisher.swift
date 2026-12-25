#if os(macOS)
import CloudKit
import Foundation

public actor RemoteMacPublisher {
    public enum Outcome: Sendable, Equatable {
        case notNeeded
        case saved
        case failed(String)
    }

    private struct Content: Equatable {
        let allowsSync: Bool
        let lastRequestID: String?
    }

    private static let day: TimeInterval = 86_400
    private static let retryInterval: TimeInterval = 300
    private static let retention: TimeInterval = 90 * day

    private let store: any RemoteStore
    private let id: String
    private let name: String
    private let helperVersion: String
    private let now: @Sendable () -> Date
    private var saved: (content: Content, at: Date)?
    private var failed: (content: Content, at: Date, retryAfter: TimeInterval)?
    private var lastPublish: Task<Outcome, Never>?
    private var lastPrune: Date?

    public init(store: any RemoteStore, id: String, name: String, helperVersion: String, now: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.id = id
        self.name = name
        self.helperVersion = helperVersion
        self.now = now
    }

    public func publishIfNeeded(allowsSync: Bool, lastRequestID: String?) async -> Outcome {
        let content = Content(allowsSync: allowsSync, lastRequestID: lastRequestID)
        let previous = lastPublish
        let publish = Task {
            _ = await previous?.value
            return await save(content)
        }
        lastPublish = publish
        return await publish.value
    }

    private func save(_ content: Content) async -> Outcome {
        let date = now()
        guard needsSave(content, at: date) else { return .notNeeded }
        let mac = RemoteMac(
            id: id, name: name, helperVersion: helperVersion,
            allowsSync: content.allowsSync, lastRequestID: content.lastRequestID, updatedAt: date
        )
        do {
            try await store.save(CloudRecords.record(mac))
            saved = (content, date)
            failed = nil
            return .saved
        } catch {
            failed = (content, date, max(0, (error as? CKError)?.retryAfterSeconds ?? 0))
            return .failed(Self.text(error))
        }
    }

    public func pruneIfDue() async -> PruneOutcome? {
        let date = now()
        if let lastPrune, !Self.hasPassed(Self.day, from: lastPrune, to: date) { return nil }
        lastPrune = date
        let cutoff = date.addingTimeInterval(-Self.retention)
        do {
            let ownName = CloudRecords.RemoteMac.prefix + id
            let macs = try await oldNames(CloudRecords.RemoteMac.type, before: cutoff).filter { $0 != ownName }
            let names = try await macs + oldNames(CloudRecords.RemoteDevice.type, before: cutoff)
            guard !names.isEmpty else { return .nothingToDelete }
            try await store.delete(recordNames: names)
            return .deleted(names.count)
        } catch {
            return .failed(Self.text(error))
        }
    }

    private func needsSave(_ content: Content, at date: Date) -> Bool {
        guard let failed else {
            guard let saved, saved.content == content else { return true }
            return Self.hasPassed(Self.day, from: saved.at, to: date)
        }
        guard Self.hasPassed(failed.retryAfter, from: failed.at, to: date) else { return false }
        if failed.content != content { return true }
        if let lastRequestID = content.lastRequestID, lastRequestID != saved?.content.lastRequestID { return true }
        return Self.hasPassed(Self.retryInterval, from: failed.at, to: date)
    }

    private static func hasPassed(_ interval: TimeInterval, from start: Date, to date: Date) -> Bool {
        !(0..<interval).contains(date.timeIntervalSince(start))
    }

    private func oldNames(_ type: String, before cutoff: Date) async throws -> [String] {
        do {
            return try await store.recordNames(ofType: type, updatedBefore: cutoff)
        } catch RemoteStoreError.typeMissing {
            return []
        }
    }

    private static func text(_ error: any Error) -> String {
        ErrorText.sanitize(String(describing: error))
    }
}
#endif
