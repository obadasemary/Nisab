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
    private var failed: (content: Content, at: Date)?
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
        let date = now()
        guard needsSave(content, at: date) else { return .notNeeded }
        let mac = RemoteMac(
            id: id, name: name, helperVersion: helperVersion, allowsSync: allowsSync, lastRequestID: lastRequestID, updatedAt: date
        )
        do {
            try await store.save(CloudRecords.record(mac))
            saved = (content, date)
            failed = nil
            return .saved
        } catch {
            failed = (content, date)
            return .failed(Self.text(error))
        }
    }

    public func pruneIfDue() async -> PruneOutcome? {
        let date = now()
        if let lastPrune, date.timeIntervalSince(lastPrune) < Self.day { return nil }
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
        if let saved, saved.content == content, date.timeIntervalSince(saved.at) < Self.day { return false }
        if let lastRequestID = content.lastRequestID, lastRequestID != saved?.content.lastRequestID { return true }
        guard let failed, failed.content == content else { return true }
        return date.timeIntervalSince(failed.at) >= Self.retryInterval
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
