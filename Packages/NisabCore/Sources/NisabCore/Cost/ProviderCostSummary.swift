import Foundation

public struct DailySpend: Sendable, Equatable {
    public let dayKey: String
    public let cost: Double
    public let tokens: Int

    public init(dayKey: String, cost: Double, tokens: Int) {
        self.dayKey = dayKey
        self.cost = cost
        self.tokens = tokens
    }
}

public struct ModelSpend: Sendable, Equatable {
    public let modelName: String
    public let cost: Double
    public let tokens: Int

    public init(modelName: String, cost: Double, tokens: Int) {
        self.modelName = modelName
        self.cost = cost
        self.tokens = tokens
    }
}

extension CostDay {
    public var effectiveCost: Double {
        totalCost ?? modelBreakdowns.reduce(0) { $0 + ($1.cost ?? 0) }
    }
}

extension ProviderCost {
    public var dailyByDate: [String: CostDay] {
        Dictionary(daily.map { ($0.date, $0) }) { first, _ in first }
    }
}

public struct ProviderCostSummary: Sendable, Equatable {
    public static let windowDays = 30

    public let provider: String
    public let currencyCode: String
    public let capturedAt: Date
    public let anchorDay: String
    public let todayCost: Double?
    public let todayTokens: Int?
    public let windowCost: Double
    public let windowTokens: Int
    public let hasUnpricedUsage: Bool
    public let hasIncompleteData: Bool
    public let daily: [DailySpend]
    public let models: [ModelSpend]
    public let topModel: ModelSpend?
    public let tokenTypes: TokenTypeTotals

    public init(_ history: CostHistory, now: Date, windowEnd: String? = nil, days: Int = ProviderCostSummary.windowDays) {
        let cost = history.cost
        let calendar = history.calendar
        let anchor = history.anchorDay
        let keys = calendar.dayKeys(endingAt: windowEnd ?? anchor, count: days)
        let inWindow = Set(keys)
        let rows = cost.dailyByDate.filter { inWindow.contains($0.key) }

        let window = CostSummaryWindow(keys: keys, days: rows, coverage: cost.historyCoverageIsEstablished)

        provider = history.provider
        currencyCode = cost.currencyCode ?? "USD"
        capturedAt = history.capturedAt
        anchorDay = anchor
        let isToday = calendar.dayKey(for: now) == anchor
        todayCost = isToday ? cost.sessionCostUSD : nil
        todayTokens = isToday ? cost.sessionTokens : nil
        windowCost = window.daily.reduce(0) { $0 + $1.cost }
        windowTokens = window.daily.reduce(0) { $0 + $1.tokens }
        hasUnpricedUsage = window.hasUnpricedUsage
        hasIncompleteData = window.hasIncompleteData
        daily = window.daily
        models = window.models
        topModel = window.models.first { $0.cost > 0 }
        tokenTypes = TokenTypeTotals(days: Array(rows.values))
    }

    public func models(orderedBy measure: CostMeasure) -> [ModelSpend] {
        models.sorted { measure.precedes(($0.cost, $0.tokens, $0.modelName), ($1.cost, $1.tokens, $1.modelName)) }
    }

    public func topModel(for measure: CostMeasure) -> ModelSpend? {
        models(orderedBy: measure).first { measure == .cost ? $0.cost > 0 : $0.tokens > 0 }
    }
}
