import Foundation
import Testing
@testable import NisabCore

private let baseTime = Date(timeIntervalSince1970: 1_793_214_000)
private let r1 = baseTime.addingTimeInterval(2 * 3600)

private func snapshot(used: Double, resetsAt: Date = r1, at: Date) throws -> UsageSnapshot {
    let json = """
    [{"provider": "claude", "usage": {"primary": {"usedPercent": \(used), "resetsAt": "\(ISO8601DateFormatter().string(from: resetsAt))", "windowMinutes": 300}}}]
    """
    return try UsageSnapshot(generatedAt: at, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
}

private func reminder(observedAt: Date, resetsAt: Date = r1) -> FallbackReminder {
    FallbackReminder(
        provider: "claude",
        resetsAt: resetsAt,
        observedAt: observedAt,
        fireDate: resetsAt.addingTimeInterval(SessionResetFallback.fireDelay),
        title: "Claude session",
        body: "Reset — 5 hours available"
    )
}

@Suite struct FallbackEvidenceTests {
    @Test func newerDropContradictsOlderReminder() throws {
        var evidence = FallbackEvidence()
        evidence.record(try snapshot(used: 79, at: baseTime.addingTimeInterval(600)))

        #expect(evidence.contradicts(reminder(observedAt: baseTime), settings: .defaults))
        #expect(!evidence.contradicts(reminder(observedAt: baseTime.addingTimeInterval(900)), settings: .defaults))
        #expect(!evidence.contradicts(reminder(observedAt: baseTime, resetsAt: r1.addingTimeInterval(5 * 3600)), settings: .defaults))
    }

    @Test func usageAboveLowestThresholdDoesNotContradict() throws {
        var evidence = FallbackEvidence()
        evidence.record(try snapshot(used: 82, at: baseTime.addingTimeInterval(600)))

        #expect(!evidence.contradicts(reminder(observedAt: baseTime), settings: .defaults))
    }

    @Test func olderSnapshotDoesNotReplaceNewerObservation() throws {
        var evidence = FallbackEvidence()
        evidence.record(try snapshot(used: 79, at: baseTime.addingTimeInterval(600)))
        evidence.record(try snapshot(used: 90, at: baseTime.addingTimeInterval(300)))

        #expect(evidence.observations["claude"]?.usedPercent == 79)
    }

    @Test func resetKeyCancelsMatchingReminder() {
        var evidence = FallbackEvidence()
        let key = AlertKey.make(provider: "claude", window: "session", rule: .sessionReset, threshold: nil, resetsAt: r1)
        evidence.recordReset(key: key, at: r1)

        #expect(evidence.cancels(reminder(observedAt: baseTime)))
        #expect(!evidence.cancels(reminder(observedAt: baseTime, resetsAt: r1.addingTimeInterval(5 * 3600))))
    }

    @Test func pruneDropsEntriesPastRetention() throws {
        var evidence = FallbackEvidence()
        evidence.recordReset(key: "old", at: baseTime)
        evidence.recordReset(key: "recent", at: baseTime.addingTimeInterval(FallbackEvidence.retention))
        evidence.record(try snapshot(used: 79, at: baseTime))

        let pruned = evidence.pruned(now: baseTime.addingTimeInterval(FallbackEvidence.retention + 1))

        #expect(pruned.knownResetKeys == ["recent"])
        #expect(pruned.observations.isEmpty)
    }

    @Test func roundTripsThroughJSON() throws {
        var evidence = FallbackEvidence()
        evidence.recordReset(key: "claude.session.session.reset.2026102823", at: baseTime)
        evidence.record(try snapshot(used: 79, at: baseTime))

        let decoded = try JSONDecoder().decode(FallbackEvidence.self, from: try JSONEncoder().encode(evidence))

        #expect(decoded == evidence)
    }
}
