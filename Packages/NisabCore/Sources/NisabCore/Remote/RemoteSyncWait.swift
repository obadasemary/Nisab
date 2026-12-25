import Foundation

public struct RemoteSyncWait: Sendable, Equatable {
    public static let noAnswerAfter: TimeInterval = 120
    public static let slowAfter: TimeInterval = 420

    public struct Reading: Sendable {
        let snapshotAt: Date?
        let heartbeat: Heartbeat?
        let macs: [RemoteMac]?
        let requestID: String?

        public init(snapshotAt: Date?, heartbeat: Heartbeat?, macs: [RemoteMac]?, requestID: String?) {
            self.snapshotAt = snapshotAt
            self.heartbeat = heartbeat
            self.macs = macs
            self.requestID = requestID
        }
    }

    public enum Step: Sendable, Equatable {
        case asking
        case syncing(macName: String)
        case done
        case failed
        case noAnswer
        case slow
        case switchedOff
        case unreachable

        public var isFinal: Bool {
            switch self {
            case .asking, .syncing: false
            case .done, .failed, .noAnswer, .slow, .switchedOff, .unreachable: true
            }
        }
    }

    private var requestID: String
    private var startedAt: Date
    private let snapshotAt: Date?
    private let heartbeatAt: Date?
    private var lastStep = Step.asking

    public init(requestID: String, startedAt: Date, snapshotAt: Date?, heartbeatAt: Date?) {
        self.requestID = requestID
        self.startedAt = startedAt
        self.snapshotAt = snapshotAt
        self.heartbeatAt = heartbeatAt
    }

    public mutating func step(_ reading: Reading?, now: Date) -> Step {
        if let reading {
            lastStep = outcome(of: reading) ?? progress(reading, now: now)
        } else if !lastStep.isFinal, now.timeIntervalSince(startedAt) >= limit {
            lastStep = .unreachable
        }
        return lastStep
    }

    private var limit: TimeInterval {
        if case .syncing = lastStep { Self.slowAfter } else { Self.noAnswerAfter }
    }

    private func outcome(of reading: Reading) -> Step? {
        if Self.isNewer(reading.snapshotAt, than: snapshotAt) { return .done }
        if let error = reading.heartbeat?.lastError, !error.isEmpty, Self.isNewer(reading.heartbeat?.lastSeenAt, than: heartbeatAt) {
            return .failed
        }
        guard let macs = reading.macs else { return nil }
        let current = RemoteAvailability.current(macs, heartbeat: reading.heartbeat)
        return current.contains(where: \.allowsSync) ? nil : .switchedOff
    }

    private mutating func progress(_ reading: Reading, now: Date) -> Step {
        if let newID = reading.requestID, newID != requestID {
            requestID = newID
            startedAt = now
            lastStep = .asking
        }
        let elapsed = now.timeIntervalSince(startedAt)
        if let macName = syncingMacName(in: reading) {
            return elapsed >= Self.slowAfter ? .slow : .syncing(macName: macName)
        }
        return elapsed >= Self.noAnswerAfter ? .noAnswer : .asking
    }

    private func syncingMacName(in reading: Reading) -> String? {
        if let macs = reading.macs {
            return RemoteAvailability.current(macs, heartbeat: reading.heartbeat).first { $0.lastRequestID == requestID }?.name
        }
        guard case .syncing(let macName) = lastStep else { return nil }
        return macName
    }

    private static func isNewer(_ date: Date?, than start: Date?) -> Bool {
        guard let date else { return false }
        return start.map { date > $0 } ?? true
    }
}
