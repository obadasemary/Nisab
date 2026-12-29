import Foundation

public enum ReturnTiming: String, Codable, Sendable { case afterAlertLevel, everyReset }

public struct PlannedReturn: Codable, Hashable, Sendable {
    public static let identifierPrefix = "follow-return."

    public let provider: String
    public let resetsAt: Date

    public init(provider: String, resetsAt: Date) {
        self.provider = provider
        self.resetsAt = resetsAt
    }

    public var identifier: String { Self.identifierPrefix + provider }

    public func isSameMoment(as date: Date) -> Bool {
        abs(resetsAt.timeIntervalSince(date)) <= AnnouncedReturns.tolerance
    }

    public func isSameSession(as date: Date) -> Bool {
        abs(resetsAt.timeIntervalSince(date)) < AlertRules.resetMinimumShift
    }
}

public enum ReturnPlan {
    public static func returns(
        choice: FollowChoice, readings: [String: FollowReading], settings: AlertSettings, timing: ReturnTiming, now: Date
    ) -> [PlannedReturn] {
        let level = Double(settings.clamped().lowestSessionThreshold)
        return sessions(choice, readings: readings, now: now).compactMap { session in
            guard !session.isBlocked, timing == .everyReset || session.usedPercent >= level, allows(session.item, settings: settings) else { return nil }
            return session.item
        }
    }

    public static func blocked(choice: FollowChoice, readings: [String: FollowReading], now: Date) -> [PlannedReturn] {
        sessions(choice, readings: readings, now: now).filter(\.isBlocked).map(\.item)
    }

    public static func allows(_ item: PlannedReturn, settings: AlertSettings) -> Bool {
        let settings = settings.clamped()
        return settings.sessionResetEnabled && settings.isEnabled(provider: item.provider) && !settings.isQuiet(at: item.resetsAt)
    }

    public static func canAnnounce(_ choice: FollowChoice, usages: [ProviderUsage]) -> Bool {
        usages.contains { choice.providers.contains($0.provider) && AlertRules.sessionWindow($0) != nil }
    }

    public static func resetsAt(_ reading: FollowReading) -> Date? {
        AlertRules.sessionWindow(reading.usage)?.resetsAt
    }

    private struct Session {
        let item: PlannedReturn
        let usedPercent: Double
        let isBlocked: Bool
    }

    private static func sessions(_ choice: FollowChoice, readings: [String: FollowReading], now: Date) -> [Session] {
        choice.providers.compactMap { provider in
            guard let usage = readings[provider]?.usage, usage.error == nil, let window = AlertRules.sessionWindow(usage),
                  let resetsAt = window.resetsAt, resetsAt > now
            else { return nil }
            return Session(
                item: PlannedReturn(provider: provider, resetsAt: resetsAt), usedPercent: window.usedPercent,
                isBlocked: AlertRules.usedUpWeek(usage, session: window) != nil
            )
        }
    }
}
