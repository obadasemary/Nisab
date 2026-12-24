public struct ProviderShare: Sendable, Equatable {
    public let provider: String
    public let cost: Double
    public let tokens: Int
    public let share: Double
    public let tokenShare: Double

    public init(provider: String, cost: Double, tokens: Int, share: Double, tokenShare: Double = 0) {
        self.provider = provider
        self.cost = cost
        self.tokens = tokens
        self.share = share
        self.tokenShare = tokenShare
    }
}

public struct ModelMixEntry: Sendable, Equatable {
    public let modelName: String
    public let providers: [String]
    public let cost: Double
    public let tokens: Int
    public let share: Double
    public let tokenShare: Double

    public init(modelName: String, providers: [String], cost: Double, tokens: Int, share: Double, tokenShare: Double = 0) {
        self.modelName = modelName
        self.providers = providers
        self.cost = cost
        self.tokens = tokens
        self.share = share
        self.tokenShare = tokenShare
    }
}

public struct ProviderDaySpend: Sendable, Equatable {
    public let dayKey: String
    public let provider: String
    public let cost: Double
    public let tokens: Int

    public init(dayKey: String, provider: String, cost: Double, tokens: Int) {
        self.dayKey = dayKey
        self.provider = provider
        self.cost = cost
        self.tokens = tokens
    }
}
