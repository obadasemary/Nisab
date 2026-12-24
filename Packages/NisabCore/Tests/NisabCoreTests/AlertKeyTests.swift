import Foundation
import Testing
@testable import NisabCore

struct AlertKeyTests {
    private func date(_ text: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: text))
    }

    private func key(_ resetsAt: Date, rule: AlertRule = .weeklyDeficit, threshold: Int? = nil) -> String {
        AlertKey.make(provider: "claude", window: "weekly", rule: rule, threshold: threshold, resetsAt: resetsAt)
    }

    @Test func roundsToNearestHourUTC() throws {
        let onTheHour = key(try date("2026-11-03T10:00:00Z"))
        #expect(onTheHour == "claude.weekly.weekly.deficit.2026110310")
        #expect(key(try date("2026-11-03T09:59:59Z")) == onTheHour)
        #expect(key(try date("2026-11-04T07:40:45Z")).hasSuffix(".2026110408"))
        #expect(key(try date("2026-11-04T07:29:59Z")).hasSuffix(".2026110407"))
        let threshold = AlertKey.make(
            provider: "claude",
            window: "session",
            rule: .sessionThreshold,
            threshold: 80,
            resetsAt: try date("2026-10-28T19:10:00Z")
        )
        #expect(threshold == "claude.session.session.threshold.80.2026102819")
    }

    @Test func lookupKeysCoverNeighbours() throws {
        let resetsAt = try date("2026-11-03T09:59:59Z")
        let keys = AlertKey.lookupKeys(provider: "claude", window: "weekly", rule: .weeklyDeficit, threshold: nil, resetsAt: resetsAt)
        #expect(keys.count == 3)
        #expect(keys.first == key(resetsAt))
        #expect(Set(keys) == [
            "claude.weekly.weekly.deficit.2026110309",
            "claude.weekly.weekly.deficit.2026110310",
            "claude.weekly.weekly.deficit.2026110311",
        ])
    }

    @Test func lookupKeysCrossDayBoundaries() throws {
        let keys = AlertKey.lookupKeys(
            provider: "codex",
            window: "session",
            rule: .sessionReset,
            threshold: nil,
            resetsAt: try date("2026-10-31T23:40:00Z")
        )
        #expect(keys == [
            "codex.session.session.reset.2026110100",
            "codex.session.session.reset.2026103123",
            "codex.session.session.reset.2026110101",
        ])
    }

    @Test func parseRoundTripsEveryRule() throws {
        let resetsAt = try date("2026-11-24T18:10:00Z")
        for rule in AlertRule.allCases {
            let threshold = rule == .sessionThreshold ? 80 : nil
            let made = AlertKey.make(provider: "claude", window: "session", rule: rule, threshold: threshold, resetsAt: resetsAt)
            let parsed = try #require(AlertKey.parse(made))
            #expect(parsed.rule == rule)
            #expect(parsed.threshold == threshold)
        }
    }

    @Test func parseRejectsUnknownKeys() {
        #expect(AlertKey.parse("first") == nil)
        #expect(AlertKey.parse("claude.session.session.unknown.2026112418") == nil)
        #expect(AlertKey.parse("") == nil)
    }
}
