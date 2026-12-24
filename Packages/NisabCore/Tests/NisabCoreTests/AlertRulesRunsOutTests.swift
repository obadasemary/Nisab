import Foundation
import Testing
@testable import NisabCore

struct AlertRulesRunsOutTests {
    private let now = Date(timeIntervalSince1970: 1_793_214_000)

    private func iso(_ date: Date) -> String {
        ISO8601DateFormatter().string(from: date)
    }

    @Test func usedUpWindowSaysSoInsteadOfRunsOut() throws {
        let json = """
        [{"provider": "claude", "usage": {
          "primary": {"usedPercent": 10, "resetsAt": "\(iso(now.addingTimeInterval(3600)))", "windowMinutes": 300},
          "extraRateWindows": [{"id": "claude-weekly-scoped-fable", "title": "Fable only",
            "window": {"usedPercent": 100, "resetsAt": "\(iso(now.addingTimeInterval(2 * 86_400 + 3 * 3600)))", "windowMinutes": 10080}}]}}]
        """
        let snapshot = try UsageSnapshot(generatedAt: now, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))

        let runsOut = AlertRules.evaluate(snapshot, previous: [:], settings: .defaults).first { $0.event.kind == .weeklyRunsOut }

        #expect(runsOut?.event.body == "Used up — resets in 2d 3h")
    }
}
