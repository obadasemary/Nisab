import Foundation

public struct WidgetTimeline: Equatable, Sendable {
    public let dates: [Date]
    public let nextFetchDate: Date

    public init(
        snapshot: UsageSnapshot?, providerIdentifiers: [String] = [], maximumProviderCount: Int = 3, isDetailed: Bool = false, now: Date
    ) {
        nextFetchDate = now.addingTimeInterval(1800)
        guard let snapshot else {
            dates = [now]
            return
        }
        let end = now.addingTimeInterval(43_200)
        var changes: Set<Date> = [now]
        for offset in stride(from: 300, through: 3600, by: 300) {
            changes.insert(now.addingTimeInterval(Double(offset)))
        }
        for offset in stride(from: 5400, through: 43_200, by: 1800) {
            changes.insert(now.addingTimeInterval(Double(offset)))
        }
        let boundary = snapshot.generatedAt.addingTimeInterval(Freshness.staleAfter)
        let staleDate = Date(timeIntervalSinceReferenceDate: boundary.timeIntervalSinceReferenceDate.nextUp)
        if staleDate >= now, staleDate <= end {
            changes.insert(staleDate)
        }
        let content = WidgetContent(
            snapshot: snapshot, providerIdentifiers: providerIdentifiers, maximumProviderCount: maximumProviderCount, isDetailed: isDetailed, now: now
        )
        for provider in content.providers {
            for window in provider.windows {
                if let reset = window.resetsAt, reset >= now, reset <= end {
                    changes.insert(reset)
                }
            }
        }
        dates = Array(changes.sorted().prefix(60))
    }
}
