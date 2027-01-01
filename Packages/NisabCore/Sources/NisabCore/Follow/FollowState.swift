import Foundation

public enum OldReadingShows: String, Codable, Hashable, Sendable {
    case resetTimer, readingTime
}

public struct FollowRow: Codable, Hashable, Sendable {
    public enum Phase: Equatable, Sendable {
        case current, old, runOut, shouldBeBack, resetPassed, weeklyUsedUp
    }

    public struct Week: Codable, Hashable, Sendable {
        public let usedPercent: Double?
        public let resetsAt: Date?
        public let windowMinutes: Int?

        public init(usedPercent: Double?, resetsAt: Date?, windowMinutes: Int?) {
            self.usedPercent = usedPercent
            self.resetsAt = resetsAt
            self.windowMinutes = windowMinutes
        }
    }

    public let provider: String
    public let usedPercent: Double
    public let resetsAt: Date?
    public let isSession: Bool
    public let observedAt: Date
    public let weeklyReturnsAt: Date?
    public let isWeeklyUsedUp: Bool
    public internal(set) var runsOutAt: Date?
    public let windowMinutes: Int?
    let week: Week?

    public init(
        provider: String, usedPercent: Double, resetsAt: Date?, isSession: Bool, observedAt: Date,
        weeklyReturnsAt: Date? = nil, isWeeklyUsedUp: Bool = false, runsOutAt: Date? = nil,
        windowMinutes: Int? = nil, week: Week? = nil
    ) {
        self.provider = provider
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.isSession = isSession
        self.observedAt = observedAt
        self.weeklyReturnsAt = weeklyReturnsAt
        self.isWeeklyUsedUp = isWeeklyUsedUp
        self.runsOutAt = runsOutAt
        self.windowMinutes = windowMinutes
        self.week = week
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
    public let theme: String?
    private let customLook: FollowLook?

    private enum CodingKeys: String, CodingKey {
        case rows, preparedAt, changesAt, oldReadingShows, theme
        case customLook = "look"
    }

    public init(rows: [FollowRow], preparedAt: Date, oldReadingShows: OldReadingShows = .resetTimer, look: FollowLook = FollowLook(), theme: String? = nil) {
        self.rows = rows
        self.preparedAt = preparedAt
        self.oldReadingShows = oldReadingShows
        self.theme = theme
        customLook = look == FollowLook() ? nil : look
        let change = rows.compactMap { $0.nextChange(after: preparedAt) }.min()
            ?? rows.compactMap(\.week?.resetsAt).filter { $0 > preparedAt }.min()
        changesAt = change.map { max($0, preparedAt.addingTimeInterval(Self.redrawMargin)) }
    }

    public var look: FollowLook { customLook ?? FollowLook() }

    public func looking(_ look: FollowLook, theme: String? = nil) -> FollowState {
        FollowState(rows: rows, preparedAt: preparedAt, oldReadingShows: oldReadingShows, look: look, theme: theme)
    }

    public func shows(of row: FollowRow, isStale: Bool) -> FollowLook.Shows {
        guard let week = row.week else { return .session }
        switch look.shows {
        case .both:
            return .both
        case .session:
            let isOver = week.resetsAt.map { $0 <= drawnAt(isStale: isStale) } ?? false
            let isUsedUp = phase(of: row, isStale: isStale) == .weeklyUsedUp || (week.usedPercent ?? 0) >= 100 && !isOver
            return isUsedUp ? .both : .session
        case .week:
            return [.runOut, .shouldBeBack].contains(phase(of: row, isStale: isStale)) ? .both : .week
        }
    }

    public var oldestReadingAt: Date? {
        rows.map(\.observedAt).min()
    }

    public func phase(of row: FollowRow, isStale: Bool) -> FollowRow.Phase {
        guard isStale, let changesAt else { return row.phase(at: preparedAt) }
        let phase = row.phase(at: changesAt.addingTimeInterval(Self.redrawMargin))
        return phase == .current ? .old : phase
    }

    public func week(of row: FollowRow, isStale: Bool) -> FollowRow.Week? {
        guard let week = row.week, let resetsAt = week.resetsAt else { return row.week }
        guard resetsAt > drawnAt(isStale: isStale) else {
            return FollowRow.Week(usedPercent: nil, resetsAt: nil, windowMinutes: week.windowMinutes)
        }
        let isShown = outlastsTheDrawing(resetsAt, isStale: isStale)
        return FollowRow.Week(usedPercent: isShown ? week.usedPercent : nil, resetsAt: resetsAt, windowMinutes: week.windowMinutes)
    }

    public func sessionPercent(of row: FollowRow, isStale: Bool) -> Double? {
        guard let resetsAt = row.resetsAt else { return row.usedPercent }
        return resetsAt > drawnAt(isStale: isStale) && outlastsTheDrawing(resetsAt, isStale: isStale) ? row.usedPercent : nil
    }

    private func drawnAt(isStale: Bool) -> Date {
        isStale ? changesAt?.addingTimeInterval(Self.redrawMargin) ?? preparedAt : preparedAt
    }

    private func outlastsTheDrawing(_ resetsAt: Date, isStale: Bool) -> Bool {
        isStale || changesAt.map { resetsAt >= $0 } ?? true
    }

    public func isDrawn(like other: FollowState) -> Bool {
        oldReadingShows == other.oldReadingShows && look == other.look && theme == other.theme
    }

    public func needsUpdate(to new: FollowState, at now: Date) -> Bool {
        guard rows == new.rows, isDrawn(like: new) else { return true }
        let isStale = changesAt.map { now >= $0 } ?? false
        if isStale, new.changesAt != nil {
            return true
        }
        return rows.contains { phase(of: $0, isStale: isStale) != new.phase(of: $0, isStale: false) }
    }
}
