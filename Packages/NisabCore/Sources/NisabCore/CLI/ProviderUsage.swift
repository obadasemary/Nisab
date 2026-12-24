import Foundation

public struct RateWindow: Sendable, Codable, Equatable {
    public let usedPercent: Double
    public let resetsAt: Date?
    public let windowMinutes: Int?
    public let resetDescription: String?

    public init(usedPercent: Double, resetsAt: Date? = nil, windowMinutes: Int? = nil, resetDescription: String? = nil) {
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.windowMinutes = windowMinutes
        self.resetDescription = resetDescription
    }
}

public struct ExtraRateWindow: Sendable, Codable, Equatable {
    public let id: String
    public let title: String
    public let window: RateWindow

    public init(id: String, title: String, window: RateWindow) {
        self.id = id
        self.title = title
        self.window = window
    }
}

public enum PaceStage: String, Sendable, Codable, Equatable {
    case farBehind, behind, slightlyBehind, onTrack, slightlyAhead, ahead, farAhead, unknown

    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = PaceStage(rawValue: raw) ?? .unknown
    }
}

public struct Pace: Sendable, Codable, Equatable {
    public let deltaPercent: Int
    public let expectedUsedPercent: Int
    public let etaSeconds: Int?
    public let willLastToReset: Bool
    public let stage: PaceStage
    public let summary: String

    public init(deltaPercent: Int, expectedUsedPercent: Int, etaSeconds: Int? = nil, willLastToReset: Bool, stage: PaceStage, summary: String) {
        self.deltaPercent = deltaPercent
        self.expectedUsedPercent = expectedUsedPercent
        self.etaSeconds = etaSeconds
        self.willLastToReset = willLastToReset
        self.stage = stage
        self.summary = summary
    }

    private enum CodingKeys: String, CodingKey {
        case deltaPercent, expectedUsedPercent, etaSeconds, willLastToReset, stage, summary
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        deltaPercent = try container.decodeRounded(forKey: .deltaPercent)
        expectedUsedPercent = try container.decodeRounded(forKey: .expectedUsedPercent)
        etaSeconds = try container.decodeRoundedIfPresent(forKey: .etaSeconds)
        willLastToReset = try container.decode(Bool.self, forKey: .willLastToReset)
        stage = try container.decode(PaceStage.self, forKey: .stage)
        summary = try container.decode(String.self, forKey: .summary)
    }
}

public struct Identity: Sendable, Codable, Equatable {
    public let accountEmail: String?
    public let loginMethod: String?
    public let accountOrganization: String?

    public init(accountEmail: String? = nil, loginMethod: String? = nil, accountOrganization: String? = nil) {
        self.accountEmail = accountEmail
        self.loginMethod = loginMethod
        self.accountOrganization = accountOrganization
    }
}

public struct DetailRow: Sendable, Codable, Equatable {
    public let id: String?
    public let label: String
    public let value: String
    public let secondaryValue: String?

    public init(id: String? = nil, label: String, value: String, secondaryValue: String? = nil) {
        self.id = id
        self.label = label
        self.value = value
        self.secondaryValue = secondaryValue
    }
}

public struct DetailSection: Sendable, Codable, Equatable {
    public let title: String?
    public let rows: [DetailRow]

    public init(title: String? = nil, rows: [DetailRow]) {
        self.title = title
        self.rows = rows
    }

    private enum CodingKeys: String, CodingKey {
        case title, rows
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        rows = try container.decodeLossy(DetailRow.self, forKey: .rows)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(title, forKey: .title)
        try container.encode(rows, forKey: .rows)
    }
}

public struct ResetCredits: Sendable, Codable, Equatable {
    public let available: Int
    public let nextExpiresAt: Date?

    public init(available: Int, nextExpiresAt: Date? = nil) {
        self.available = available
        self.nextExpiresAt = nextExpiresAt
    }
}

public struct ProviderUsage: Sendable, Codable, Equatable {
    public let provider: String
    public let source: String?
    public let updatedAt: Date?
    public let error: String?
    public let primary: RateWindow?
    public let secondary: RateWindow?
    public let extraRateWindows: [ExtraRateWindow]
    public let primaryLabel: String
    public let secondaryLabel: String
    public let primaryPace: Pace?
    public let secondaryPace: Pace?
    public let identity: Identity?
    public let subscriptionRenewsAt: Date?
    public let details: [DetailSection]
    public let resetCredits: ResetCredits?
}

extension ProviderUsage {
    static let unreadableMessage = "Unreadable data from CodexBar"

    static func errorCard(provider: String, message: String) -> ProviderUsage {
        ProviderUsage(
            provider: provider,
            source: nil,
            updatedAt: nil,
            error: message,
            primary: nil,
            secondary: nil,
            extraRateWindows: [],
            primaryLabel: defaultPrimaryLabel,
            secondaryLabel: defaultSecondaryLabel,
            primaryPace: nil,
            secondaryPace: nil,
            identity: nil,
            subscriptionRenewsAt: nil,
            details: [],
            resetCredits: nil
        )
    }

    static let missingUsageMessage = "No usage data"
    public static let defaultPrimaryLabel = "Session"
    static let defaultSecondaryLabel = "Weekly"

    private enum CodingKeys: String, CodingKey {
        case provider, source, error, usage, pace, rateWindowLabels, resetCredits
    }

    private enum UsageKeys: String, CodingKey {
        case updatedAt, primary, secondary, extraRateWindows, identity, subscriptionRenewsAt, details
    }

    private enum PairKeys: String, CodingKey {
        case primary, secondary
    }

    public init(from decoder: any Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)
        provider = try root.decode(String.self, forKey: .provider)
        source = try root.decodeIfPresent(String.self, forKey: .source)
        resetCredits = (try? root.decodeIfPresent(ResetCredits.self, forKey: .resetCredits)) ?? nil

        let labels = try root.nestedContainerIfPresent(keyedBy: PairKeys.self, forKey: .rateWindowLabels)
        primaryLabel = try labels?.decodeIfPresent(String.self, forKey: .primary) ?? Self.defaultPrimaryLabel
        secondaryLabel = try labels?.decodeIfPresent(String.self, forKey: .secondary) ?? Self.defaultSecondaryLabel

        let reportedError = Self.reportedError(in: root)
        let hasUsage = try root.contains(.usage) && !root.decodeNil(forKey: .usage) && reportedError == nil
        guard hasUsage else {
            error = reportedError ?? Self.missingUsageMessage
            updatedAt = nil
            primary = nil
            secondary = nil
            extraRateWindows = []
            primaryPace = nil
            secondaryPace = nil
            identity = nil
            subscriptionRenewsAt = nil
            details = []
            return
        }

        error = nil
        let usage = try root.nestedContainer(keyedBy: UsageKeys.self, forKey: .usage)
        updatedAt = try usage.decodeIfPresent(Date.self, forKey: .updatedAt)
        primary = try usage.decodeIfPresent(RateWindow.self, forKey: .primary)
        secondary = try usage.decodeIfPresent(RateWindow.self, forKey: .secondary)
        extraRateWindows = try usage.decodeLossy(ExtraRateWindow.self, forKey: .extraRateWindows)
        identity = try usage.decodeIfPresent(Identity.self, forKey: .identity)
        subscriptionRenewsAt = try usage.decodeIfPresent(Date.self, forKey: .subscriptionRenewsAt)
        details = try usage.decodeLossy(DetailSection.self, forKey: .details)

        let pace = try root.nestedContainerIfPresent(keyedBy: PairKeys.self, forKey: .pace)
        primaryPace = try pace?.decodeIfPresent(Pace.self, forKey: .primary)
        secondaryPace = try pace?.decodeIfPresent(Pace.self, forKey: .secondary)
    }

    private enum ErrorPayloadKeys: String, CodingKey {
        case message
    }

    static func reportedError(from decoder: any Decoder) -> String? {
        guard let root = try? decoder.container(keyedBy: CodingKeys.self) else { return nil }
        return reportedError(in: root)
    }

    private static func reportedError(in root: KeyedDecodingContainer<CodingKeys>) -> String? {
        if let text = try? root.decodeIfPresent(String.self, forKey: .error) {
            return text
        }
        let payload = try? root.nestedContainer(keyedBy: ErrorPayloadKeys.self, forKey: .error)
        return (try? payload?.decodeIfPresent(String.self, forKey: .message)) ?? nil
    }

    public func encode(to encoder: any Encoder) throws {
        var root = encoder.container(keyedBy: CodingKeys.self)
        try root.encode(provider, forKey: .provider)
        try root.encodeIfPresent(source, forKey: .source)
        try root.encodeIfPresent(resetCredits, forKey: .resetCredits)

        var labels = root.nestedContainer(keyedBy: PairKeys.self, forKey: .rateWindowLabels)
        try labels.encode(primaryLabel, forKey: .primary)
        try labels.encode(secondaryLabel, forKey: .secondary)

        if let error {
            try root.encode(error, forKey: .error)
            return
        }

        var usage = root.nestedContainer(keyedBy: UsageKeys.self, forKey: .usage)
        try usage.encodeIfPresent(updatedAt, forKey: .updatedAt)
        try usage.encodeIfPresent(primary, forKey: .primary)
        try usage.encodeIfPresent(secondary, forKey: .secondary)
        try usage.encode(extraRateWindows, forKey: .extraRateWindows)
        try usage.encodeIfPresent(identity, forKey: .identity)
        try usage.encodeIfPresent(subscriptionRenewsAt, forKey: .subscriptionRenewsAt)
        try usage.encode(details, forKey: .details)

        var pace = root.nestedContainer(keyedBy: PairKeys.self, forKey: .pace)
        try pace.encodeIfPresent(primaryPace, forKey: .primary)
        try pace.encodeIfPresent(secondaryPace, forKey: .secondary)
    }
}

private struct Lossy<Element: Decodable>: Decodable {
    let value: Element?

    init(from decoder: any Decoder) {
        value = try? Element(from: decoder)
    }
}

extension KeyedDecodingContainer {
    func decodeLossy<Element: Decodable>(_ type: Element.Type, forKey key: Key) throws -> [Element] {
        guard contains(key), try !decodeNil(forKey: key) else { return [] }
        return try decode([Lossy<Element>].self, forKey: key).compactMap(\.value)
    }
}

private extension KeyedDecodingContainer {
    func decodeRounded(forKey key: Key) throws -> Int {
        try Self.rounded(decode(Double.self, forKey: key), forKey: key, in: self)
    }

    func decodeRoundedIfPresent(forKey key: Key) throws -> Int? {
        try decodeIfPresent(Double.self, forKey: key).map { try Self.rounded($0, forKey: key, in: self) }
    }

    static func rounded(_ value: Double, forKey key: Key, in container: Self) throws -> Int {
        let rounded = value.rounded()
        guard rounded.isFinite, rounded >= Double(Int.min), rounded < Double(Int.max) else {
            throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Number out of range for Int")
        }
        return Int(rounded)
    }

    func nestedContainerIfPresent<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) throws -> KeyedDecodingContainer<NestedKey>? {
        guard contains(key), try !decodeNil(forKey: key) else { return nil }
        return try nestedContainer(keyedBy: type, forKey: key)
    }
}
