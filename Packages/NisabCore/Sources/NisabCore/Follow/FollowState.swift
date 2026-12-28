import Foundation

public enum OldReadingShows: String, Codable, Hashable, Sendable {
    case resetTimer, readingTime
}

public struct FollowRow: Codable, Hashable, Sendable {
    public enum Phase: Equatable, Sendable {
        case current, old, runOut, shouldBeBack, resetPassed, weeklyUsedUp
    }

    public let provider: String
    public let usedPercent: Double
    public let resetsAt: Date?
    public let isSession: Bool
    public let observedAt: Date
    public let weeklyReturnsAt: Date?
    public let isWeeklyUsedUp: Bool
    public let runsOutAt: Date?

    public init(
        provider: String, usedPercent: Double, resetsAt: Date?, isSession: Bool, observedAt: Date,
        weeklyReturnsAt: Date? = nil, isWeeklyUsedUp: Bool = false, runsOutAt: Date? = nil
    ) {
        self.provider = provider
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.isSession = isSession
        self.observedAt = observedAt
        self.weeklyReturnsAt = weeklyReturnsAt
        self.isWeeklyUsedUp = isWeeklyUsedUp
        self.runsOutAt = runsOutAt
    }

    public func phase(at date: Date) -> Phase {
        if isWeeklyUsedUp, weeklyReturnsAt.map({ $0 > date }) ?? true {
            return .weeklyUsedUp
        }
        let isUsedUp = usedPercent >= 100
        if let resetsAt, resetsAt <= date {
            return isUsedUp ? .shouldBeBack : .resetPassed
        }
        if isUsedUp {
            return .runOut
        }
        let isFromTheFuture = observedAt.timeIntervalSince(date) > ReadingOrder.clockTolerance
        return isFromTheFuture || Freshness.isStale(generatedAt: observedAt, now: date) ? .old : .current
    }

    func nextChange(after date: Date) -> Date? {
        switch phase(at: date) {
        case .current: [observedAt.addingTimeInterval(Freshness.staleAfter), resetsAt].compactMap(\.self).min()
        case .old, .runOut: resetsAt
        case .weeklyUsedUp: weeklyReturnsAt
        case .shouldBeBack, .resetPassed: nil
        }
    }
}

public struct FollowState: Codable, Hashable, Sendable {
    private static let redrawMargin: TimeInterval = 1

    public let rows: [FollowRow]
    public let preparedAt: Date
    public let changesAt: Date?
    public let oldReadingShows: OldReadingShows

    public init(rows: [FollowRow], preparedAt: Date, oldReadingShows: OldReadingShows = .resetTimer) {
        self.rows = rows
        self.preparedAt = preparedAt
        self.oldReadingShows = oldReadingShows
        changesAt = rows.compactMap { $0.nextChange(after: preparedAt) }.min()
            .map { max($0, preparedAt.addingTimeInterval(Self.redrawMargin)) }
    }

    public var oldestReadingAt: Date? {
        rows.map(\.observedAt).min()
    }

    public func phase(of row: FollowRow, isStale: Bool) -> FollowRow.Phase {
        guard isStale, let changesAt else { return row.phase(at: preparedAt) }
        let phase = row.phase(at: changesAt.addingTimeInterval(Self.redrawMargin))
        return phase == .current ? .old : phase
    }

    public func needsUpdate(to new: FollowState, at now: Date) -> Bool {
        guard rows == new.rows, oldReadingShows == new.oldReadingShows else { return true }
        let isStale = changesAt.map { now >= $0 } ?? false
        if isStale, new.changesAt != nil {
            return true
        }
        return rows.contains { phase(of: $0, isStale: isStale) != new.phase(of: $0, isStale: false) }
    }
}
