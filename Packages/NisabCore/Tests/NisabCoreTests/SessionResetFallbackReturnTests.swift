import Foundation
import Testing
@testable import NisabCore

struct SessionResetFallbackReturnTests {
    private let baseTime = Date(timeIntervalSince1970: 1_793_214_000)
    private var r1: Date { baseTime + 7_200 }

    private func snapshot(used: Double, resetsAt: Date, at date: Date) throws -> UsageSnapshot {
        let json = """
        [{"provider": "claude", "usage": {"primary": {"usedPercent": \(used), "resetsAt": "\(resetsAt.formatted(.iso8601))", "windowMinutes": 300}}}]
        """
        return try UsageSnapshot(generatedAt: date, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
    }

    private func pending() throws -> FallbackReminder {
        let usage = try snapshot(used: 85, resetsAt: r1, at: baseTime).providers[0]
        return try #require(SessionResetFallback.reminder(for: usage, observedAt: baseTime, settings: .defaults, now: baseTime))
    }

    @Test func reconcileLeavesACoveredResetToItsAnnouncement() throws {
        let high = try snapshot(used: 85, resetsAt: r1, at: baseTime)
        let covered = SessionResetFallback.reconcile(
            pending: [try pending()], snapshot: high, settings: .defaults, now: baseTime, resetAlertKeys: [], isCovered: { $0 == "claude" && $1 == r1 }
        )
        #expect(covered.add.isEmpty)
        #expect(covered.remove == ["session-reset-fallback.claude"])
        let other = SessionResetFallback.reconcile(
            pending: [], snapshot: high, settings: .defaults, now: baseTime, resetAlertKeys: [], isCovered: { $0 == "codex" && $1 == r1 }
        )
        #expect(other.add.count == 1)
    }

    @Test func reconcileBringsBackAReminderTheSnapshotCannotRebuild() throws {
        let restored = try pending()
        func added(
            _ snapshot: UsageSnapshot?, pending: [FallbackReminder] = [], settings: AlertSettings = .defaults, keys: Set<String> = []
        ) -> [FallbackReminder] {
            SessionResetFallback.reconcile(
                pending: pending, restored: [restored], snapshot: snapshot, settings: settings, now: baseTime + 60, resetAlertKeys: keys
            ).add
        }
        #expect(added(nil) == [restored])
        #expect(added(nil, pending: [restored]).isEmpty)
        #expect(added(nil, settings: AlertSettings(sessionResetEnabled: false)).isEmpty)
        let key = AlertKey.make(provider: "claude", window: "session", rule: .sessionReset, threshold: nil, resetsAt: r1)
        #expect(added(nil, keys: [key]).isEmpty)
        #expect(added(try snapshot(used: 10, resetsAt: r1, at: baseTime + 60)).isEmpty)
        #expect(added(try snapshot(used: 90, resetsAt: r1, at: baseTime + 60)).map(\.observedAt) == [baseTime + 60])
    }
}
