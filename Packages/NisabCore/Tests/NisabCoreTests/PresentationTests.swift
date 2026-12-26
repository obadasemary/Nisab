import Foundation
import Testing
@testable import NisabCore

private let countdowns: [(Int, String)] = [
    (34 * 60, "resets in 34m"),
    (4 * 3600 + 23 * 60, "resets in 4h 23m"),
    (5 * 86_400 + 15 * 3600, "resets in 5d 15h"),
    (2 * 86_400, "resets in 2d"),
    (30, "resetting…"),
    (-600, "resetting…"),
]

@Test(arguments: countdowns)
func countdown(seconds: Int, expected: String) {
    let now = Date()
    #expect(CountdownFormatter.resets(now.addingTimeInterval(TimeInterval(seconds)), now: now) == expected)
}

private let remainingTimes: [(Int, String)] = [
    (34 * 60, "34m"),
    (23 * 3600 + 54 * 60, "23h 54m"),
    (2 * 86_400 + 5 * 3600, "2d 5h"),
    (2 * 86_400, "2d"),
    (60, "now"),
    (-600, "now"),
]

@Test(arguments: remainingTimes)
func remaining(seconds: Int, expected: String) {
    let now = Date()
    #expect(CountdownFormatter.remaining(now.addingTimeInterval(TimeInterval(seconds)), now: now) == expected)
}

@Test func deficitPaceText() throws {
    let claude = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))[0]
    let text = PaceTextBuilder.text(for: claude.secondaryPace, now: Date())
    #expect(text == PaceText(headline: "13% in deficit", detail: "runs out in 2d 21h", tone: .deficit))
}

@Test func reservePaceText() throws {
    let claude = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-10-28.json"))[0]
    #expect(PaceTextBuilder.text(for: claude.primaryPace, now: Date()) == PaceText(headline: "54% in reserve", detail: "lasts until reset", tone: .reserve))
}
