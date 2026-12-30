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
        let week = session.flatMap { AlertRules.usedUpWeek(usage, session: $0) }
        self.init(
            provider: usage.provider,
            usedPercent: window.usedPercent,
            resetsAt: window.resetsAt,
            isSession: isSession,
            observedAt: reading.observedAt,
            weeklyReturnsAt: week?.resetsAt,
            isWeeklyUsedUp: week != nil,
            runsOutAt: isSession ? Self.runsOutAt(limit, observedAt: reading.observedAt) : nil,
            windowMinutes: Self.length(window),
            week: isSession ? Self.week(usage) : nil
        )
    }

    static func week(_ usage: ProviderUsage) -> Week? {
        let window = usage.mainWindowsRepeatExtras ? weekOfTheFirstModels(usage.extraRateWindows) : usage.secondary
        guard let window, length(window).map(weekLengths.contains) ?? true else { return nil }
        return Week(usedPercent: window.usedPercent, resetsAt: window.resetsAt, windowMinutes: length(window))
    }

    private static let weekLengths = (6 * 1440)...(8 * 1440)

    private static func weekOfTheFirstModels(_ extras: [ExtraRateWindow]) -> RateWindow? {
        guard let shown = extras.first.flatMap(models) else { return nil }
        return extras.first { models($0) == shown && length($0.window).map(weekLengths.contains) ?? false }?.window
    }

    private static func models(_ extra: ExtraRateWindow) -> Substring? {
        extra.id.lastIndex(of: "-").map { extra.id[..<$0] }
    }

    private static func length(_ window: RateWindow) -> Int? {
        window.windowMinutes.flatMap { $0 > 0 ? $0 : nil }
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
        var row = self
        row.runsOutAt = keeps ? runsOutAt.flatMap { $0 > now ? $0 : nil } : nil
        return row
    }
}
