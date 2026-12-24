import Foundation

public struct FallbackEvidence: Codable, Sendable, Equatable {
    public struct Observation: Codable, Sendable, Equatable {
        public let observedAt: Date
        public let resetsAt: Date
        public let usedPercent: Double

        public init(observedAt: Date, resetsAt: Date, usedPercent: Double) {
            self.observedAt = observedAt
            self.resetsAt = resetsAt
            self.usedPercent = usedPercent
        }
    }

    public static let retention: TimeInterval = 172_800

    public private(set) var resetKeys: [String: Date]
    public private(set) var observations: [String: Observation]

    public init(resetKeys: [String: Date] = [:], observations: [String: Observation] = [:]) {
        self.resetKeys = resetKeys
        self.observations = observations
    }

    public var knownResetKeys: Set<String> {
        Set(resetKeys.keys)
    }

    public mutating func recordReset(key: String, at date: Date) {
        resetKeys[key] = max(resetKeys[key] ?? date, date)
    }

    public mutating func record(_ snapshot: UsageSnapshot) {
        for usage in snapshot.providers where usage.error == nil {
            guard let window = AlertRules.sessionWindow(usage), let resetsAt = window.resetsAt else { continue }
            if let current = observations[usage.provider], current.observedAt >= snapshot.generatedAt { continue }
            observations[usage.provider] = Observation(observedAt: snapshot.generatedAt, resetsAt: resetsAt, usedPercent: window.usedPercent)
        }
    }

    public func cancels(_ reminder: FallbackReminder) -> Bool {
        resetKeys.keys.contains { SessionResetFallback.cancels(reminder, alertKey: $0, provider: reminder.provider) }
    }

    public func contradicts(_ reminder: FallbackReminder, settings: AlertSettings) -> Bool {
        guard let observation = observations[reminder.provider],
              observation.observedAt > reminder.observedAt,
              abs(observation.resetsAt.timeIntervalSince(reminder.resetsAt)) < AlertRules.resetMinimumShift
        else { return false }
        return observation.usedPercent < Double(settings.clamped().lowestSessionThreshold)
    }

    public func pruned(now: Date) -> FallbackEvidence {
        let cutoff = now.addingTimeInterval(-Self.retention)
        return FallbackEvidence(
            resetKeys: resetKeys.filter { $0.value >= cutoff },
            observations: observations.filter { $0.value.observedAt >= cutoff }
        )
    }
}
