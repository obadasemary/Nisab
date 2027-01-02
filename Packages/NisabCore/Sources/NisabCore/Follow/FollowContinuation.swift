import Foundation

public enum FollowLifetime {
    public static let limit: TimeInterval = 28_800
    public static let continueAfter: TimeInterval = 21_600
}

extension FollowState {
    public func staleDate(since start: Date?) -> Date? {
        guard let start else { return changesAt }
        let offer = start.addingTimeInterval(FollowLifetime.continueAfter)
        let end = start.addingTimeInterval(FollowLifetime.limit)
        guard preparedAt < offer, changesAt.map({ $0 >= end }) ?? true else { return changesAt }
        return offer
    }

    public func isOutdated(since start: Date?, isStale: Bool) -> Bool {
        isStale && staleDate(since: start) == changesAt
    }

    public func offersContinue(since start: Date?, isStale: Bool) -> Bool {
        guard let start else { return false }
        let drawnAt = isStale ? staleDate(since: start) ?? preparedAt : preparedAt
        return drawnAt >= start.addingTimeInterval(FollowLifetime.continueAfter)
    }

    public func needsContinue(since start: Date?, at now: Date) -> Bool {
        guard let start, now >= start.addingTimeInterval(FollowLifetime.continueAfter) else { return false }
        let isStale = staleDate(since: start).map { now >= $0 } ?? false
        return !offersContinue(since: start, isStale: isStale)
    }
}
