import Foundation

public struct MonthlySpend: Sendable, Equatable {
    public static let minimumProjectionDay = 3

    public let monthKey: String
    public let spent: Double
    public let dataThroughDay: String?
    public let dayOfMonth: Int
    public let daysInMonth: Int
    public let projected: Double?
    public let isEmpty: Bool

    public init(monthKey: String, spent: Double, dataThroughDay: String?, dayOfMonth: Int, daysInMonth: Int, projected: Double?, isEmpty: Bool) {
        self.monthKey = monthKey
        self.spent = spent
        self.dataThroughDay = dataThroughDay
        self.dayOfMonth = dayOfMonth
        self.daysInMonth = daysInMonth
        self.projected = projected
        self.isEmpty = isEmpty
    }

    public init(histories: [CostHistory], now: Date) {
        let included = histories.filter(\.isUSD)
        let latest = included.max { $0.anchorDay < $1.anchorDay }
        let calendar = latest?.calendar ?? CostCalendar(timeZone: .gmt)
        let today = calendar.dayKey(for: now)
        let month = String(today.prefix(7))

        var total = 0.0
        for history in included {
            for (date, day) in history.cost.dailyByDate where date.hasPrefix(month) && date <= today {
                total += day.effectiveCost
            }
        }

        let coverage = latest.map { min($0.anchorDay, today) }.flatMap { $0.hasPrefix(month) ? $0 : nil }
        let coverageDay = coverage.flatMap { Int($0.suffix(2)) }
        let length = calendar.daysInMonth(forDayKey: today) ?? 30
        monthKey = month
        spent = total
        dataThroughDay = coverage
        dayOfMonth = Int(today.suffix(2)) ?? 1
        daysInMonth = length
        projected = coverageDay.flatMap { $0 >= Self.minimumProjectionDay ? total / Double($0) * Double(length) : nil }
        isEmpty = included.isEmpty
    }
}

public struct BudgetStatus: Sendable, Equatable {
    public enum Level: Sendable, Equatable { case under, projectedOver, over }

    public let budget: Double
    public let spent: Double
    public let fraction: Double
    public let remaining: Double
    public let level: Level

    public init(spend: MonthlySpend, budget: Double) {
        self.budget = budget
        spent = spend.spent
        fraction = spend.spent / budget
        remaining = budget - spend.spent
        if spend.spent > budget {
            level = .over
        } else if let projected = spend.projected, projected > budget {
            level = .projectedOver
        } else {
            level = .under
        }
    }
}
