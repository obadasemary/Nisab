import NisabCore

extension UsageSnapshot {
    var followReadings: [String: FollowReading] {
        Dictionary(
            providers.filter { $0.error == nil }.map { ($0.provider, FollowReading(usage: $0, observedAt: generatedAt)) },
            uniquingKeysWith: { first, _ in first }
        )
    }
}

extension SnapshotRepository {
    private static let attempts = 3

    func newFollowReadings() async -> [String: FollowReading]? {
        for _ in 0..<Self.attempts {
            switch await refresh() {
            case .answered: return lastOutcome == .readings ? snapshot?.followReadings : nil
            case .failed: return nil
            case .superseded: continue
            }
        }
        return nil
    }
}
