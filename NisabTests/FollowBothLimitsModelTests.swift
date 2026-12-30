import Foundation
import NisabCore
import Testing
@testable import Nisab

struct FollowBothLimitsModelTests {
    typealias Kind = FollowSamples.Kind
    typealias Week = FollowSamples.Week

    private let now = FollowSamples.evening
    private let english = FollowSamples.english

    private func model(
        _ kind: Kind, _ week: Week = .current, isStale: Bool = false, isHidden: Bool = false, locale: Locale? = nil
    ) throws -> FollowRowModel {
        let state = FollowSamples.state(FollowSamples.row(kind, week: week))
        return try #require(FollowModel(state, isStale: isStale, isHidden: isHidden, locale: locale ?? english).rows.first)
    }

    private func day(_ hours: Double, _ locale: Locale? = nil) -> String {
        WidgetReadingDate.formatted(now.addingTimeInterval(hours * 3_600), relativeTo: now, locale: locale ?? english)
    }

    @Test func aRowCarriesBothLimits() throws {
        let row = try model(.current)
        #expect(row.percent == "62%")
        #expect(row.label == .hours(5))
        let week = try #require(row.week)
        #expect(week.percent == "41%")
        #expect(week.fraction == 0.41)
        #expect(week.time == .days(3))
        #expect(!week.isDimmed)
        #expect(!week.isUsedUp)
    }

    @Test(arguments: [(300, "5h"), (60, "1h"), (1_440, "24h"), (10_080, "Week"), (9_000, "Week"), (43_200, "Month"), (44_640, "Month"), (40_320, "Month")])
    func aLimitIsNamedByItsLength(_ minutes: Int, _ text: String) {
        #expect(FollowLimitName(minutes: minutes, hasWeek: false)?.text(english) == text)
    }

    @Test(arguments: [nil, 90, 20_160, 525_600])
    func aLimitOfAnotherLengthHasNoName(_ minutes: Int?) {
        #expect(FollowLimitName(minutes: minutes, hasWeek: false) == nil)
        #expect(FollowLimitName(minutes: minutes, hasWeek: true)?.text(english) == "Session")
        #expect(FollowLimitName(minutes: minutes, hasWeek: true)?.shortText(english) == nil)
    }

    @Test(arguments: [
        ("en", "5h", "Week", "Wk"), ("ar", "5 س", "أسبوع", "أسبوع"), ("de", "5h", "Woche", "W"), ("es", "5h", "Semana", "S"), ("fr", "5h", "Semaine", "S"),
        ("tr", "5sa", "Hafta", "Hf"), ("pt-BR", "5h", "Semana", "S"), ("ja", "5h", "週", "週"), ("zh-Hans", "5h", "周", "周")
    ])
    func theNamesAreShortInEveryLanguage(_ language: String, _ hours: String, _ week: String, _ shortWeek: String) {
        let locale = FollowSamples.locale(language)
        #expect(FollowLimitName.hours(5).text(locale).withoutIsolates == hours)
        #expect(FollowLimitName.week.text(locale) == week)
        #expect(FollowLimitName.week.shortText(locale) == shortWeek)
    }

    @Test func aMonthlyLimitHasItsNameAndNoSecondValue() throws {
        let row = try model(.days)
        #expect(row.label == .month)
        #expect(row.week == nil)
        #expect(row.percent == "62%")
    }

    @Test(arguments: Kind.allCases)
    func aRowOfBuild17HasNoNameAndNoSecondValue(_ kind: Kind) throws {
        let row = try model(kind, .none)
        #expect(row.label == nil)
        #expect(row.week == nil)
    }

    @Test(arguments: [Kind.current, .runOut, .old], [Week.withheld, .gone])
    func aWithheldWeekShowsADashAndAnEmptyBar(_ kind: Kind, _ week: Week) throws {
        let shown = try #require(try model(kind, week).week)
        #expect(shown.percent == "–")
        #expect(shown.fraction == 0)
        #expect((shown.time == nil) == (week == .gone))
    }

    @Test func theWeeklyNumberIsGoneOnceItHasReset() throws {
        #expect(try model(.current, .withheld, isStale: true).week?.percent == "–")
        #expect(try model(.current, .withheld, isStale: true).week?.time == nil)
    }

    @Test func aWeekWithoutAResetHasNoTime() throws {
        let week = try #require(try model(.current, .withoutReset).week)
        #expect(week.percent == "41%")
        #expect(week.time == nil)
    }

    @Test(arguments: [(Kind.current, false), (.old, true), (.runOut, false), (.shouldBeBack, true), (.resetPassed, true)])
    func theWeekIsDimmedWhenItsReadingMayNoLongerBeTrue(_ kind: Kind, _ isDimmed: Bool) throws {
        #expect(try model(kind).week?.isDimmed == isDimmed)
        #expect(try model(kind, isStale: true).week?.isDimmed == true)
    }

    @Test func aUsedUpWeekShowsWhatTheSessionStillHas() throws {
        let states = FollowSamples.state([.weeklyUsedUp, .current], week: .current)
        let row = try #require(FollowModel(states, isStale: false, locale: english).rows.first)
        #expect(row.percent == "62%")
        #expect(row.fraction == 0.62)
        #expect(row.time == nil)
        #expect(row.isBlocked)
        #expect(row.mark == .waiting)
        #expect(row.status == "Weekly limit used up")
        #expect(row.week?.percent == "100%")
        #expect(row.week?.fraction == 1)
        #expect(row.week?.isUsedUp == true)
        #expect(row.week?.time == .days(4))
    }

    @Test func aUsedUpWeekHidesASessionThatResetsBeforeTheNextRedraw() throws {
        let row = try model(.weeklyUsedUp)
        #expect(row.percent == "–")
        #expect(row.fraction == 0)
        #expect(row.week?.percent == "100%")
        #expect(row.number == nil)
    }

    @Test func aFullWeekThatDoesNotBlockTheSessionIsOnlyANumber() throws {
        let row = try model(.current, .full)
        #expect(!row.isBlocked)
        #expect(row.week?.percent == "100%")
        #expect(row.week?.isUsedUp == false)
        #expect(row.status == nil)
    }

    @Test func voiceOverNamesBothLimits() throws {
        let read = FollowSamples.clock(now.addingTimeInterval(-60))
        let old = FollowSamples.clock(now.addingTimeInterval(-1_200))
        let back = FollowSamples.clock(now.addingTimeInterval(23.9 * 3_600))
        let week = "Weekly 41% used, resets \(day(76))"
        #expect(try model(.current).spoken == "Claude, Session 62% used, resets \(day(1.7)), \(week), Read at \(read)")
        #expect(try model(.current, isStale: true).spoken == "Claude, Session 62% used, resets \(day(1.7)), \(week), Old reading from \(read)")
        #expect(try model(.runOut).spoken == "Claude, Session 100% used, Back at \(back), \(week), Read at \(read)")
        #expect(try model(.shouldBeBack).spoken == "Claude, should be back, \(week), Read at \(old)")
        #expect(try model(.resetPassed).spoken == "Claude, New session, waiting for a reading, \(week), Old reading from \(old)")
        #expect(try model(.weeklyUsedUp).spoken == "Claude, Weekly limit used up, resets \(day(96)), Read at \(read)")
        #expect(try model(.current, .withoutReset).spoken == "Claude, Session 62% used, resets \(day(1.7)), Weekly 41% used, Read at \(read)")
        #expect(try model(.days).spoken == "Claude, Month 62% used, resets \(day(29.5 * 24)), Read at \(read)")
    }

    @Test func voiceOverSaysTheSessionTooWhileTheWeekIsUsedUp() throws {
        let state = FollowSamples.state([.weeklyUsedUp, .current], week: .current)
        let row = try #require(FollowModel(state, isStale: false, locale: english).rows.first)
        #expect(row.spoken.contains("Weekly limit used up, resets \(day(96)), Session 62% used, Read at"))
    }

    @Test func voiceOverNeverSaysAWithheldNumber() throws {
        let withheld = try model(.current, .withheld)
        #expect(!withheld.spoken.contains("41"))
        #expect(withheld.spoken.contains("Weekly, resets \(day(1 / 3_600))"))
        let gone = try model(.current, .gone)
        #expect(!gone.spoken.contains("41"))
        #expect(gone.spoken.contains("Weekly, Reset, waiting for a reading"))
    }

    @Test func voiceOverNamesBothLimitsInArabic() throws {
        let arabic = FollowSamples.locale("ar")
        let read = FollowSamples.clock(now.addingTimeInterval(-60), arabic)
        let spoken = try model(.current, locale: arabic).spoken.withoutIsolates
        #expect(spoken == "Claude، الجلسة: استُخدم 62%، يتجدد \(day(1.7, arabic))، الأسبوع: استُخدم 41%، يتجدد \(day(76, arabic))، آخر قراءة \(read)")
    }

    @Test(arguments: [(Kind.current, Week.current), (.old, .current), (.weeklyUsedUp, .current), (.current, .full)])
    func hiddenUsageHidesTheWeek(_ kind: Kind, _ week: Week) throws {
        let row = try model(kind, week, isHidden: true)
        #expect(row.week?.percent == "–")
        #expect(row.week?.fraction == 0)
        #expect(row.week?.isUsedUp == false)
        #expect(row.week?.isDimmed == false)
        #expect(!row.isBlocked)
        #expect(row.spoken.hasPrefix("Claude, Usage hidden, "))
        #expect(!row.spoken.contains("Weekly"))
    }

    @Test func aSmallRingShowsOnlyTheSession() throws {
        let row = try model(.current)
        #expect(row.unmarked.week == nil)
        #expect(row.unmarked.fraction == row.fraction)
    }

    @Test(arguments: [(1, false), (2, false), (3, true), (4, true), (5, true)])
    @MainActor func theHeaderMovesUpWhenThreeProvidersHaveTwoLimits(_ count: Int, _ movesUp: Bool) {
        let kinds = Array(repeating: Kind.current, count: count)
        #expect(FollowLockScreenView.hasTopLine(FollowSamples.state(kinds, week: .current)) == movesUp)
        #expect(FollowLockScreenView.hasTopLine(FollowSamples.state(kinds)) == (count > 3))
    }
}
