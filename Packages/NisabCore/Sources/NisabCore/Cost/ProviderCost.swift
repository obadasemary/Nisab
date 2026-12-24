import Foundation

public struct ModelCost: Sendable, Codable, Equatable {
    public let modelName: String
    public let cost: Double?
    public let totalTokens: Int?
    public let incompleteRequestCount: Int?

    public init(modelName: String, cost: Double? = nil, totalTokens: Int? = nil, incompleteRequestCount: Int? = nil) {
        self.modelName = modelName
        self.cost = cost
        self.totalTokens = totalTokens
        self.incompleteRequestCount = incompleteRequestCount
    }
}

public struct CostDay: Sendable, Codable, Equatable {
    public let date: String
    public let inputTokens: Int?
    public let outputTokens: Int?
    public let cacheReadTokens: Int?
    public let cacheCreationTokens: Int?
    public let reasoningTokens: Int?
    public let totalTokens: Int?
    public let totalCost: Double?
    public let incompleteRequestCount: Int?
    public let modelBreakdowns: [ModelCost]

    public init(
        date: String,
        inputTokens: Int? = nil,
        outputTokens: Int? = nil,
        cacheReadTokens: Int? = nil,
        cacheCreationTokens: Int? = nil,
        reasoningTokens: Int? = nil,
        totalTokens: Int? = nil,
        totalCost: Double? = nil,
        incompleteRequestCount: Int? = nil,
        modelBreakdowns: [ModelCost] = []
    ) {
        self.date = date
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheReadTokens = cacheReadTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.reasoningTokens = reasoningTokens
        self.totalTokens = totalTokens
        self.totalCost = totalCost
        self.incompleteRequestCount = incompleteRequestCount
        self.modelBreakdowns = modelBreakdowns
    }

    private enum CodingKeys: String, CodingKey {
        case date, inputTokens, outputTokens, cacheReadTokens, cacheCreationTokens, reasoningTokens
        case totalTokens, totalCost, incompleteRequestCount, modelBreakdowns
    }

    public init(from decoder: any Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)
        date = try root.decode(String.self, forKey: .date)
        inputTokens = try root.decodeIfPresent(Int.self, forKey: .inputTokens)
        outputTokens = try root.decodeIfPresent(Int.self, forKey: .outputTokens)
        cacheReadTokens = try root.decodeIfPresent(Int.self, forKey: .cacheReadTokens)
        cacheCreationTokens = try root.decodeIfPresent(Int.self, forKey: .cacheCreationTokens)
        reasoningTokens = try root.decodeIfPresent(Int.self, forKey: .reasoningTokens)
        totalTokens = try root.decodeIfPresent(Int.self, forKey: .totalTokens)
        totalCost = try root.decodeIfPresent(Double.self, forKey: .totalCost)
        incompleteRequestCount = try root.decodeIfPresent(Int.self, forKey: .incompleteRequestCount)
        modelBreakdowns = try root.decodeIfPresent([ModelCost].self, forKey: .modelBreakdowns) ?? []
    }
}

public struct CostTotals: Sendable, Codable, Equatable {
    public let inputTokens: Int?
    public let outputTokens: Int?
    public let cacheReadTokens: Int?
    public let cacheCreationTokens: Int?
    public let reasoningTokens: Int?
    public let totalTokens: Int?
    public let totalCost: Double?

    public init(
        inputTokens: Int? = nil,
        outputTokens: Int? = nil,
        cacheReadTokens: Int? = nil,
        cacheCreationTokens: Int? = nil,
        reasoningTokens: Int? = nil,
        totalTokens: Int? = nil,
        totalCost: Double? = nil
    ) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheReadTokens = cacheReadTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.reasoningTokens = reasoningTokens
        self.totalTokens = totalTokens
        self.totalCost = totalCost
    }
}

public struct ProviderCost: Sendable, Codable, Equatable {
    public static let unreadableMessage = "Cost data from CodexBar could not be read"

    public let provider: String
    public let source: String?
    public let updatedAt: Date?
    public let currencyCode: String?
    public let historyDays: Int?
    public let sessionTokens: Int?
    public let sessionCostUSD: Double?
    public let last30DaysTokens: Int?
    public let last30DaysCostUSD: Double?
    public let meteredCostUSD: Double?
    public let provenance: String?
    public let historyCoverageIsEstablished: Bool?
    public let incompleteRequestCount: Int?
    public let totals: CostTotals?
    public let daily: [CostDay]
    public let error: String?

    public init(
        provider: String,
        source: String? = nil,
        updatedAt: Date? = nil,
        currencyCode: String? = nil,
        historyDays: Int? = nil,
        sessionTokens: Int? = nil,
        sessionCostUSD: Double? = nil,
        last30DaysTokens: Int? = nil,
        last30DaysCostUSD: Double? = nil,
        meteredCostUSD: Double? = nil,
        provenance: String? = nil,
        historyCoverageIsEstablished: Bool? = nil,
        incompleteRequestCount: Int? = nil,
        totals: CostTotals? = nil,
        daily: [CostDay] = [],
        error: String? = nil
    ) {
        self.provider = provider
        self.source = source
        self.updatedAt = updatedAt
        self.currencyCode = currencyCode
        self.historyDays = historyDays
        self.sessionTokens = sessionTokens
        self.sessionCostUSD = sessionCostUSD
        self.last30DaysTokens = last30DaysTokens
        self.last30DaysCostUSD = last30DaysCostUSD
        self.meteredCostUSD = meteredCostUSD
        self.provenance = provenance
        self.historyCoverageIsEstablished = historyCoverageIsEstablished
        self.incompleteRequestCount = incompleteRequestCount
        self.totals = totals
        self.daily = daily
        self.error = error
    }

    private enum CodingKeys: String, CodingKey {
        case provider, source, updatedAt, currencyCode, historyDays, sessionTokens, sessionCostUSD
        case last30DaysTokens, last30DaysCostUSD, meteredCostUSD, provenance
        case historyCoverageIsEstablished, incompleteRequestCount, totals, daily, error
    }

    private enum ErrorPayloadKeys: String, CodingKey {
        case message
    }

    public init(from decoder: any Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)
        provider = try root.decode(String.self, forKey: .provider)
        source = try root.decodeIfPresent(String.self, forKey: .source)
        updatedAt = try root.decodeIfPresent(Date.self, forKey: .updatedAt)
        currencyCode = try root.decodeIfPresent(String.self, forKey: .currencyCode)
        historyDays = try root.decodeIfPresent(Int.self, forKey: .historyDays)
        sessionTokens = try root.decodeIfPresent(Int.self, forKey: .sessionTokens)
        sessionCostUSD = try root.decodeIfPresent(Double.self, forKey: .sessionCostUSD)
        last30DaysTokens = try root.decodeIfPresent(Int.self, forKey: .last30DaysTokens)
        last30DaysCostUSD = try root.decodeIfPresent(Double.self, forKey: .last30DaysCostUSD)
        meteredCostUSD = try root.decodeIfPresent(Double.self, forKey: .meteredCostUSD)
        provenance = try root.decodeIfPresent(String.self, forKey: .provenance)
        historyCoverageIsEstablished = try root.decodeIfPresent(Bool.self, forKey: .historyCoverageIsEstablished)
        incompleteRequestCount = try root.decodeIfPresent(Int.self, forKey: .incompleteRequestCount)
        totals = try root.decodeIfPresent(CostTotals.self, forKey: .totals)
        daily = try root.decodeIfPresent([CostDay].self, forKey: .daily) ?? []
        error = Self.reportedError(in: root)
    }

    public static let unspecifiedErrorMessage = "Cost data from CodexBar reported an error"

    private static func reportedError(in root: KeyedDecodingContainer<CodingKeys>) -> String? {
        guard root.contains(.error), !((try? root.decodeNil(forKey: .error)) ?? false) else { return nil }
        if let text = try? root.decodeIfPresent(String.self, forKey: .error) {
            return text
        }
        let payload = try? root.nestedContainer(keyedBy: ErrorPayloadKeys.self, forKey: .error)
        return ((try? payload?.decodeIfPresent(String.self, forKey: .message)) ?? nil) ?? unspecifiedErrorMessage
    }

    public func encode(to encoder: any Encoder) throws {
        var root = encoder.container(keyedBy: CodingKeys.self)
        try root.encode(provider, forKey: .provider)
        try root.encodeIfPresent(source, forKey: .source)
        try root.encodeIfPresent(updatedAt, forKey: .updatedAt)
        try root.encodeIfPresent(currencyCode, forKey: .currencyCode)
        try root.encodeIfPresent(historyDays, forKey: .historyDays)
        try root.encodeIfPresent(sessionTokens, forKey: .sessionTokens)
        try root.encodeIfPresent(sessionCostUSD, forKey: .sessionCostUSD)
        try root.encodeIfPresent(last30DaysTokens, forKey: .last30DaysTokens)
        try root.encodeIfPresent(last30DaysCostUSD, forKey: .last30DaysCostUSD)
        try root.encodeIfPresent(meteredCostUSD, forKey: .meteredCostUSD)
        try root.encodeIfPresent(provenance, forKey: .provenance)
        try root.encodeIfPresent(historyCoverageIsEstablished, forKey: .historyCoverageIsEstablished)
        try root.encodeIfPresent(incompleteRequestCount, forKey: .incompleteRequestCount)
        try root.encodeIfPresent(totals, forKey: .totals)
        try root.encode(daily, forKey: .daily)
        try root.encodeIfPresent(error, forKey: .error)
    }
}
