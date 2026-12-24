import Foundation

public struct UsageSnapshot: Sendable, Equatable {
    public let generatedAt: Date
    public let cliVersion: String
    public let macName: String
    public let providers: [ProviderUsage]
    public let usageJSON: Data

    public init(generatedAt: Date, cliVersion: String, macName: String, usageJSON: Data) throws {
        self.generatedAt = generatedAt
        self.cliVersion = cliVersion
        self.macName = macName
        self.usageJSON = usageJSON
        self.providers = try CodexBarUsageDecoder.decode(usageJSON)
    }
}

public struct Heartbeat: Sendable, Equatable {
    public let lastSeenAt: Date
    public let macName: String
    public let helperVersion: String
    public let lastError: String?
    public let cliVersion: String?
    public let previousCliVersion: String?
    public let cliUpdatedAt: Date?
    public let compatibility: CompatibilityVerdict?
    public let compatibilityIssues: [String]

    public init(
        lastSeenAt: Date,
        macName: String,
        helperVersion: String,
        lastError: String?,
        cliVersion: String? = nil,
        previousCliVersion: String? = nil,
        cliUpdatedAt: Date? = nil,
        compatibility: CompatibilityVerdict? = nil,
        compatibilityIssues: [String] = []
    ) {
        self.lastSeenAt = lastSeenAt
        self.macName = macName
        self.helperVersion = helperVersion
        self.lastError = lastError
        self.cliVersion = cliVersion
        self.previousCliVersion = previousCliVersion
        self.cliUpdatedAt = cliUpdatedAt
        self.compatibility = compatibility
        self.compatibilityIssues = compatibilityIssues
    }
}

public struct HistoryPoint: Sendable, Equatable {
    public let capturedAt: Date
    public let provider: String
    public let sessionUsed: Double?
    public let weeklyUsed: Double?
    public let extraUsed: [Double]
    public let sessionResetsAt: Date?
    public let weeklyResetsAt: Date?
    public let paceDelta: Int?

    public init(_ usage: ProviderUsage, capturedAt: Date) {
        self.capturedAt = capturedAt
        self.provider = usage.provider
        self.sessionUsed = usage.primary?.usedPercent
        self.weeklyUsed = usage.secondary?.usedPercent
        self.extraUsed = usage.extraRateWindows.map(\.window.usedPercent)
        self.sessionResetsAt = usage.primary?.resetsAt
        self.weeklyResetsAt = usage.secondary?.resetsAt
        self.paceDelta = usage.secondaryPace?.deltaPercent
    }

    public var recordName: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMddHH"
        return "history-\(provider)-\(formatter.string(from: capturedAt))"
    }
}
