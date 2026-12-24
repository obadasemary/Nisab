import Foundation

public struct HeatmapDay: Sendable, Equatable {
    public let dayKey: String
    public let tokens: Int?
    public let level: Int?
    public let week: Int
    public let weekday: Int

    public init(dayKey: String, tokens: Int?, level: Int?, week: Int, weekday: Int) {
        self.dayKey = dayKey
        self.tokens = tokens
        self.level = level
        self.week = week
        self.weekday = weekday
    }
}

public struct TokenHeatmap: Sendable, Equatable {
    public static let dayCount = 365

    public let days: [HeatmapDay]
    public let totalTokens: Int
    public let activeDays: Int
    public let maxTokens: Int
    public let isEmpty: Bool

    public init(days: [HeatmapDay], totalTokens: Int, activeDays: Int, maxTokens: Int, isEmpty: Bool) {
        self.days = days
        self.totalTokens = totalTokens
        self.activeDays = activeDays
        self.maxTokens = maxTokens
        self.isEmpty = isEmpty
    }

    public init(histories: [CostHistory], now: Date) {
        guard let latest = histories.max(by: { $0.anchorDay < $1.anchorDay }) else {
            self.init(days: [], totalTokens: 0, activeDays: 0, maxTokens: 0, isEmpty: true)
            return
        }

        let calendar = latest.calendar
        let keys = calendar.dayKeys(endingAt: calendar.dayKey(for: now), count: Self.dayCount)
        let tables = histories.map(\.cost.dailyByDate)
        let earliest = tables.compactMap { $0.keys.min() }.min()
        let newest = latest.anchorDay

        let tokens: [Int?] = keys.map { key in
            guard let earliest, key >= earliest, key <= newest else { return nil }
            return tables.reduce(0) { $0 + ($1[key]?.totalTokens ?? 0) }
        }

        let nonZero = tokens.compactMap { $0 }.filter { $0 > 0 }.sorted()
        let thresholds = Self.thresholds(nonZero)
        let firstWeekday = keys.first.flatMap { calendar.weekday(forDayKey: $0) } ?? 1

        let built = keys.enumerated().map { index, key in
            HeatmapDay(
                dayKey: key,
                tokens: tokens[index],
                level: tokens[index].map { Self.level(for: $0, thresholds: thresholds) },
                week: (index + firstWeekday - 1) / 7,
                weekday: calendar.weekday(forDayKey: key) ?? 1
            )
        }
        self.init(days: built, totalTokens: nonZero.reduce(0, +), activeDays: nonZero.count, maxTokens: nonZero.last ?? 0, isEmpty: tokens.allSatisfy { $0 == nil })
    }

    private static func thresholds(_ sorted: [Int]) -> [Int]? {
        guard sorted.count >= 4 else { return nil }
        return [sorted[sorted.count / 4], sorted[sorted.count / 2], sorted[sorted.count * 3 / 4]]
    }

    private static func level(for tokens: Int, thresholds: [Int]?) -> Int {
        guard tokens > 0 else { return 0 }
        guard let thresholds else { return 4 }
        if tokens <= thresholds[0] { return 1 }
        if tokens <= thresholds[1] { return 2 }
        if tokens <= thresholds[2] { return 3 }
        return 4
    }
}
