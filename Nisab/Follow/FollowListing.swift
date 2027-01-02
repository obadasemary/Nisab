import Foundation
import NisabCore

struct FollowListing {
    static let lifetime = FollowLifetime.limit
    static let renewalAge: TimeInterval = 3_600

    let live: RunningFollow?
    let timedOut: RunningFollow?
    let remembersTimeOut: Bool
    let endLine: String

    init() {
        (live, timedOut, remembersTimeOut, endLine) = (nil, nil, false, "")
    }

    init(_ follows: [RunningFollow], now: Date, hasTimedOut: Bool, isInBackground: Bool) {
        let newestFirst = follows.sorted { $0.startedAt > $1.startedAt }
        live = newestFirst.first { !$0.hasEnded }
        timedOut = live == nil ? newestFirst.first.flatMap { $0.hasTimedOut(at: now) ? $0 : nil } : nil
        remembersTimeOut = live == nil && (hasTimedOut || (timedOut != nil && isInBackground))
        let newest = newestFirst.first.map { "\($0.isDismissed ? "dismissed" : "ended"), age \(Int(now.timeIntervalSince($0.startedAt))) s" } ?? "not listed"
        endLine = "no live activity: \(newest), can renew: \(timedOut != nil || remembersTimeOut)"
    }

    static func line(_ end: FollowEnd, age: TimeInterval, canRenew: Bool) -> String {
        "Live Activity is gone: \(end.rawValue), age \(Int(age)) s, can renew: \(canRenew)"
    }

    var kept: RunningFollow? { live ?? (remembersTimeOut ? nil : timedOut) }

    var hasTimedOut: Bool { timedOut != nil || remembersTimeOut }

    func isDue(at now: Date) -> Bool {
        live.map { now.timeIntervalSince($0.startedAt) >= Self.renewalAge } ?? hasTimedOut
    }
}

private extension RunningFollow {
    func hasTimedOut(at now: Date) -> Bool {
        !isSample && hasEnded && !isDismissed && now.timeIntervalSince(startedAt) >= FollowListing.lifetime
    }
}
