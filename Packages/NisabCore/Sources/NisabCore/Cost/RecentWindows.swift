import Foundation

public struct WindowSpend: Sendable, Equatable {
    public let offset: Int
    public let start: Date
    public let end: Date
    public let cost: Double
    public let tokens: Int

    public init(offset: Int, start: Date, end: Date, cost: Double, tokens: Int) {
        self.offset = offset
        self.start = start
        self.end = end
        self.cost = cost
        self.tokens = tokens
    }
}

public enum RecentWindows {
    private static let weekMinutes = 7 * 24 * 60
    private static let dayMinutes = 24 * 60

    public static func estimate(_ history: CostHistory, window: RateWindow, now: Date, count: Int = 4) -> [WindowSpend] {
        guard let resetsAt = window.resetsAt, resetsAt.timeIntervalSince1970.isFinite else { return [] }
        let duration = TimeInterval(normalizedMinutes(window.windowMinutes) * 60)
        let currentEnd = currentWindowEnd(resetsAt: resetsAt, duration: duration, now: now)
        let calendar = history.calendar
        let historyDays = history.cost.historyDays ?? 365
        let historyStart = calendar.dayKeys(endingAt: history.anchorDay, count: max(1, historyDays)).first
            .flatMap { calendar.interval(forDayKey: $0)?.start }
        let earliestKey = calendar.dayKey(for: currentEnd.addingTimeInterval(-duration * TimeInterval(max(1, min(count, 8))) - 2 * 86_400))
        let days = history.cost.daily.filter { $0.date >= earliestKey }.compactMap { day in
            calendar.interval(forDayKey: day.date).map { (interval: $0, day: day) }
        }

        var windows: [WindowSpend] = []
        for offset in 0..<max(1, min(count, 8)) {
            let end = currentEnd.addingTimeInterval(-duration * TimeInterval(offset))
            let start = end.addingTimeInterval(-duration)
            if offset > 0, let historyStart, start < historyStart { break }
            let inside = days.filter { $0.interval.start >= start && $0.interval.end <= end }
            windows.append(WindowSpend(
                offset: offset,
                start: start,
                end: end,
                cost: inside.reduce(0) { $0 + ($1.day.totalCost ?? 0) },
                tokens: inside.reduce(0) { $0 + ($1.day.totalTokens ?? 0) }
            ))
        }
        return windows
    }

    private static func normalizedMinutes(_ minutes: Int?) -> Int {
        guard let minutes, (weekMinutes - dayMinutes)...(weekMinutes + dayMinutes) ~= minutes else { return weekMinutes }
        return minutes
    }

    private static func currentWindowEnd(resetsAt: Date, duration: TimeInterval, now: Date) -> Date {
        guard resetsAt <= now else { return resetsAt }
        let periods = floor(now.timeIntervalSince(resetsAt) / duration) + 1
        return resetsAt.addingTimeInterval(periods * duration)
    }
}
