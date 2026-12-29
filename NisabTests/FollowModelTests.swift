import Foundation
import NisabCore
import Testing
@testable import Nisab

struct FollowModelTests {
    private let now = FollowSamples.evening
    private let english = FollowSamples.english

    private func model(_ kind: FollowSamples.Kind, isStale: Bool = false, isHidden: Bool = false, locale: Locale? = nil) throws -> FollowRowModel {
        let state = FollowSamples.state(FollowSamples.row(kind))
        return try #require(FollowModel(state, isStale: isStale, isHidden: isHidden, locale: locale ?? english).rows.first)
    }

    @Test func aCurrentSessionShowsItsPercentageAndATimer() throws {
        let row = try model(.current)
        #expect(row.title == "Claude")
        #expect(row.percent == "62%")
        #expect(row.fraction == 0.62)
        #expect(row.mark == .none)
        #expect(!row.isDimmed)
        #expect(row.status == nil)
        #expect(row.time == .timer(now...now.addingTimeInterval(1.7 * 3_600)))
    }

    @Test func anOldReadingIsDimmedAndMarked() throws {
        for row in [try model(.old), try model(.current, isStale: true)] {
            #expect(row.isDimmed)
            #expect(row.mark == .old)
            #expect(row.percent == "62%")
        }
    }

    @Test func aUsedUpSessionStaysBrightAndSaysWhenItIsBack() throws {
        let row = try model(.runOut)
        #expect(!row.isDimmed)
        #expect(row.mark == .waiting)
        #expect(row.fraction == 1)
        #expect(row.percent == "100%")
        #expect(row.status == "Back at \(FollowSamples.clock(now.addingTimeInterval(23.9 * 3_600)))")
        #expect(row.time == .timer(now...now.addingTimeInterval(23.9 * 3_600)))
    }

    @Test func aUsedUpSessionStaysBrightWhenItsReadingIsOld() throws {
        let row = FollowRow(
            provider: "claude", usedPercent: 100, resetsAt: now.addingTimeInterval(3_600), isSession: true, observedAt: now.addingTimeInterval(-3_600)
        )
        let first = try #require(FollowModel(FollowSamples.state(row), isStale: false, locale: english).rows.first)
        #expect(!first.isDimmed)
        #expect(first.mark == .waiting)
    }

    @Test func aResetWithoutAReadingHidesTheOldPercentage() throws {
        let row = try model(.resetPassed)
        #expect(row.percent == "–")
        #expect(row.fraction == 0)
        #expect(row.time == nil)
        #expect(row.status == "New session, waiting for a reading")
    }

    @Test func aMonthlyLimitIsNotCalledASession() {
        let row = FollowRow(provider: "cursor", usedPercent: 18, resetsAt: now.addingTimeInterval(-60), isSession: false, observedAt: now.addingTimeInterval(-90))
        #expect(FollowModel(FollowSamples.state(row), isStale: false, locale: english).rows.first?.status == "Reset, waiting for a reading")
    }

    @Test func aReturnIsNotPromised() throws {
        let row = try model(.shouldBeBack)
        #expect(row.percent == nil)
        #expect(row.mark == .back)
        #expect(row.time == nil)
        #expect(row.status == "should be back")
    }

    @Test func aUsedUpWeekHasNoCountdown() throws {
        let row = try model(.weeklyUsedUp)
        #expect(row.percent == nil)
        #expect(row.mark == .waiting)
        #expect(row.time == nil)
        #expect(row.status == "Weekly limit used up")
    }

    @Test func theNarrowIslandHasNoNumberWithoutAPercentage() throws {
        #expect(try model(.current).number == "62")
        #expect(try model(.resetPassed).number == "–")
        #expect(try model(.shouldBeBack).number == nil)
        #expect(try model(.weeklyUsedUp).number == nil)
    }

    @Test func aShortRowStartsItsStatusWithACapital() throws {
        let starts = ["en": "Should", "es": "Debería", "fr": "Devrait", "tr": "Geri", "de": "Sollte", "pt-BR": "Deve"]
        for (language, start) in starts {
            let locale = FollowSamples.locale(language)
            let row = try model(.shouldBeBack, locale: locale)
            #expect(row.shortStatus(locale: locale)?.hasPrefix(start) == true)
            #expect(row.status?.hasPrefix(start) == false)
        }
        for language in FollowSamples.languages {
            let locale = FollowSamples.locale(language)
            for kind in FollowSamples.phases {
                let status = try model(kind, locale: locale).shortStatus(locale: locale)
                #expect(status == status.map { $0.prefix(1).uppercased(with: locale) + $0.dropFirst() })
            }
        }
        #expect(try model(.current).shortStatus(locale: english) == nil)
    }

    @Test func aLongLimitShowsDays() throws {
        #expect(try model(.days).time == .days(29))
        #expect(try model(.runOutForDays).time == .days(29))
        #expect(try model(.runOutForDays).status == nil)
    }

    @Test func aLongLimitNearItsResetShowsATimer() throws {
        let reset = now.addingTimeInterval(86_400)
        let row = FollowRow(provider: "cursor", usedPercent: 18, resetsAt: reset, isSession: false, observedAt: now)
        #expect(FollowModel(FollowSamples.state(row), isStale: false, locale: english).rows.first?.time == .timer(now...reset))
    }

    @Test func aLimitWithoutAResetHasNoTime() throws {
        let row = FollowRow(provider: "cursor", usedPercent: 18, resetsAt: nil, isSession: false, observedAt: now)
        #expect(FollowModel(FollowSamples.state(row), isStale: false, locale: english).rows.first?.time == nil)
    }

    @Test(arguments: [("en", 4, "4 days"), ("en", 1, "1 day"), ("ar", 4, "4 أيام"), ("de", 4, "4 Tage"), ("ja", 4, "4日")])
    func daysAreWrittenOut(_ language: String, _ days: Int, _ text: String) {
        #expect(FollowRowModel.days(days, locale: FollowSamples.locale(language)) == text)
    }

    @Test(arguments: FollowSamples.Kind.allCases, [false, true])
    func lockScreenAlwaysHasTheReadingTime(_ kind: FollowSamples.Kind, isStale: Bool) {
        let row = FollowSamples.row(kind)
        let model = FollowModel(FollowSamples.state(row), isStale: isStale, locale: english)
        #expect(model.readingTime.contains(FollowSamples.clock(row.observedAt)))
        let isNextDay = isStale && [.old, .runOut, .weeklyUsedUp, .runOutForDays].contains(kind)
        #expect(model.shortReadingTime == (isNextDay ? WidgetReadingDate.day(row.observedAt, locale: english) : FollowSamples.clock(row.observedAt)))
    }

    @Test func theOldestReadingTimeIsShown() {
        let state = FollowSamples.state([.current, .old])
        let model = FollowModel(state, isStale: false, locale: english)
        #expect(model.readingTime == "Old reading from \(FollowSamples.clock(now.addingTimeInterval(-1_200)))")
        #expect(model.isOld)
    }

    @Test func aFreshReadingIsNotCalledOld() {
        let model = FollowModel(FollowSamples.state([.current, .runOut]), isStale: false, locale: english)
        #expect(model.readingTime == "Read at \(FollowSamples.clock(now.addingTimeInterval(-60)))")
        #expect(!model.isOld)
    }

    @Test func aReadingFromAnotherDayHasItsDate() {
        let row = FollowRow(
            provider: "claude", usedPercent: 40, resetsAt: nil, isSession: true, observedAt: now.addingTimeInterval(-86_400)
        )
        let model = FollowModel(FollowSamples.state(row), isStale: false, locale: english)
        #expect(model.readingTime == "Old reading from \(WidgetReadingDate.formatted(row.observedAt, relativeTo: now, locale: english))")
        #expect(model.shortReadingTime == WidgetReadingDate.day(row.observedAt, locale: english))
    }

    @Test func paceLineSaysWhenTheSessionRunsOut() {
        let state = FollowSamples.state(FollowSamples.row(runsOutIn: 3_000))
        #expect(FollowModel(state, isStale: false, locale: english).pace == "Runs out around \(FollowSamples.clock(now.addingTimeInterval(3_000)))")
        #expect(FollowModel(state, isStale: true, locale: english).pace == nil)
    }

    @Test(arguments: [(599.0, false), (600.0, true), (601.0, true)])
    func paceLineNeverShowsATimeThatCanPassBeforeTheNextRedraw(_ seconds: TimeInterval, _ showsTime: Bool) throws {
        let state = FollowSamples.state(FollowSamples.row(runsOutIn: seconds))
        #expect(state.changesAt == now.addingTimeInterval(600))
        let model = FollowModel(state, isStale: false, locale: english)
        #expect(try #require(model.pace).contains(FollowSamples.clock(now.addingTimeInterval(seconds))) == showsTime)
        #expect(showsTime || model.pace == "Could run out any minute")
        #expect(model.rows.first?.isDimmed == false)
    }

    @Test func paceLineIsHiddenWithTheUsage() {
        let state = FollowSamples.state(FollowSamples.row(runsOutIn: 3_000))
        #expect(FollowModel(state, isStale: false, isHidden: true, locale: english).pace == nil)
    }

    @Test func theSettingReplacesTheTimerOnlyWhenTheReadingIsOld() {
        func shows(_ kind: FollowSamples.Kind, _ setting: OldReadingShows, isStale: Bool = false) -> Bool {
            FollowModel(FollowSamples.state(FollowSamples.row(kind), shows: setting), isStale: isStale, locale: english).oldReadingClock != nil
        }
        #expect(shows(.old, .readingTime))
        #expect(shows(.current, .readingTime, isStale: true))
        #expect(!shows(.old, .resetTimer))
        #expect(!shows(.current, .readingTime))
        #expect(!shows(.runOut, .readingTime))
        #expect(FollowModel(FollowSamples.state([.old, .old], shows: .readingTime), isStale: false, locale: english).oldReadingClock == nil)
    }

    @Test func voiceOverReadsNamePercentTimeAndAge() throws {
        let read = FollowSamples.clock(now.addingTimeInterval(-60))
        let reset = FollowSamples.clock(now.addingTimeInterval(1.7 * 3_600))
        let resetDay = WidgetReadingDate.formatted(now.addingTimeInterval(1.7 * 3_600), relativeTo: now, locale: english)
        #expect(reset != resetDay)
        #expect(try model(.current).spoken == "Claude, 62% used, resets \(resetDay), Read at \(read)")
        #expect(try model(.current, isStale: true).spoken == "Claude, 62% used, resets \(resetDay), Old reading from \(read)")
        let back = FollowSamples.clock(now.addingTimeInterval(23.9 * 3_600))
        #expect(try model(.runOut).spoken == "Claude, 100% used, Back at \(back), Read at \(read)")
        #expect(try model(.weeklyUsedUp).spoken == "Claude, Weekly limit used up, Read at \(read)")
        let old = FollowSamples.clock(now.addingTimeInterval(-1_200))
        #expect(try model(.shouldBeBack).spoken == "Claude, should be back, Read at \(old)")
        #expect(try model(.resetPassed).spoken == "Claude, New session, waiting for a reading, Old reading from \(old)")
    }

    @Test func voiceOverReadsArabic() throws {
        let arabic = FollowSamples.locale("ar")
        let read = FollowSamples.clock(now.addingTimeInterval(-60), arabic)
        let reset = WidgetReadingDate.formatted(now.addingTimeInterval(1.7 * 3_600), relativeTo: now, locale: arabic)
        #expect(try model(.current, locale: arabic).spoken.withoutIsolates == "Claude، استُخدم 62%، يتجدد \(reset)، آخر قراءة \(read)")
        #expect(try model(.current, isStale: true, locale: arabic).spoken.withoutIsolates == "Claude، استُخدم 62%، يتجدد \(reset)، قراءة قديمة، \(read)")
    }

    @Test func voiceOverReadsEveryProvider() {
        let model = FollowModel(FollowSamples.state(Array(repeating: .current, count: 5)), isStale: false, locale: english)
        for title in ["Antigravity", "Claude", "Codex", "Cursor", "Gemini"] {
            #expect(model.spoken.contains(title))
        }
    }

    @Test func hiddenUsageIsTheSameForEveryPercentage() throws {
        let row = try model(.current, isHidden: true)
        #expect(row.spoken == "Claude, Usage hidden, Read at \(FollowSamples.clock(now.addingTimeInterval(-60)))")
        #expect(row.fraction == 0)
        #expect(row.percent != "62%")
        let usedUp = try model(.weeklyUsedUp, isHidden: true)
        #expect(usedUp == row)
    }

    @Test(arguments: [(FollowSamples.Kind.current, false), (.current, true), (.old, false), (.resetPassed, false)])
    func hiddenUsageDoesNotShowThatTheLimitWasReached(_ kind: FollowSamples.Kind, _ isStale: Bool) {
        let afternoon = now.addingTimeInterval(-8 * 3_600)
        let models = [62.0, 100.0].map { used in
            let state = FollowSamples.state(FollowSamples.row(kind, used: used, now: afternoon), now: afternoon, shows: .readingTime)
            return FollowModel(state, isStale: isStale, isHidden: true, locale: english)
        }
        #expect(models[0] == models[1])
        #expect(!models[0].isOld)
        #expect(models[0].oldReadingClock == nil)
    }
}

@MainActor
struct StopFollowingIntentTests {
    @Test func onlyFollowingForRealClearsTheChoice() throws {
        let name = "follow-intent-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(Data("x".utf8), forKey: FollowStorage.choiceKey)
        StopFollowingIntent.clearChoice(isSample: true, in: defaults)
        #expect(defaults.data(forKey: FollowStorage.choiceKey) != nil)
        StopFollowingIntent.clearChoice(isSample: false, in: defaults)
        #expect(defaults.data(forKey: FollowStorage.choiceKey) == nil)
    }

    @Test(arguments: [true, false])
    func theAppStopsWhenItIsConnected(isSample: Bool) async throws {
        var stopped: [Bool] = []
        StopFollowingIntent.stop = { stopped.append($0) }
        defer { StopFollowingIntent.stop = nil }
        _ = try await StopFollowingIntent(isSample: isSample).perform()
        #expect(stopped == [isSample])
    }

    @Test func shortcutsDoesNotOfferIt() {
        #expect(!StopFollowingIntent.isDiscoverable)
    }
}

struct SampleLinkTests {
    @Test func sampleLinkKeepsItsMark() throws {
        let url = try #require(WidgetLink.url(provider: "codex", isSample: true))
        #expect(url.absoluteString == "nisab://sample/codex")
        let link = try #require(WidgetLink(url: url))
        #expect(link.provider == "codex")
        #expect(link.isSample)
        #expect(WidgetLink.url(provider: link.provider, isSample: link.isSample) == url)
        #expect(WidgetLink(url: try #require(WidgetLink.url(isSample: true)))?.isSample == true)
        #expect(WidgetLink(url: try #require(URL(string: "nisab://provider/codex")))?.isSample == false)
        #expect(WidgetLink(url: try #require(URL(string: "nisab://sample/codex/extra")))?.provider == nil)
    }
}
