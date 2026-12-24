import Foundation
import Testing
@testable import NisabCore

struct AlertWireSample: Sendable, CustomTestStringConvertible {
    let body: String
    let fact: AlertMessage.Fact

    var testDescription: String { body }

    static let all: [AlertWireSample] = [
        .init(body: "7% ahead of pace", fact: .aheadOfPace(percent: 7, runsOutIn: nil)),
        .init(body: "7% ahead of pace — runs out in 2d 3h", fact: .aheadOfPace(percent: 7, runsOutIn: .days(2, hours: 3))),
        .init(body: "Runs out 1d before the reset", fact: .runsOutEarly(by: .days(1, hours: 0))),
        .init(body: "Used up — resets in 3h", fact: .usedUp(resetsIn: .hours(3, minutes: 0))),
        .init(body: "80% used — resets in 1h 20m", fact: .used(percent: 80, resetsIn: .hours(1, minutes: 20))),
        .init(body: "80% used — resetting…", fact: .used(percent: 80, resetsIn: nil)),
        .init(body: "Reset — a new window is available", fact: .resetNewWindow),
        .init(body: "Reset — 45m available", fact: .resetAvailable(.minutes(45))),
        .init(body: "Reset — 1 hour available", fact: .resetHours(1)),
        .init(body: "Reset — 5 hours available", fact: .resetHours(5)),
    ]
}

struct AlertMessageTests {
    @Test(arguments: AlertWireSample.all)
    func writesAndReadsEveryShape(_ sample: AlertWireSample) {
        let message = AlertMessage(provider: "codex", windowName: "weekly", fact: sample.fact)
        #expect(message.wireTitle == "Codex weekly")
        #expect(message.wireBody == sample.body)
        #expect(AlertMessage(provider: "codex", title: "Codex weekly", body: sample.body) == message)
    }

    @Test func keepsAWindowNameWithSpaces() throws {
        let message = try #require(AlertMessage(provider: "codex", title: "Codex Fable only", body: "7% ahead of pace"))
        #expect(message.windowName == "Fable only")
        #expect(message.wireTitle == "Codex Fable only")
    }

    @Test(arguments: [
        ("Codex weekly", ""),
        ("", "7% ahead of pace"),
        ("Codex", "7% ahead of pace"),
        ("Codex ", "7% ahead of pace"),
        ("Claude weekly", "7% ahead of pace"),
        ("🎉 weekly", "7% ahead of pace"),
        ("Codex weekly", "07% ahead of pace"),
        ("Codex weekly", "7% ahead of pace - runs out in 2d 3h"),
        ("Codex weekly", "80% used — resets in 25h 61m"),
        ("Codex weekly", "80% used — resets in 99999999999999999999d"),
        ("Codex weekly", "Runs out 9223372036854775807d 99h before the reset"),
        ("Codex weekly", "Reset — 1 hours available"),
        ("Codex weekly", "-5% ahead of pace"),
        ("Codex weekly", "-5% used — resets in 2h"),
        ("Codex weekly", "Reset — 0 hours available"),
        ("Codex weekly", "Reset — -3 hours available"),
        ("Codex weekly", "Something new"),
    ])
    func rejectsTextItCannotWriteBack(_ title: String, _ body: String) {
        #expect(AlertMessage(provider: "codex", title: title, body: body) == nil)
    }

    @Test(arguments: [("", " weekly"), ("codex", "Codex  "), ("codex", "Codex \t")])
    func rejectsAnAlertWithoutNames(_ provider: String, _ title: String) {
        #expect(AlertMessage(provider: provider, title: title, body: "7% ahead of pace") == nil)
    }

    @Test(arguments: [
        (0, "0m"), (3_599, "59m"), (3_600, "1h"), (4_800, "1h 20m"), (86_399, "23h 59m"), (86_400, "1d"), (183_600, "2d 3h"),
    ])
    func durationsOnTheWire(_ seconds: Int, _ text: String) {
        #expect(AlertDuration(seconds: seconds).wireText == text)
        #expect(AlertDuration(wireText: text) == AlertDuration(seconds: seconds))
    }
}
