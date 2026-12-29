import Foundation
import Testing
@testable import NisabCore

struct ReturnPlanTests {
    private static let now = FollowFixture.now
    private static let reset = now + 3_600

    private static func readings(_ usages: [ProviderUsage], at date: Date = now - 60) -> [String: FollowReading] {
        Dictionary(uniqueKeysWithValues: usages.map { ($0.provider, FollowReading(usage: $0, observedAt: date)) })
    }

    private static func returns(
        _ usages: [ProviderUsage], choice: [String]? = nil, settings: AlertSettings = .defaults, timing: ReturnTiming = .afterAlertLevel, now: Date = now
    ) -> [PlannedReturn] {
        ReturnPlan.returns(
            choice: FollowChoice(choice ?? usages.map(\.provider)), readings: readings(usages), settings: settings, timing: timing, now: now
        )
    }

    private static func high(_ provider: String = "claude", used: Double = 85, resetsIn: TimeInterval? = 3_600, week: RateWindow? = FollowFixture.week(20)) -> ProviderUsage {
        FollowFixture.usage(provider, primary: FollowFixture.window(used, resetsIn: resetsIn), secondary: week)
    }

    private static func quiet(from start: Int, to end: Int, zone: String? = "GMT") -> AlertSettings {
        AlertSettings(quietHoursEnabled: true, quietStartMinute: start, quietEndMinute: end, quietTimeZone: zone)
    }

    private static func date(_ text: String) throws -> Date {
        try Date.ISO8601FormatStyle().parse(text)
    }

    @Test func aHighSessionIsPlannedAtItsReset() {
        let planned = Self.returns([Self.high()])
        #expect(planned == [PlannedReturn(provider: "claude", resetsAt: Self.reset)])
        #expect(planned.first?.identifier == "follow-return.claude")
    }

    @Test(arguments: [(79.9, false), (80, true), (100, true)])
    func onlyUsageAtTheLowestLevelIsPlanned(_ used: Double, _ isPlanned: Bool) {
        #expect(Self.returns([Self.high(used: used)]).isEmpty == !isPlanned)
    }

    @Test func theLowestLevelComesFromTheSettings() {
        #expect(Self.returns([Self.high(used: 60)], settings: AlertSettings(sessionThresholds: [100, 50])).count == 1)
        #expect(Self.returns([Self.high(used: 79)], settings: AlertSettings(sessionThresholds: [])).isEmpty)
        #expect(Self.returns([Self.high(used: 80)], settings: AlertSettings(sessionThresholds: [])).count == 1)
    }

    @Test func everyResetPlansBelowTheLevel() {
        #expect(Self.returns([Self.high(used: 5)], timing: .everyReset).count == 1)
    }

    @Test func resetAlertsOffPlanNothing() {
        #expect(Self.returns([Self.high()], settings: AlertSettings(sessionResetEnabled: false)).isEmpty)
        #expect(Self.returns([Self.high()], settings: AlertSettings(disabledProviders: ["claude"])).isEmpty)
    }

    @Test(arguments: [0, -1] as [TimeInterval])
    func aResetThatIsNotAheadPlansNothing(_ resetsIn: TimeInterval) {
        #expect(Self.returns([Self.high(resetsIn: resetsIn)]).isEmpty)
    }

    @Test func aMissingResetOrReadingPlansNothing() {
        #expect(Self.returns([Self.high(resetsIn: nil)]).isEmpty)
        #expect(Self.returns([], choice: ["claude"]).isEmpty)
        #expect(Self.returns([FollowFixture.usage(primary: FollowFixture.window(90, resetsIn: 3_600), error: "Timed out")]).isEmpty)
    }

    @Test func onlyFollowedProvidersArePlannedInTheirOrder() {
        let usages = [Self.high("claude"), Self.high("codex"), Self.high("gemini")]
        #expect(Self.returns(usages, choice: ["gemini", "claude"]).map(\.provider) == ["gemini", "claude"])
    }

    @Test func fiveReturnsInTheSameMinuteAreAllPlanned() {
        let names = ["claude", "codex", "gemini", "droid", "zai"]
        let usages = zip(names, 0...).map { Self.high($0, resetsIn: 3_600 + TimeInterval($1 * 10)) }
        #expect(Self.returns(usages).map(\.provider) == names)
    }

    @Test func antigravityAndCursorPlanNothing() {
        let short = FollowFixture.window(100, resetsIn: 3_600)
        let antigravity = FollowFixture.usage(
            "antigravity", primary: short, secondary: nil, extras: [ExtraRateWindow(id: "antigravity-quota-summary-gemini-5h", title: "Gemini 5-hour", window: short)]
        )
        #expect(antigravity.mainWindowsRepeatExtras)
        let cursor = FollowFixture.usage("cursor", primary: FollowFixture.window(100, resetsIn: 3_600, minutes: 43_200), secondary: nil)
        #expect(Self.returns([antigravity, cursor], timing: .everyReset).isEmpty)
        #expect(!ReturnPlan.canAnnounce(FollowChoice(["antigravity", "cursor"]), usages: [antigravity, cursor, Self.high()]))
        #expect(ReturnPlan.canAnnounce(FollowChoice(["cursor", "claude"]), usages: [antigravity, cursor, Self.high()]))
    }

    @Test func aUsedUpWeekBlocksTheReturn() {
        let usage = Self.high(week: FollowFixture.week(100))
        #expect(Self.returns([usage], timing: .everyReset).isEmpty)
        #expect(ReturnPlan.blocked(choice: FollowChoice(["claude"]), readings: Self.readings([usage]), now: Self.now)
            == [PlannedReturn(provider: "claude", resetsAt: Self.reset)])
    }

    @Test(arguments: [FollowFixture.week(99), FollowFixture.week(100, resetsIn: 3_600), nil])
    func aWeekThatDoesNotBlockKeepsTheReturn(_ week: RateWindow?) {
        let usage = Self.high(week: week)
        #expect(Self.returns([usage]).count == 1)
        #expect(ReturnPlan.blocked(choice: FollowChoice(["claude"]), readings: Self.readings([usage]), now: Self.now).isEmpty)
    }

    @Test func fableOnlyDoesNotBlock() {
        let extra = ExtraRateWindow(id: "fable", title: "Fable only", window: FollowFixture.week(100))
        let usage = FollowFixture.usage(primary: FollowFixture.window(100, resetsIn: 3_600), extras: [extra])
        #expect(Self.returns([usage]).count == 1)
    }

    @Test(arguments: [
        ("2026-10-26T21:59:59Z", true), ("2026-10-26T22:00:00Z", false), ("2026-10-26T23:59:00Z", false),
        ("2026-10-27T00:00:00Z", false), ("2026-10-27T06:59:59Z", false), ("2026-10-27T07:00:00Z", true),
    ])
    func quietHoursAcrossMidnightDecideAtTheReset(_ reset: String, _ isPlanned: Bool) throws {
        let reset = try Self.date(reset)
        let now = reset - 7_200
        let usage = Self.high(resetsIn: reset.timeIntervalSince(FollowFixture.now))
        #expect(Self.returns([usage], settings: Self.quiet(from: 1_320, to: 420), now: now).isEmpty == !isPlanned)
    }

    @Test func quietHoursFollowTheirOwnTimeZone() throws {
        let reset = try Self.date("2026-10-26T20:30:00Z")
        let usage = Self.high(resetsIn: reset.timeIntervalSince(FollowFixture.now))
        #expect(Self.returns([usage], settings: Self.quiet(from: 1_320, to: 420, zone: "Africa/Cairo"), now: reset - 60).isEmpty)
        #expect(Self.returns([usage], settings: Self.quiet(from: 1_320, to: 420, zone: "Europe/London"), now: reset - 60).count == 1)
    }

    @Test(arguments: [("2026-10-24T20:30:00Z", false), ("2026-10-25T20:30:00Z", true), ("2027-03-27T21:30:00Z", false), ("2027-03-28T20:30:00Z", false)])
    func quietHoursFollowDaylightChanges(_ reset: String, _ isPlanned: Bool) throws {
        let reset = try Self.date(reset)
        let usage = Self.high(resetsIn: reset.timeIntervalSince(FollowFixture.now))
        #expect(Self.returns([usage], settings: Self.quiet(from: 1_320, to: 420, zone: "Europe/Berlin"), now: reset - 21_600).isEmpty == !isPlanned)
    }
}
