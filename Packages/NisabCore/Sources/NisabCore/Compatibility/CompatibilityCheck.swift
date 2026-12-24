import Foundation

public enum CompatibilityVerdict: String, Sendable, Codable {
    case ok, degraded, unreadable
}

public struct ProviderShape: Sendable, Codable, Equatable {
    public let provider: String
    public let cliVersion: String
    public let hasPrimary: Bool
    public let hasSecondary: Bool

    public init(provider: String, cliVersion: String, hasPrimary: Bool, hasSecondary: Bool) {
        self.provider = provider
        self.cliVersion = cliVersion
        self.hasPrimary = hasPrimary
        self.hasSecondary = hasSecondary
    }
}

public struct UsageShape: Sendable, Codable, Equatable {
    public let helperBuild: String
    public let providers: [ProviderShape]
    public let keyPaths: [String]

    public init(helperBuild: String, providers: [ProviderShape], keyPaths: [String]) {
        self.helperBuild = helperBuild
        self.providers = providers
        self.keyPaths = keyPaths
    }
}

public enum DroppedItem: String, Sendable {
    case extraWindow, detailSection, detailRow, providerEntry

    public var label: String {
        switch self {
        case .extraWindow: "extra window"
        case .detailSection: "detail section"
        case .detailRow: "detail row"
        case .providerEntry: "provider entry"
        }
    }
}

public enum LostItem: String, Sendable {
    case provider, sessionLimit, weeklyLimit

    public var label: String {
        switch self {
        case .provider: "provider"
        case .sessionLimit: "session limit"
        case .weeklyLimit: "weekly limit"
        }
    }
}

public enum CompatibilityIssue: Sendable, Equatable {
    case unreadableProvider(String)
    case droppedItems(provider: String, item: DroppedItem, count: Int)
    case lostSinceUpdate(provider: String, item: LostItem, version: String)
    case outputUnreadable

    public var text: String {
        switch self {
        case .unreadableProvider(let provider):
            "\(Self.displayName(provider)): unreadable"
        case .droppedItems(let provider, let item, let count):
            "\(Self.displayName(provider)): \(count) \(item.label)\(count == 1 ? "" : "s") skipped"
        case .lostSinceUpdate(let provider, .provider, let version):
            "\(Self.displayName(provider)): missing in \(version)"
        case .lostSinceUpdate(let provider, let item, let version):
            "\(Self.displayName(provider)): \(item.label) missing in \(version)"
        case .outputUnreadable:
            "CodexBar output could not be read"
        }
    }

    private static func displayName(_ provider: String) -> String {
        provider == CompatibilityRules.unknownProvider ? "CodexBar" : provider.capitalized
    }
}

public struct CompatibilityReport: Sendable, Equatable {
    public let verdict: CompatibilityVerdict
    public let issues: [CompatibilityIssue]
    public let newKeyPaths: [String]
    public let baseline: UsageShape?

    public init(verdict: CompatibilityVerdict, issues: [CompatibilityIssue], newKeyPaths: [String], baseline: UsageShape?) {
        self.verdict = verdict
        self.issues = issues
        self.newKeyPaths = newKeyPaths
        self.baseline = baseline
    }

    public var issueLines: [String] {
        issues.prefix(CompatibilityRules.maxIssueLines).map(\.text)
    }
}

public enum CompatibilityCheck {
    public static func evaluate(
        json: Data,
        providers: [ProviderUsage],
        cliVersion: String,
        helperBuild: String,
        baseline: UsageShape?
    ) -> CompatibilityReport {
        guard let raw = (try? JSONSerialization.jsonObject(with: json)) as? [Any] else { return unreadable() }
        let matched = CompatibilityRules.match(raw: raw, providers: providers)
        let lost = CompatibilityRules.lostIssues(providers: providers, cliVersion: cliVersion, helperBuild: helperBuild, baseline: baseline)
        let issues = matched.issues + lost
        let newKeyPaths = CompatibilityRules.newKeyPaths(matched: matched.pairs, helperBuild: helperBuild, baseline: baseline)
        guard issues.isEmpty else {
            return CompatibilityReport(verdict: .degraded, issues: issues, newKeyPaths: newKeyPaths, baseline: baseline)
        }
        let merged = CompatibilityRules.mergedBaseline(matched: matched.pairs, cliVersion: cliVersion, helperBuild: helperBuild, baseline: baseline)
        return CompatibilityReport(verdict: .ok, issues: [], newKeyPaths: newKeyPaths, baseline: merged)
    }

    public static func unreadable() -> CompatibilityReport {
        CompatibilityReport(verdict: .unreadable, issues: [.outputUnreadable], newKeyPaths: [], baseline: nil)
    }
}
