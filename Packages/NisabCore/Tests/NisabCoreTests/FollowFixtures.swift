import Foundation
@testable import NisabCore

enum FollowFixture {
    static let now = Date(timeIntervalSince1970: 1_793_000_000)

    static func window(_ used: Double, resetsIn: TimeInterval?, minutes: Int? = 300) -> RateWindow {
        RateWindow(usedPercent: used, resetsAt: resetsIn.map(now.addingTimeInterval), windowMinutes: minutes)
    }

    static func week(_ used: Double, resetsIn: TimeInterval? = 259_200, minutes: Int? = 10_080) -> RateWindow {
        window(used, resetsIn: resetsIn, minutes: minutes)
    }

    static func pace(eta: Int?, lasts: Bool = false) -> Pace {
        Pace(deltaPercent: 10, expectedUsedPercent: 30, etaSeconds: eta, willLastToReset: lasts, stage: .ahead, summary: "")
    }

    static func usage(
        _ provider: String = "claude", primary: RateWindow? = window(40, resetsIn: 3600), secondary: RateWindow? = week(20),
        extras: [ExtraRateWindow] = [], pace: Pace? = nil, error: String? = nil
    ) -> ProviderUsage {
        ProviderUsage(
            provider: provider, source: nil, updatedAt: nil, error: error, primary: primary, secondary: secondary,
            extraRateWindows: extras, primaryLabel: "Session", secondaryLabel: "Weekly", primaryPace: pace, secondaryPace: nil,
            identity: nil, subscriptionRenewsAt: nil, details: [], resetCredits: nil
        )
    }

    static func state(
        _ usages: [ProviderUsage], age: TimeInterval = 60, choice: [String]? = nil, published: FollowState? = nil,
        shows: OldReadingShows = .resetTimer, at date: Date = now
    ) -> FollowState? {
        let readings = usages.map { ($0.provider, FollowReading(usage: $0, observedAt: now.addingTimeInterval(-age))) }
        return FollowStateBuilder.state(
            choice: FollowChoice(choice ?? usages.map(\.provider)), readings: Dictionary(uniqueKeysWithValues: readings),
            published: published, oldReadingShows: shows, now: date
        )
    }
}
