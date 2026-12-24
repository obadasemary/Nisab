import Foundation

public enum AlertRule: String, Sendable, Codable, CaseIterable {
    case weeklyDeficit = "weekly.deficit"
    case weeklyRunsOut = "weekly.runsOut"
    case sessionThreshold = "session.threshold"
    case sessionReset = "session.reset"
}

public struct AlertEvent: Sendable, Equatable, Codable, Identifiable {
    public var key: String
    public var firedAt: Date
    public var provider: String
    public var kind: AlertRule
    public var threshold: Double
    public var title: String
    public var body: String
    public var windowResetsAt: Date?

    public var id: String { key }

    public init(
        key: String,
        firedAt: Date,
        provider: String,
        kind: AlertRule,
        threshold: Double,
        title: String,
        body: String,
        windowResetsAt: Date?
    ) {
        self.key = key
        self.firedAt = firedAt
        self.provider = provider
        self.kind = kind
        self.threshold = threshold
        self.title = title
        self.body = body
        self.windowResetsAt = windowResetsAt
    }
}
