import Foundation
import Testing
@testable import NisabCore

private let now = FollowFixture.now
private let week = FollowRow.Week(usedPercent: 20, resetsAt: now.addingTimeInterval(259_200), windowMinutes: 10_080)

struct FollowSecondLimitTests {
    private func row(_ usage: ProviderUsage) throws -> FollowRow {
        try #require(FollowFixture.state([usage])?.rows.first)
    }

    private func extra(_ name: String, _ window: RateWindow) -> ExtraRateWindow {
        ExtraRateWindow(id: "antigravity-quota-summary-\(name)", title: name, window: window)
    }

    private func antigravity(_ extras: ExtraRateWindow...) -> ProviderUsage {
        FollowFixture.usage("antigravity", primary: FollowFixture.week(41), secondary: FollowFixture.week(100), extras: extras)
    }

    @Test func aSessionCarriesItsWeek() throws {
        let row = try row(FollowFixture.usage())
        #expect(row.usedPercent == 40)
        #expect(row.week == week)
    }

    @Test(arguments: [300, 1440, 43_200, 44_640, nil])
    func theShownLimitCarriesItsRealLength(minutes: Int?) throws {
        #expect(try row(FollowFixture.usage(primary: FollowFixture.window(40, resetsIn: 3600, minutes: minutes))).windowMinutes == minutes)
    }

    @Test(arguments: [0, -5])
    func aLengthThatMakesNoSenseIsUnknown(minutes: Int) throws {
        #expect(try row(FollowFixture.usage(primary: FollowFixture.window(40, resetsIn: 3600, minutes: minutes))).windowMinutes == nil)
    }

    @Test func aWeekWithoutALengthOrAResetIsStillTheWeek() throws {
        let found = try row(FollowFixture.usage(secondary: FollowFixture.week(20, resetsIn: nil, minutes: nil))).week
        #expect(found == FollowRow.Week(usedPercent: 20, resetsAt: nil, windowMinutes: nil))
    }

    @Test(arguments: [300, 1440, 43_200])
    func aSecondLimitOfAnotherLengthIsNotTheWeek(minutes: Int) throws {
        #expect(try row(FollowFixture.usage(secondary: FollowFixture.week(20, minutes: minutes))).week == nil)
    }

    @Test func aWeekThatResetsBeforeTheSessionIsCarried() throws {
        #expect(try row(FollowFixture.usage(secondary: FollowFixture.week(100, resetsIn: 1800))).week?.usedPercent == 100)
    }

    @Test func fableOnlyIsNotTheWeek() throws {
        let fable = ExtraRateWindow(id: "claude-weekly-scoped-fable", title: "Fable only", window: FollowFixture.week(90))
        #expect(try row(FollowFixture.usage(secondary: nil, extras: [fable])).week == nil)
        #expect(try row(FollowFixture.usage(extras: [fable])).week == week)
    }

    @Test func aProviderWithOneLimitHasNoSecondValue() throws {
        #expect(try row(FollowFixture.usage("cursor", primary: FollowFixture.week(55, minutes: 43_200), secondary: nil)).week == nil)
        #expect(try row(FollowFixture.usage(primary: nil)).week == nil)
        #expect(try row(FollowFixture.usage(primary: FollowFixture.week(20), secondary: nil)).week == nil)
        #expect(try row(FollowFixture.usage(secondary: nil)).week == nil)
    }

    @Test func aMonthBesideAWeekHasNoSecondValue() throws {
        #expect(try row(FollowFixture.usage(primary: FollowFixture.week(55, minutes: 43_200))).week == nil)
    }

    @Test func antigravityCarriesTheWeekOfTheModelsItShows() throws {
        let session = extra("gemini-5h", FollowFixture.window(85, resetsIn: 7200))
        let other = extra("3p-weekly", FollowFixture.week(70))
        let gemini = extra("gemini-weekly", FollowFixture.week(20))
        #expect(try row(antigravity(session, gemini, other)).week == week)
        #expect(try row(antigravity(session, other, gemini)).week == week)
        #expect(try row(antigravity(session, other)).week == nil)
        #expect(try row(antigravity(gemini, session)).week == nil)
    }

    @Test func realReadingsCarryBothLimits() throws {
        let usages = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-12-24-v0.88.json"))
        let rows = try #require(FollowFixture.state(usages)?.rows)
        #expect(rows.map(\.provider) == ["claude", "antigravity"])
        #expect(rows.map(\.usedPercent) == [20, 85.25])
        #expect(rows.map(\.windowMinutes) == [300, 300])
        #expect(rows.map { $0.week?.usedPercent } == [20, 40.5])
        #expect(rows.map { $0.week?.windowMinutes } == [10_080, 10_080])
    }

    @Test func theSecondValueSurvivesEveryCopy() throws {
        let alone = FollowFixture.state([FollowFixture.usage(pace: FollowFixture.pace(eta: 1800))])
        let both = FollowFixture.state([FollowFixture.usage("codex")], choice: ["claude", "codex"], published: alone)
        let kept = FollowFixture.state([], choice: ["claude", "codex"], published: both, at: now.addingTimeInterval(1800))
        for state in [alone, both, kept] {
            let rows = try #require(state?.rows)
            #expect(rows.allSatisfy { $0.week == week && $0.windowMinutes == 300 })
        }
    }
}

struct FollowWeekChangeTests {
    private func row(
        _ provider: String = "claude", used: Double = 40, resetsIn: TimeInterval? = 3600, age: TimeInterval = 0, weekResetsIn: TimeInterval?
    ) -> FollowRow {
        FollowRow(
            provider: provider, usedPercent: used, resetsAt: resetsIn.map(now.addingTimeInterval), isSession: true,
            observedAt: now.addingTimeInterval(-age), windowMinutes: 300,
            week: .init(usedPercent: 20, resetsAt: weekResetsIn.map(now.addingTimeInterval), windowMinutes: 10_080)
        )
    }

    private func state(_ rows: FollowRow..., after seconds: TimeInterval = 0) -> FollowState {
        FollowState(rows: rows, preparedAt: now.addingTimeInterval(seconds))
    }

    private func change(_ state: FollowState) -> TimeInterval? {
        state.changesAt?.timeIntervalSince(now)
    }

    @Test func theWeeklyResetIsTheNextChangeWhenNothingElseIs() {
        #expect(change(state(row(used: 100, resetsIn: nil, weekResetsIn: 7200))) == 7200)
        #expect(change(state(row(resetsIn: -60, weekResetsIn: 7200))) == 7200)
        #expect(change(state(row(used: 100, resetsIn: -60, weekResetsIn: 7200), row("codex", resetsIn: -60, weekResetsIn: 5000))) == 5000)
    }

    @Test func aWeeklyResetThatHasPassedIsNoChange() {
        #expect(change(state(row(resetsIn: -60, weekResetsIn: -30))) == nil)
        #expect(change(state(row(resetsIn: -60, weekResetsIn: 0))) == nil)
    }

    @Test func theWeeklyResetNeverTakesTheRedrawThatTheRowsNeed() {
        #expect(change(state(row(weekResetsIn: 300))) == 660)
        let runOut = row(used: 100, weekResetsIn: 300)
        #expect(change(state(runOut)) == 3600)
        #expect(state(runOut).phase(of: runOut, isStale: true) == .shouldBeBack)
    }

    @Test func aCurrentWeekIsOffered() {
        let row = row(weekResetsIn: 86_400)
        #expect(state(row).week(of: row, isStale: false) == row.week)
        #expect(state(row).week(of: row, isStale: true) == row.week)
    }

    @Test func aWeekWithoutAResetIsOffered() {
        let row = row(weekResetsIn: nil)
        #expect(state(row).week(of: row, isStale: true) == row.week)
    }

    @Test func noWeekIsOfferedWithoutOne() {
        let row = FollowRow(provider: "cursor", usedPercent: 18, resetsAt: nil, isSession: false, observedAt: now)
        #expect(state(row).week(of: row, isStale: false) == nil)
    }

    @Test func aNumberThatResetsBeforeTheNextRedrawIsWithheld() {
        for row in [row(weekResetsIn: 300), row(used: 100, weekResetsIn: 300)] {
            let shown = state(row).week(of: row, isStale: false)
            #expect(shown == .init(usedPercent: nil, resetsAt: now.addingTimeInterval(300), windowMinutes: 10_080))
        }
    }

    @Test func theOldNumberIsGoneAfterTheWeeklyReset() {
        let gone = FollowRow.Week(usedPercent: nil, resetsAt: nil, windowMinutes: 10_080)
        let waiting = row(resetsIn: -60, weekResetsIn: 7200)
        #expect(state(waiting).week(of: waiting, isStale: false) == waiting.week)
        #expect(state(waiting).week(of: waiting, isStale: true) == gone)
        #expect(state(waiting, after: 7200).week(of: waiting, isStale: false) == gone)
        let early = row(weekResetsIn: 300)
        #expect(state(early).week(of: early, isStale: true) == gone)
    }

    @Test func aKeptRowLosesTheOldNumberToo() throws {
        let usage = FollowFixture.usage(secondary: FollowFixture.week(20, resetsIn: 7200))
        let published = FollowFixture.state([usage])
        let kept = try #require(FollowFixture.state([], choice: ["claude"], published: published, at: now.addingTimeInterval(7201)))
        #expect(kept.week(of: kept.rows[0], isStale: false)?.usedPercent == nil)
        #expect(kept.rows[0].week?.usedPercent == 20)
    }

    @Test func aRefreshAfterTheSessionResetArmsTheWeeklyReset() {
        let row = row(used: 100, weekResetsIn: 7200)
        let published = state(row)
        #expect(change(published) == 3600)
        #expect(published.week(of: row, isStale: true) == row.week)
        let refreshed = state(row, after: 3700)
        #expect(published.needsUpdate(to: refreshed, at: now.addingTimeInterval(3700)))
        #expect(change(refreshed) == 7200)
        #expect(refreshed.week(of: row, isStale: true)?.usedPercent == nil)
    }

    @Test func aNewWeeklyNumberNeedsAnUpdate() {
        let old = row(weekResetsIn: 86_400)
        #expect(state(old).needsUpdate(to: state(row(weekResetsIn: 90_000)), at: now))
        #expect(!state(old).needsUpdate(to: state(old), at: now))
    }
}

struct FollowBuild17Tests {
    private struct Row: Codable, Equatable {
        let provider: String
        let usedPercent: Double
        let resetsAt: Date?
        let isSession: Bool
        let observedAt: Date
        let weeklyReturnsAt: Date?
        let isWeeklyUsedUp: Bool
        let runsOutAt: Date?
    }

    private struct State: Codable, Equatable {
        let rows: [Row]
        let preparedAt: Date
        let changesAt: Date?
        let oldReadingShows: OldReadingShows
    }

    private static let full = #"""
    {"changesAt":814693400,"oldReadingShows":"readingTime","preparedAt":814692800,"rows":[{"isSession":true,"isWeeklyUsedUp":true,\#
    "observedAt":814692740,"provider":"claude","resetsAt":814696400,"runsOutAt":814694540,"usedPercent":40.5,"weeklyReturnsAt":814952000},\#
    {"isSession":false,"isWeeklyUsedUp":false,"observedAt":814692740,"provider":"cursor","usedPercent":18}]}
    """#
    private static let bare = #"""
    {"oldReadingShows":"resetTimer","preparedAt":814692800,"rows":[{"isSession":true,"isWeeklyUsedUp":false,"observedAt":814692800,\#
    "provider":"codex","usedPercent":100}]}
    """#

    private func encoded(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try #require(String(bytes: try encoder.encode(value), encoding: .utf8))
    }

    @Test func readsAStateOfBuild17() throws {
        let rows = [
            FollowRow(
                provider: "claude", usedPercent: 40.5, resetsAt: now.addingTimeInterval(3600), isSession: true, observedAt: now.addingTimeInterval(-60),
                weeklyReturnsAt: now.addingTimeInterval(259_200), isWeeklyUsedUp: true, runsOutAt: now.addingTimeInterval(1740)
            ),
            FollowRow(provider: "cursor", usedPercent: 18, resetsAt: nil, isSession: false, observedAt: now.addingTimeInterval(-60)),
        ]
        let state = try JSONDecoder().decode(FollowState.self, from: Data(Self.full.utf8))
        #expect(state == FollowState(rows: rows, preparedAt: now, oldReadingShows: .readingTime))
        #expect(state.rows.allSatisfy { $0.week == nil && $0.windowMinutes == nil })
    }

    @Test(arguments: [full, bare])
    func aStateWithoutTheNewValuesIsWrittenAsBuild17WroteIt(json: String) throws {
        let state = try JSONDecoder().decode(FollowState.self, from: Data(json.utf8))
        #expect(try encoded(state) == json)
    }

    @Test func build17ReadsAStateWithTheNewValues() throws {
        let old = try JSONDecoder().decode(FollowState.self, from: Data(Self.full.utf8))
        let rows = old.rows.map {
            FollowRow(
                provider: $0.provider, usedPercent: $0.usedPercent, resetsAt: $0.resetsAt, isSession: $0.isSession, observedAt: $0.observedAt,
                weeklyReturnsAt: $0.weeklyReturnsAt, isWeeklyUsedUp: $0.isWeeklyUsedUp, runsOutAt: $0.runsOutAt, windowMinutes: 300, week: week
            )
        }
        let look = FollowLook(shows: .week, compact: .rings, besideOne: .nothing, layout: .columns)
        let new = try encoded(FollowState(rows: rows, preparedAt: old.preparedAt, oldReadingShows: old.oldReadingShows, look: look))
        #expect(new.contains("\"look\""))
        let read = try JSONDecoder().decode(State.self, from: Data(new.utf8))
        #expect(try encoded(read) == Self.full)
    }
}
