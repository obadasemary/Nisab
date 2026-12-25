#if os(macOS)
import CloudKit
import Foundation

public protocol HandledRequestStorage: Sendable {
    func load() -> String?
    func save(_ id: String)
}

public struct DefaultsHandledRequestStorage: HandledRequestStorage {
    private static let key = "lastRemoteRequestID"

    public init() {}

    public func load() -> String? {
        UserDefaults.standard.string(forKey: Self.key)
    }

    public func save(_ id: String) {
        UserDefaults.standard.set(id, forKey: Self.key)
    }
}

public actor RemoteInbox {
    public static let expiry: TimeInterval = 300

    private let store: any RemoteStore
    private let handled: any HandledRequestStorage
    private let now: @Sendable () -> Date
    private var lastCheck: Task<String?, any Error>?

    public init(store: any RemoteStore, handled: any HandledRequestStorage, now: @escaping @Sendable () -> Date = Date.init) {
        self.store = store
        self.handled = handled
        self.now = now
    }

    public func takeNewRequest() async throws -> String? {
        let previous = lastCheck
        let check = Task {
            _ = await previous?.result
            return try await fetchNewRequest()
        }
        lastCheck = check
        return try await check.value
    }

    private func fetchNewRequest() async throws -> String? {
        guard let record = try await store.fetch(recordName: CloudRecords.RemoteRequest.syncRecordName) else { return nil }
        let request = try CloudRecords.remoteRequest(from: record)
        guard request.id != handled.load() else { return nil }
        handled.save(request.id)
        return now().timeIntervalSince(request.sentAt) > Self.expiry ? nil : request.id
    }
}

public enum RemoteTiming {
    public static let checkInterval: TimeInterval = 30
    public static let minimumGap: TimeInterval = 60
    public static let longestWait: TimeInterval = 600

    private static let offlineInterval: TimeInterval = 60
    private static let longestInterval: TimeInterval = 300

    public static func nextCheck(failures: Int, error: (any Error)?) -> TimeInterval {
        guard let error else { return checkInterval }
        let cloudError = error as? CKError
        let interval = switch cloudError?.code {
        case .networkUnavailable, .networkFailure: offlineInterval
        default: min(longestInterval, checkInterval * pow(2, Double(failures)))
        }
        return max(interval, cloudError?.retryAfterSeconds ?? 0)
    }

    public static func startDelay(lastStart: Date?, now: Date) -> TimeInterval {
        guard let lastStart else { return 0 }
        return min(minimumGap, max(0, minimumGap - now.timeIntervalSince(lastStart)))
    }

    public static func isStillWanted(takenAt: Date, now: Date) -> Bool {
        now.timeIntervalSince(takenAt) <= longestWait
    }
}
#endif
