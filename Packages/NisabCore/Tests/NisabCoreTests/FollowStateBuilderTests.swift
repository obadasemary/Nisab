import Foundation
import Testing
@testable import NisabCore

private let now = FollowFixture.now

struct FollowLimitTests {
    private func row(_ usage: ProviderUsage) throws -> FollowRow {
        try #require(FollowFixture.state([usage])?.rows.first)
    }

    @Test func showsTheSession() throws {
        let row = try row(FollowFixture.usage())
        #expect(row.usedPercent == 40)
        #expect(row.resetsAt == now.addingTimeInterval(3600))
        #expect(row.observedAt == now.addingTimeInterval(-60))
        #expect(row.isSession)
    }

    @Test func aFirstWindowWithoutALengthBesideAWeekIsTheSession() throws {
        let row = try row(FollowFixture.usage(primary: FollowFixture.window(40, resetsIn: 3600, minutes: nil)))
        #expect(row.usedPercent == 40)
        #expect(row.isSession)
    }

    @Test func cursorShowsItsMonth() throws {
        let row = try row(FollowFixture.usage("cursor", primary: FollowFixture.week(55, resetsIn: 864_000, minutes: 43_200), secondary: nil))
        #expect(row.usedPercent == 55)
        #expect(!row.isSession)
    }

    @Test func antigravityShowsItsFirstHeadlineLimit() throws {
        let extras = [
            ExtraRateWindow(id: "antigravity-quota-summary-gemini-5h", title: "Gemini 5-hour", window: FollowFixture.window(85, resetsIn: 7200)),
            ExtraRateWindow(id: "antigravity-quota-summary-gemini-weekly", title: "Gemini weekly", window: FollowFixture.week(40)),
        ]
        let row = try row(FollowFixture.usage("antigravity", primary: FollowFixture.week(40), secondary: FollowFixture.week(100), extras: extras))
        #expect(row.usedPercent == 85)
        #expect(row.isSession)
        #expect(!row.isWeeklyUsedUp)
    }

    @Test func aWindowWithoutAResetIsShown() throws {
        let row = try row(FollowFixture.usage(primary: FollowFixture.window(0, resetsIn: nil)))
        #expect(row.resetsAt == nil)
        #expect(row.isSession)
    }

    @Test func aProviderWithoutWindowsIsLeftOut() {
        let empty = FollowFixture.usage("codex", primary: nil, secondary: nil)
        #expect(FollowFixture.state([FollowFixture.usage(), empty])?.rows.map(\.provider) == ["claude"])
        #expect(FollowFixture.state([empty]) == nil)
    }
}

struct FollowWeekTests {
    private func row(week: RateWindow, session: RateWindow = FollowFixture.window(100, resetsIn: 3600)) throws -> FollowRow {
        try #require(FollowFixture.state([FollowFixture.usage(primary: session, secondary: week)])?.rows.first)
    }

    @Test func usedUpWeekBlocksTheReturn() throws {
        let row = try row(week: FollowFixture.week(100))
        #expect(row.isWeeklyUsedUp)
        #expect(row.weeklyReturnsAt == now.addingTimeInterval(259_200))
    }

    @Test func usedUpWeekWithoutAResetBlocks() throws {
        let row = try row(week: FollowFixture.week(100, resetsIn: nil))
        #expect(row.isWeeklyUsedUp)
        #expect(row.weeklyReturnsAt == nil)
    }

    @Test func secondWindowWithoutALengthCountsAsTheWeek() throws {
        #expect(try row(week: FollowFixture.week(100, minutes: nil)).isWeeklyUsedUp)
    }

    @Test func shortSecondWindowIsNotTheWeek() throws {
        #expect(try !row(week: FollowFixture.week(100, minutes: 1440)).isWeeklyUsedUp)
    }

    @Test func weekWithRoomDoesNotBlock() throws {
        let row = try row(week: FollowFixture.week(99.9))
        #expect(!row.isWeeklyUsedUp)
        #expect(row.weeklyReturnsAt == nil)
    }

    @Test(arguments: [1800.0, 3600.0])
    func weeklyThatResetsBeforeTheSessionDoesNotBlock(resetsIn: TimeInterval) throws {
        #expect(try !row(week: FollowFixture.week(100, resetsIn: resetsIn)).isWeeklyUsedUp)
    }

    @Test func usedUpWeekBlocksASessionThatHasNotStarted() throws {
        #expect(try row(week: FollowFixture.week(100), session: FollowFixture.window(0, resetsIn: nil)).isWeeklyUsedUp)
    }

    @Test func fableOnlyDoesNotBlock() throws {
        let fable = ExtraRateWindow(id: "claude-weekly-scoped-fable", title: "Fable only", window: FollowFixture.week(100))
        let row = try #require(FollowFixture.state([FollowFixture.usage(extras: [fable])])?.rows.first)
        #expect(!row.isWeeklyUsedUp)
    }

    @Test func onlyASessionCanBeBlocked() throws {
        let row = try row(week: FollowFixture.week(100), session: FollowFixture.week(40, resetsIn: 864_000, minutes: 43_200))
        #expect(!row.isWeeklyUsedUp)
    }
}

struct FollowPaceTests {
    private func runsOutIn(_ usage: ProviderUsage, age: TimeInterval = 60) throws -> TimeInterval? {
        try #require(FollowFixture.state([usage], age: age)?.rows.first).runsOutAt?.timeIntervalSince(now)
    }

    @Test func runOutTimeCountsFromTheReading() throws {
        #expect(try runsOutIn(FollowFixture.usage(pace: FollowFixture.pace(eta: 1800)), age: 600) == 1200)
    }

    @Test func runOutTimeIsEstimatedWithoutAPace() throws {
        let session = FollowFixture.window(80, resetsIn: 7200 - 600)
        #expect(try runsOutIn(FollowFixture.usage(primary: session), age: 600) == 2700 - 600)
    }

    @Test func runOutTimeComesFromTheLimitThatIsShown() throws {
        let extra = ExtraRateWindow(id: "antigravity-quota-summary-gemini-5h", title: "Gemini 5-hour", window: FollowFixture.window(80, resetsIn: 7200))
        let usage = FollowFixture.usage("antigravity", primary: FollowFixture.week(40), extras: [extra], pace: FollowFixture.pace(eta: 60))
        #expect(try runsOutIn(usage, age: 0) == 2700)
    }

    @Test func noRunOutTimeWhenTheSessionLasts() throws {
        #expect(try runsOutIn(FollowFixture.usage(pace: FollowFixture.pace(eta: 1800, lasts: true))) == nil)
        #expect(try runsOutIn(FollowFixture.usage(pace: FollowFixture.pace(eta: nil))) == nil)
        #expect(try runsOutIn(FollowFixture.usage(pace: FollowFixture.pace(eta: 3660))) == nil)
    }

    @Test func noRunOutTimeThatHasPassed() throws {
        #expect(try runsOutIn(FollowFixture.usage(pace: FollowFixture.pace(eta: 60))) == nil)
        #expect(try runsOutIn(FollowFixture.usage(pace: FollowFixture.pace(eta: 61))) == 1)
    }

    @Test func noRunOutTimeWithoutAReset() throws {
        #expect(try runsOutIn(FollowFixture.usage(primary: FollowFixture.window(40, resetsIn: nil), pace: FollowFixture.pace(eta: 1800))) == nil)
    }

    @Test func noRunOutTimeForALongLimit() throws {
        let month = FollowFixture.week(55, resetsIn: 864_000, minutes: 43_200)
        #expect(try runsOutIn(FollowFixture.usage("cursor", primary: month, secondary: nil, pace: FollowFixture.pace(eta: 1800))) == nil)
    }

    @Test func paceLineOnlyWithOneProvider() {
        let claude = FollowFixture.usage(pace: FollowFixture.pace(eta: 1800))
        let codex = FollowFixture.usage("codex", pace: FollowFixture.pace(eta: 1800))
        #expect(FollowFixture.state([claude, codex])?.rows.map(\.runsOutAt) == [nil, nil])
    }
}
