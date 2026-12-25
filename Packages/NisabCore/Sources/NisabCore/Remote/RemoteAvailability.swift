import Foundation

public enum RemoteAvailability: String, Sendable {
    case unknown, needsUpdate, off, on

    private static let longestSilence: TimeInterval = 3 * 86_400

    public init(macs: [RemoteMac], heartbeat: Heartbeat?) {
        let current = Self.current(macs, heartbeat: heartbeat)
        if heartbeat == nil {
            self = .unknown
        } else if current.isEmpty {
            self = .needsUpdate
        } else {
            self = current.contains(where: \.allowsSync) ? .on : .off
        }
    }

    public static func current(_ macs: [RemoteMac], heartbeat: Heartbeat?) -> [RemoteMac] {
        guard let heartbeat else { return [] }
        return macs.filter { heartbeat.lastSeenAt.timeIntervalSince($0.updatedAt) <= longestSilence }
    }
}
