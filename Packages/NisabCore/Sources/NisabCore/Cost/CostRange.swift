import Foundation

public enum CostRange: Int, CaseIterable, Sendable {
    case today = 1
    case week = 7
    case month = 30
    case quarter = 90
    case halfYear = 180

    public func label(locale: Locale = DisplayLocale.current) -> String {
        guard self != .today else {
            return String(localized: LocalizedStringResource("range.today", defaultValue: "Today", locale: locale, bundle: .core, comment: "Choice of period"))
        }
        return String(localized: LocalizedStringResource("range.days", defaultValue: "\(days) days", locale: locale, bundle: .core, comment: "Choice of period"))
    }

    public var days: Int { rawValue }

    public static func available(histories: [CostHistory]) -> [CostRange] {
        let included = histories.filter(\.isUSD)
        guard let latest = included.max(by: { $0.anchorDay < $1.anchorDay }),
              let first = latest.calendar.dayKeys(endingAt: latest.anchorDay, count: quarter.days).first else {
            return [.today, .week, .month, .quarter]
        }
        let hasOlderDay = included.contains { $0.cost.daily.contains { $0.date < first } }
        return hasOlderDay ? allCases : [.today, .week, .month, .quarter]
    }

    public func effective(histories: [CostHistory]) -> CostRange {
        let ranges = Self.available(histories: histories)
        return ranges.contains(self) ? self : ranges.last ?? .quarter
    }
}

public enum CostMeasure: String, CaseIterable, Sendable {
    case cost
    case tokens

    func precedes(_ lhs: (cost: Double, tokens: Int, name: String), _ rhs: (cost: Double, tokens: Int, name: String)) -> Bool {
        if self == .tokens, lhs.tokens != rhs.tokens { return lhs.tokens > rhs.tokens }
        if lhs.cost != rhs.cost { return lhs.cost > rhs.cost }
        if lhs.tokens != rhs.tokens { return lhs.tokens > rhs.tokens }
        return lhs.name < rhs.name
    }
}
