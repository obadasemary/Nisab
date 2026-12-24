public enum BridgeStatus: Sendable, Equatable {
    case starting, syncing, published, failed, skippedBusy

    private static let longestMenuError = 80

    public var text: String {
        switch self {
        case .starting: "Starting"
        case .syncing: "Syncing"
        case .published: "Published"
        case .failed: "Failed"
        case .skippedBusy: "Skipped, previous cycle still running"
        }
    }

    public func menuText(lastError: String?) -> String {
        switch self {
        case .published: "Up to date"
        case .syncing: "Syncing…"
        case .failed: lastError.map(Self.shortened) ?? "Sync failed"
        case .starting, .skippedBusy: text
        }
    }

    private static func shortened(_ error: String) -> String {
        error.count > longestMenuError ? "\(error.prefix(longestMenuError - 1))…" : error
    }
}

public enum LoginItemStatus: Sendable, Equatable {
    case enabled, needsApproval, notRegistered, notFound, offInDebug, unknown

    public var text: String {
        switch self {
        case .enabled: "Enabled"
        case .needsApproval: "Disabled in System Settings"
        case .notRegistered: "Not registered"
        case .notFound: "Not found"
        case .offInDebug: "Not registered by Debug builds"
        case .unknown: "Unknown"
        }
    }
}
