import Foundation

public enum QuotaWindowKind: Sendable, Equatable { case primary, secondary }

public struct QuotaPaceSeries: Sendable, Equatable {
    public struct Sample: Sendable, Equatable {
        public let date: Date
        public let usedPercent: Double

        public init(date: Date, usedPercent: Double) {
            self.date = date
            self.usedPercent = usedPercent
        }
    }

    public let kind: QuotaWindowKind
    public let label: String
    public let start: Date
    public let end: Date
    public let samples: [Sample]

    public init(kind: QuotaWindowKind, label: String, start: Date, end: Date, samples: [Sample]) {
        self.kind = kind
        self.label = label
        self.start = start
        self.end = end
        self.samples = samples
    }

    public func expectedPercent(at date: Date) -> Double {
        let span = end.timeIntervalSince(start)
        guard span > 0 else { return 0 }
        return min(max(date.timeIntervalSince(start) / span * 100, 0), 100)
    }

    public var latest: Sample { samples[samples.count - 1] }
}

public enum QuotaPace {
    private struct Candidate {
        let kind: QuotaWindowKind
        let label: String
        let window: RateWindow?
        let value: KeyPath<HistoryPoint, Double?>
    }

    public static func series(usage: ProviderUsage, history: [HistoryPoint], capturedAt: Date) -> [QuotaPaceSeries] {
        guard usage.error == nil else { return [] }
        let candidates = [
            Candidate(kind: .primary, label: usage.primaryLabel, window: usage.primary, value: \.sessionUsed),
            Candidate(kind: .secondary, label: usage.secondaryLabel, window: usage.secondary, value: \.weeklyUsed)
        ]
        let own = history.filter { $0.provider == usage.provider }
        return candidates.compactMap { candidate in
            let (kind, label, value) = (candidate.kind, candidate.label, candidate.value)
            guard let window = candidate.window, let bounds = bounds(of: window), capturedAt <= bounds.end else { return nil }
            var byDate: [Date: Double] = [:]
            for point in own where point.capturedAt >= bounds.start && point.capturedAt < capturedAt {
                if let used = point[keyPath: value] { byDate[point.capturedAt] = clamp(used) }
            }
            let recorded = byDate.keys.sorted().map { QuotaPaceSeries.Sample(date: $0, usedPercent: byDate[$0] ?? 0) }
            let samples = recorded + [QuotaPaceSeries.Sample(date: capturedAt, usedPercent: clamp(window.usedPercent))]
            guard samples.count >= 2 else { return nil }
            return QuotaPaceSeries(kind: kind, label: label, start: bounds.start, end: bounds.end, samples: samples)
        }
    }

    public static func historyStart(for usage: ProviderUsage) -> Date? {
        guard usage.error == nil else { return nil }
        return [usage.primary, usage.secondary].compactMap { $0.flatMap(bounds(of:))?.start }.min()
    }

    private static func bounds(of window: RateWindow) -> (start: Date, end: Date)? {
        guard let resetsAt = window.resetsAt, let minutes = window.windowMinutes, minutes > 0 else { return nil }
        return (resetsAt.addingTimeInterval(-Double(minutes) * 60), resetsAt)
    }

    private static func clamp(_ percent: Double) -> Double {
        min(max(percent, 0), 100)
    }
}
