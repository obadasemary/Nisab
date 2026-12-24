public struct TokenTypeTotals: Sendable, Equatable {
    public let inputTokens: Int?
    public let outputTokens: Int?
    public let cacheReadTokens: Int?
    public let cacheCreationTokens: Int?
    public let reasoningTokens: Int?

    public init(
        inputTokens: Int? = nil,
        outputTokens: Int? = nil,
        cacheReadTokens: Int? = nil,
        cacheCreationTokens: Int? = nil,
        reasoningTokens: Int? = nil
    ) {
        self.inputTokens = inputTokens
        self.outputTokens = outputTokens
        self.cacheReadTokens = cacheReadTokens
        self.cacheCreationTokens = cacheCreationTokens
        self.reasoningTokens = reasoningTokens
    }

    init(days: [CostDay]) {
        inputTokens = Self.sum(days, at: \.inputTokens)
        outputTokens = Self.sum(days, at: \.outputTokens)
        cacheReadTokens = Self.sum(days, at: \.cacheReadTokens)
        cacheCreationTokens = Self.sum(days, at: \.cacheCreationTokens)
        reasoningTokens = Self.sum(days, at: \.reasoningTokens)
    }

    init(totals: [TokenTypeTotals]) {
        inputTokens = Self.sum(totals, at: \.inputTokens)
        outputTokens = Self.sum(totals, at: \.outputTokens)
        cacheReadTokens = Self.sum(totals, at: \.cacheReadTokens)
        cacheCreationTokens = Self.sum(totals, at: \.cacheCreationTokens)
        reasoningTokens = Self.sum(totals, at: \.reasoningTokens)
    }

    private static func sum<Element>(_ values: [Element], at key: KeyPath<Element, Int?>) -> Int? {
        values.reduce(nil) { total, element in
            guard let value = element[keyPath: key] else { return total }
            return (total ?? 0) + value
        }
    }
}
