#if os(macOS)
import Foundation

public actor RemoteChecker {
    public struct Report: Sendable, Equatable {
        public let checkError: String?
        public let publish: RemoteMacPublisher.Outcome
        public let prune: PruneOutcome?
        public let nextCheck: TimeInterval
    }

    private static let offInterval: TimeInterval = 300

    private let inbox: RemoteInbox
    private let publisher: RemoteMacPublisher
    private var lastRequestID: String?
    private var failures = 0

    public init(inbox: RemoteInbox, publisher: RemoteMacPublisher) {
        self.inbox = inbox
        self.publisher = publisher
    }

    public func forgetRequest() {
        lastRequestID = nil
    }

    public func check(allowsSync: Bool, onRequest: @Sendable () async -> Void) async -> Report? {
        var failure: (any Error)?
        if allowsSync {
            do {
                if let id = try await inbox.takeNewRequest() {
                    lastRequestID = id
                    await onRequest()
                }
                failures = 0
            } catch {
                failures += 1
                failure = error
            }
        }
        guard !Task.isCancelled else { return nil }
        return Report(
            checkError: failure.map { ErrorText.sanitize(String(describing: $0)) },
            publish: await publisher.publishIfNeeded(allowsSync: allowsSync, lastRequestID: lastRequestID),
            prune: await publisher.pruneIfDue(),
            nextCheck: allowsSync ? RemoteTiming.nextCheck(failures: failures, error: failure) : Self.offInterval
        )
    }
}

public struct RemoteSyncQueue: Sendable {
    private var takenAt: Date?
    private var lastStart: Date?

    public init() {}

    public mutating func add(at date: Date) -> Bool {
        defer { takenAt = date }
        return takenAt == nil
    }

    public func startDelay(at date: Date) -> TimeInterval {
        RemoteTiming.startDelay(lastStart: lastStart, now: date)
    }

    public mutating func start(at date: Date) -> Bool {
        defer { takenAt = nil }
        guard let takenAt, RemoteTiming.isStillWanted(takenAt: takenAt, now: date) else { return false }
        lastStart = date
        return true
    }

    public mutating func drop() {
        takenAt = nil
    }
}
#endif
