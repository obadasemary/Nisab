import Foundation
import Testing
@testable import NisabCore

struct AlertHistoryTests {
    private func date(_ text: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: text))
    }

    private func event(_ key: String, at firedAt: Date) -> AlertEvent {
        AlertEvent(
            key: key,
            firedAt: firedAt,
            provider: "claude",
            kind: .weeklyDeficit,
            threshold: 0,
            title: "t",
            body: "b",
            windowResetsAt: nil
        )
    }

    @Test func groupsByDayNewestFirst() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 3 * 3600))
        let events = [
            event("a", at: try date("2026-11-03T05:00:00Z")),
            event("b", at: try date("2026-11-03T22:30:00Z")),
            event("c", at: try date("2026-11-03T10:00:00Z")),
            event("d", at: try date("2026-11-04T08:00:00Z")),
        ]
        let days = AlertHistory.days(events, calendar: calendar)
        #expect(days.count == 2)
        #expect(days[0].day == calendar.startOfDay(for: try date("2026-11-04T08:00:00Z")))
        #expect(days[0].events.map(\.key) == ["d", "b"])
        #expect(days[1].day == calendar.startOfDay(for: try date("2026-11-03T05:00:00Z")))
        #expect(days[1].events.map(\.key) == ["c", "a"])
        #expect(days[0].id == days[0].day)
    }

    @Test func sameFiredAtOrdersByKey() throws {
        let calendar = Calendar(identifier: .gregorian)
        let firedAt = try date("2026-11-03T10:00:00Z")
        let events = [
            event("c", at: firedAt),
            event("a", at: firedAt),
            event("d", at: try date("2026-11-03T11:00:00Z")),
            event("b", at: firedAt),
        ]
        let days = AlertHistory.days(events, calendar: calendar)
        #expect(days.count == 1)
        #expect(days[0].events.map(\.key) == ["d", "a", "b", "c"])
    }

    @Test func emptyHistoryHasNoDays() {
        #expect(AlertHistory.days([], calendar: Calendar(identifier: .gregorian)).isEmpty)
    }

    @Test func leadTimeText() {
        #expect(AlertText.leadTime(hours: 6) == "6h")
        #expect(AlertText.leadTime(hours: 12) == "12h")
        #expect(AlertText.leadTime(hours: 24) == "1d")
        #expect(AlertText.leadTime(hours: 30) == "1d 6h")
        #expect(AlertText.leadTime(hours: 96) == "4d")
    }
}
