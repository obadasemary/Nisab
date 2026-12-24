import Foundation
import Testing
@testable import NisabCore

private let capturedAt = Date(timeIntervalSince1970: 1_798_070_400)
private let geminiSession = "antigravity-quota-summary-gemini-5h"
private let geminiReset = capturedAt.addingTimeInterval(2 * 3600)

private func iso(_ date: Date) -> String {
    ISO8601DateFormatter().string(from: date)
}

private func window(used: Double, minutes: Int, resetsAt: Date?) -> String {
    let reset = resetsAt.map { #""resetsAt": "\#(iso($0))", "# } ?? ""
    return #"{\#(reset)"usedPercent": \#(used), "windowMinutes": \#(minutes)}"#
}

private func snapshot(_ element: String, at date: Date) throws -> UsageSnapshot {
    try UsageSnapshot(generatedAt: date, cliVersion: "0.88.2", macName: "mbp", usageJSON: Data("[\(element)]".utf8))
}

private func antigravity(geminiUsed: Double, resetsAt: Date?, at date: Date) throws -> UsageSnapshot {
    let session = window(used: geminiUsed, minutes: 300, resetsAt: resetsAt)
    return try snapshot("""
    {"provider": "antigravity", "rateWindowLabels": {"primary": "Gemini Models", "secondary": "Claude"},
     "usage": {"primary": \(session), "extraRateWindows": [{"id": "\(geminiSession)", "title": "Gemini 5-hour", "window": \(session)}]}}
    """, at: date)
}

private func evaluate(_ snapshot: UsageSnapshot, previous: [String: SessionObservation] = [:]) -> [AlertCandidate] {
    AlertRules.evaluate(snapshot, previous: previous, settings: .defaults)
}

struct AlertWindowTests {
    private func fixture() throws -> UsageSnapshot {
        try UsageSnapshot(generatedAt: capturedAt, cliVersion: "0.88.2", macName: "mbp", usageJSON: Fixture.data("usage-2026-12-24-v0.88.json"))
    }

    @Test func antigravityWindowsFollowTheirLength() throws {
        #expect(iso(capturedAt) == "2026-12-24T00:00:00Z")
        let found = evaluate(try fixture()).filter { $0.event.provider == "antigravity" }
        #expect(found.map(\.event.key) == [
            "antigravity.antigravity-quota-summary-gemini-weekly.weekly.deficit.2026122912",
            "antigravity.antigravity-quota-summary-gemini-weekly.weekly.runsOut.2026122912",
            "antigravity.antigravity-quota-summary-gemini-5h.session.threshold.80.2026122402",
        ])
        #expect(found.last?.event.title == "Antigravity Gemini 5-hour")
        #expect(found.last?.event.body == "80% used — resets in 2h")
    }

    @Test func antigravityObservationsAreKeptPerWindow() throws {
        let observations = AlertRules.observations(in: try fixture())
        #expect(Set(observations.keys) == ["claude", "antigravity.\(geminiSession)"])
        #expect(observations["antigravity.\(geminiSession)"]?.usedPercent == 85.25)
    }

    @Test func antigravityHasNoMainSessionForThePhoneFallback() throws {
        let usage = try #require(try antigravity(geminiUsed: 90, resetsAt: geminiReset, at: capturedAt).providers.first)
        #expect(SessionResetFallback.reminder(for: usage, observedAt: capturedAt, settings: .defaults, now: capturedAt) == nil)
    }

    @Test func extraSessionWindowReportsItsReset() throws {
        let previous = AlertRules.observations(in: try antigravity(geminiUsed: 90, resetsAt: geminiReset, at: capturedAt))
        let after = geminiReset.addingTimeInterval(180)
        let found = evaluate(try antigravity(geminiUsed: 2, resetsAt: geminiReset.addingTimeInterval(5 * 3600), at: after), previous: previous)
        #expect(found.map(\.event.key) == ["antigravity.\(geminiSession).session.reset.2026122402"])
        #expect(found.first?.event.title == "Antigravity Gemini 5-hour")
        #expect(found.first?.event.body == "Reset — 5 hours available")
        #expect(found.first?.notifies == true)
    }

    @Test func idleWindowWithoutResetDateReportsItsReset() throws {
        let previous = AlertRules.observations(in: try antigravity(geminiUsed: 90, resetsAt: geminiReset, at: capturedAt))
        let after = try antigravity(geminiUsed: 0, resetsAt: nil, at: geminiReset.addingTimeInterval(180))
        let found = evaluate(after, previous: previous)
        #expect(found.map(\.event.key) == ["antigravity.\(geminiSession).session.reset.2026122402"])
        #expect(found.first?.event.body == "Reset — 5 hours available")
    }

    @Test func missingResetDateBeforeTheResetIsNotAReset() throws {
        let previous = AlertRules.observations(in: try antigravity(geminiUsed: 90, resetsAt: geminiReset, at: capturedAt))
        let before = try antigravity(geminiUsed: 0, resetsAt: nil, at: geminiReset.addingTimeInterval(-60))
        #expect(evaluate(before, previous: previous).isEmpty)
    }

    @Test func shortSecondaryUsesSessionRulesAndLongPrimaryKeepsWeeklyRules() throws {
        let pace = #"{"deltaPercent": 30, "expectedUsedPercent": 55, "willLastToReset": true, "stage": "farAhead", "summary": ""}"#
        let element = """
        {"provider": "other", "rateWindowLabels": {"primary": "Monthly", "secondary": "Daily"},
         "pace": {"primary": \(pace), "secondary": \(pace)},
         "usage": {"primary": \(window(used: 85, minutes: 43_200, resetsAt: capturedAt.addingTimeInterval(864_000))),
                   "secondary": \(window(used: 85, minutes: 1440, resetsAt: geminiReset))}}
        """
        let found = evaluate(try snapshot(element, at: capturedAt))
        #expect(found.map(\.event.key) == ["other.primary.weekly.deficit.2027010300", "other.secondary.session.threshold.80.2026122402"])
        #expect(found.map(\.event.title) == ["Other monthly", "Other daily"])
    }

    @Test func onlyTheMainSessionKeyIsTheMainSession() {
        func key(_ window: String) -> String {
            AlertKey.make(provider: "claude", window: window, rule: .sessionThreshold, threshold: 80, resetsAt: geminiReset)
        }
        #expect(AlertKey.isMainSession(key("session"), provider: "claude"))
        #expect(!AlertKey.isMainSession(key(geminiSession), provider: "claude"))
        #expect(!AlertKey.isMainSession(key("session"), provider: "codex"))
    }
}
