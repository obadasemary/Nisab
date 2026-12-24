import Foundation

public struct CostOverview: Sendable, Equatable {
    public let yesterday: DailySpend?
    public let isToday: Bool
    public let totalCost: Double
    public let totalTokens: Int
    public let todayCost: Double?
    public let todayTokens: Int?
    public let activeDays: Int
    public let topDriver: ModelMixEntry?
    public let providers: [ProviderShare]
    public let models: [ModelMixEntry]
    public let dayKeys: [String]
    public let daily: [ProviderDaySpend]
    public let hasUnpricedUsage: Bool
    public let hasIncompleteData: Bool
    public let excludedProviderCount: Int
    public let isEmpty: Bool

    public let tokenTypes: TokenTypeTotals
    public let firstDataDay: String?
    public let hasShortHistory: Bool
    public let dailyTotals: [DailySpend]

    public init(histories: [CostHistory], now: Date, days: Int = ProviderCostSummary.windowDays, timeZone: TimeZone = .current) {
        isToday = days == CostRange.today.days
        let calendar = CostCalendar(timeZone: timeZone)
        let todayKey = calendar.dayKey(for: now)
        let included = histories.filter(\.isUSD)
        excludedProviderCount = histories.count - included.count
        let latest = included.max(by: { $0.anchorDay < $1.anchorDay })
        let end = isToday ? todayKey : latest?.anchorDay
        let keys = isToday ? [todayKey] : latest.map { $0.calendar.dayKeys(endingAt: $0.anchorDay, count: days) } ?? []
        isEmpty = included.isEmpty || (isToday && !included.contains { $0.cost.dailyByDate[todayKey] != nil })
        yesterday = isToday ? Self.previousDay(included, calendar: calendar, today: todayKey) : nil
        let summaries = included.map { ProviderCostSummary($0, now: now, windowEnd: end, days: days) }
        let total = summaries.reduce(0) { $0 + $1.windowCost }
        let tokens = summaries.reduce(0) { $0 + $1.windowTokens }
        let sortedModels = Self.modelMix(summaries, total: total, tokens: tokens)
        let stacked = Self.stackedDaily(summaries, keys: keys)
        let todays = summaries.compactMap(\.todayCost)
        let todaysTokens = summaries.compactMap(\.todayTokens)
        let syncedKeys = Set(included.flatMap { $0.cost.daily.map(\.date) })

        totalCost = total
        totalTokens = tokens
        todayCost = isToday ? (isEmpty ? nil : total) : (todays.isEmpty ? nil : todays.reduce(0, +))
        todayTokens = isToday ? (isEmpty ? nil : tokens) : (todaysTokens.isEmpty ? nil : todaysTokens.reduce(0, +))
        activeDays = Set(stacked.filter { $0.cost > 0 || $0.tokens > 0 }.map(\.dayKey)).count
        topDriver = sortedModels.first.flatMap { $0.cost > 0 ? $0 : nil }
        providers = Self.providerShares(summaries, total: total, tokens: tokens)
        models = sortedModels
        dayKeys = keys
        daily = stacked
        hasUnpricedUsage = summaries.contains { $0.hasUnpricedUsage }
        hasIncompleteData = summaries.contains { $0.hasIncompleteData }
        tokenTypes = TokenTypeTotals(totals: summaries.map(\.tokenTypes))
        firstDataDay = syncedKeys.min()
        hasShortHistory = firstDataDay.map { first in keys.first.map { first > $0 } ?? false } ?? false
        dailyTotals = Self.dayTotals(stacked, keys: keys.filter { syncedKeys.contains($0) })
    }

    private static func previousDay(_ histories: [CostHistory], calendar: CostCalendar, today: String) -> DailySpend? {
        guard let key = calendar.dayKeys(endingAt: today, count: 2).first else { return nil }
        let rows = histories.compactMap { $0.cost.dailyByDate[key] }
        guard !rows.isEmpty else { return nil }
        return DailySpend(dayKey: key, cost: rows.reduce(0) { $0 + $1.effectiveCost }, tokens: rows.reduce(0) { $0 + ($1.totalTokens ?? 0) })
    }

    public func providers(orderedBy measure: CostMeasure) -> [ProviderShare] {
        providers.sorted { measure.precedes(($0.cost, $0.tokens, $0.provider), ($1.cost, $1.tokens, $1.provider)) }
    }

    public func models(orderedBy measure: CostMeasure) -> [ModelMixEntry] {
        models.sorted { measure.precedes(($0.cost, $0.tokens, $0.modelName), ($1.cost, $1.tokens, $1.modelName)) }
    }

    public func topDriver(for measure: CostMeasure) -> ModelMixEntry? {
        models(orderedBy: measure).first { measure == .cost ? $0.cost > 0 : $0.tokens > 0 }
    }

    private static func providerShares(_ summaries: [ProviderCostSummary], total: Double, tokens: Int) -> [ProviderShare] {
        summaries.map {
            ProviderShare(
                provider: $0.provider, cost: $0.windowCost, tokens: $0.windowTokens,
                share: total > 0 ? $0.windowCost / total : 0,
                tokenShare: tokens > 0 ? Double($0.windowTokens) / Double(tokens) : 0
            )
        }.sorted { CostMeasure.cost.precedes(($0.cost, $0.tokens, $0.provider), ($1.cost, $1.tokens, $1.provider)) }
    }

    private static func stackedDaily(_ summaries: [ProviderCostSummary], keys: [String]) -> [ProviderDaySpend] {
        var byDay: [String: [ProviderDaySpend]] = [:]
        for summary in summaries {
            for day in summary.daily {
                byDay[day.dayKey, default: []].append(
                    ProviderDaySpend(dayKey: day.dayKey, provider: summary.provider, cost: day.cost, tokens: day.tokens)
                )
            }
        }
        return keys.flatMap { byDay[$0] ?? [] }
    }

    private static func dayTotals(_ daily: [ProviderDaySpend], keys: [String]) -> [DailySpend] {
        var totals: [String: (cost: Double, tokens: Int)] = [:]
        for day in daily {
            let previous = totals[day.dayKey] ?? (0, 0)
            totals[day.dayKey] = (previous.cost + day.cost, previous.tokens + day.tokens)
        }
        return keys.reversed().map {
            DailySpend(dayKey: $0, cost: totals[$0]?.cost ?? 0, tokens: totals[$0]?.tokens ?? 0)
        }
    }

    private static func modelMix(_ summaries: [ProviderCostSummary], total: Double, tokens: Int) -> [ModelMixEntry] {
        var mix: [String: (providers: [String], cost: Double, tokens: Int)] = [:]
        for summary in summaries {
            for model in summary.models {
                var entry = mix[model.modelName] ?? ([], 0, 0)
                entry.providers.append(summary.provider)
                entry.cost += model.cost
                entry.tokens += model.tokens
                mix[model.modelName] = entry
            }
        }

        return mix
            .map { name, entry in
                ModelMixEntry(
                    modelName: name,
                    providers: entry.providers,
                    cost: entry.cost,
                    tokens: entry.tokens,
                    share: total > 0 ? entry.cost / total : 0,
                    tokenShare: tokens > 0 ? Double(entry.tokens) / Double(tokens) : 0
                )
            }
            .sorted {
                if $0.cost != $1.cost { return $0.cost > $1.cost }
                if $0.tokens != $1.tokens { return $0.tokens > $1.tokens }
                return $0.modelName < $1.modelName
            }
    }
}
