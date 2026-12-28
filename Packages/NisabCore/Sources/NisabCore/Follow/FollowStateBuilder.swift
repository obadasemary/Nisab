import Foundation

public struct FollowReading: Equatable, Sendable {
    public let usage: ProviderUsage
    public let observedAt: Date

    public init(usage: ProviderUsage, observedAt: Date) {
        self.usage = usage
        self.observedAt = observedAt
    }
}

public enum FollowStateBuilder {
    public static func state(
        choice: FollowChoice, readings: [String: FollowReading], published: FollowState?, oldReadingShows: OldReadingShows, now: Date
    ) -> FollowState? {
        let rows = choice.providers.compactMap { provider in
            row(reading: readings[provider], published: published?.rows.first { $0.provider == provider }, now: now)
        }
        guard !rows.isEmpty else { return nil }
        return FollowState(
            rows: rows.map { $0.keepingRunOut(rows.count == 1, now: now) }, preparedAt: now, oldReadingShows: oldReadingShows
        )
    }

    private static func row(reading: FollowReading?, published: FollowRow?, now: Date) -> FollowRow? {
        guard let reading,
              reading.observedAt == published?.observedAt || ReadingOrder.accepts(reading.observedAt, over: published?.observedAt, now: now),
              let row = FollowRow(reading)
        else { return published }
        return row
    }
}

private extension FollowRow {
    init?(_ reading: FollowReading) {
        let usage = reading.usage
        guard usage.error == nil, let limit = usage.headlineWindows.first else { return nil }
        let window = limit.window
        let session = AlertRules.sessionWindow(usage)
        let isSession = session != nil || AlertRules.isShort(window)
        let week = session.flatMap { Self.usedUpWeek(usage, session: $0) }
        self.init(
            provider: usage.provider,
            usedPercent: window.usedPercent,
            resetsAt: window.resetsAt,
            isSession: isSession,
            observedAt: reading.observedAt,
            weeklyReturnsAt: week?.resetsAt,
            isWeeklyUsedUp: week != nil,
            runsOutAt: isSession ? Self.runsOutAt(limit, observedAt: reading.observedAt) : nil
        )
    }

    static func usedUpWeek(_ usage: ProviderUsage, session: RateWindow) -> RateWindow? {
        guard let week = usage.secondary, !AlertRules.isShort(week), week.usedPercent >= 100 else { return nil }
        if let weekResetsAt = week.resetsAt, let sessionResetsAt = session.resetsAt, weekResetsAt <= sessionResetsAt {
            return nil
        }
        return week
    }

    static func runsOutAt(_ limit: LimitWindow, observedAt: Date) -> Date? {
        guard let resetsAt = limit.window.resetsAt,
              let pace = limit.pace ?? LocalPace.estimate(limit.window, now: observedAt),
              !pace.willLastToReset,
              let seconds = pace.etaSeconds
        else { return nil }
        let date = observedAt.addingTimeInterval(TimeInterval(seconds))
        return date < resetsAt ? date : nil
    }

    func keepingRunOut(_ keeps: Bool, now: Date) -> FollowRow {
        FollowRow(
            provider: provider,
            usedPercent: usedPercent,
            resetsAt: resetsAt,
            isSession: isSession,
            observedAt: observedAt,
            weeklyReturnsAt: weeklyReturnsAt,
            isWeeklyUsedUp: isWeeklyUsedUp,
            runsOutAt: keeps ? runsOutAt.flatMap { $0 > now ? $0 : nil } : nil
        )
    }
}
