import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor
struct ResetFallbackForgetTests {
    @Test func forgetsEveryReminderAndWhatItKnows() async throws {
        let now = Date(timeIntervalSince1970: 1_793_214_000)
        let resetsAt = ISO8601DateFormatter().string(from: now.addingTimeInterval(7_200))
        let json = """
        [{"provider": "claude", "usage": {"primary": {"usedPercent": 95, "resetsAt": "\(resetsAt)", "windowMinutes": 300}}}]
        """
        let defaults = try #require(UserDefaults(suiteName: "ResetFallbackForgetTests-\(UUID())"))
        let center = FakeFallbackCenter()
        let scheduler = ResetFallbackScheduler(center: center, defaults: defaults, now: { now })
        await scheduler.reconcile(snapshot: try UsageSnapshot(generatedAt: now, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8)), settings: .defaults)
        #expect(await center.pending.count == 1)
        #expect(defaults.data(forKey: ResetFallbackScheduler.evidenceKey) != nil)

        await scheduler.forget()
        #expect(await center.pending.isEmpty)
        #expect(defaults.data(forKey: ResetFallbackScheduler.evidenceKey) == nil)
        await scheduler.reconcile(snapshot: nil, settings: .defaults)
        #expect(await center.pending.isEmpty)
    }
}
