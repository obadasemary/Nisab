import Foundation
import Testing
@testable import NisabCore

private let now = Date(timeIntervalSince1970: 1_793_000_000)

private func row(
    _ provider: String = "claude", used: Double = 40, resetsIn: TimeInterval? = 3600, age: TimeInterval = 0,
    weeklyReturnsIn: TimeInterval? = nil, weeklyUsedUp: Bool = false
) -> FollowRow {
    FollowRow(
        provider: provider, usedPercent: used, resetsAt: resetsIn.map(now.addingTimeInterval), isSession: true,
        observedAt: now.addingTimeInterval(-age), weeklyReturnsAt: weeklyReturnsIn.map(now.addingTimeInterval), isWeeklyUsedUp: weeklyUsedUp
    )
}

private func state(_ rows: [FollowRow], after seconds: TimeInterval = 0, shows: OldReadingShows = .resetTimer) -> FollowState {
    FollowState(rows: rows, preparedAt: now.addingTimeInterval(seconds), oldReadingShows: shows)
}

struct FollowNextChangeTests {
    private func change(_ rows: [FollowRow], after seconds: TimeInterval = 0) -> TimeInterval? {
        state(rows, after: seconds).changesAt?.timeIntervalSince(now)
    }

    @Test func nextChangeIsTheAgeOfAFreshReading() {
        #expect(change([row()]) == 660)
        #expect(change([row(age: 100)]) == 560)
        #expect(change([row(resetsIn: nil)]) == 660)
    }

    @Test func aResetBeforeTheAgeLimitComesFirst() {
        #expect(change([row(resetsIn: 300)]) == 300)
    }

    @Test(arguments: 1...5)
    func theEarliestChangeOfAnyProviderCounts(count: Int) {
        let rows = (1...count).map { row("provider\($0)", age: Double($0) * 10) }
        #expect(change(rows) == 660 - Double(count) * 10)
        #expect(change(rows.reversed()) == 660 - Double(count) * 10)
    }

    @Test func nextChangeOfARunOutProviderIsItsReset() {
        #expect(change([row(used: 100)]) == 3600)
        #expect(change([row(used: 100, resetsIn: nil)]) == nil)
    }

    @Test func runOutBesideAFreshOneChangesWithTheFreshOne() {
        #expect(change([row(used: 100), row("codex")]) == 660)
    }

    @Test func nextChangeOfAUsedUpWeekIsItsReset() {
        #expect(change([row(weeklyReturnsIn: 86_400, weeklyUsedUp: true)]) == 86_400)
        #expect(change([row(weeklyUsedUp: true)]) == nil)
    }

    @Test func nextChangeOfAnOldReadingIsItsReset() {
        #expect(change([row(age: 900)]) == 3600)
        #expect(change([row(resetsIn: nil, age: 900)]) == nil)
    }

    @Test func aFutureReadingOnlyChangesAtItsReset() {
        #expect(change([row(age: -400)]) == 3600)
        #expect(change([row(resetsIn: nil, age: -400)]) == nil)
        #expect(change([row(used: 100), row("codex", age: -400)]) == 3600)
    }

    @Test func nothingChangesAfterTheReset() {
        #expect(change([row(resetsIn: -60), row("codex", used: 100, resetsIn: -60)]) == nil)
    }

    @Test func theNextChangeIsNeverInThePast() {
        #expect(change([row()], after: 660) == 661)
    }
}

struct FollowStaleTests {
    private func phases(_ rows: [FollowRow], isStale: Bool) -> [FollowRow.Phase] {
        let state = state(rows)
        return rows.map { state.phase(of: $0, isStale: isStale) }
    }

    @Test func freshReadingDims() {
        #expect(phases([row()], isStale: false) == [.current])
        #expect(phases([row()], isStale: true) == [.old])
        #expect(phases([row(resetsIn: nil)], isStale: true) == [.old])
    }

    @Test func aResetWithinTheAgeLimitIsShown() {
        #expect(phases([row(resetsIn: 300)], isStale: true) == [.resetPassed])
        #expect(phases([row(used: 100, resetsIn: 300)], isStale: true) == [.shouldBeBack])
    }

    @Test func resetBeforeTheAgeLimitStillDimsTheOthers() {
        let rows = [row(resetsIn: 300), row("codex"), row("gemini", used: 100)]
        #expect(state(rows).changesAt == now.addingTimeInterval(300))
        #expect(phases(rows, isStale: true) == [.resetPassed, .old, .runOut])
    }

    @Test func resetAfterTheAgeLimitStaysOld() {
        #expect(phases([row(), row("codex", used: 100)], isStale: true) == [.old, .runOut])
    }

    @Test func futureReadingIsOldAndStaysOld() {
        let rows = [row(age: -400), row("codex", used: 100, resetsIn: 500)]
        #expect(state(rows).changesAt == now.addingTimeInterval(500))
        #expect(phases(rows, isStale: false) == [.old, .runOut])
        #expect(phases(rows, isStale: true) == [.old, .shouldBeBack])
    }

    @Test func usedUpWeekEndsWhenTheSessionResetsToo() {
        let blocked = row(used: 100, weeklyReturnsIn: 7200, weeklyUsedUp: true)
        #expect(phases([blocked], isStale: false) == [.weeklyUsedUp])
        #expect(phases([blocked], isStale: true) == [.shouldBeBack])
    }

    @Test func nothingChangesWithoutANextChange() {
        #expect(phases([row(resetsIn: -60)], isStale: true) == [.resetPassed])
        #expect(phases([row(resetsIn: nil, age: 900)], isStale: true) == [.old])
    }

    @Test func theOldestReadingTimeIsShown() {
        #expect(state([row(age: 60), row("codex", age: 500), row("cursor", age: 5)]).oldestReadingAt == now.addingTimeInterval(-500))
    }
}

struct FollowUpdateTests {
    private func needsUpdate(_ old: FollowState, _ rows: [FollowRow], after seconds: TimeInterval) -> Bool {
        old.needsUpdate(to: state(rows, after: seconds), at: now.addingTimeInterval(seconds))
    }

    @Test func sameLookNeedsNone() {
        #expect(!needsUpdate(state([row()]), [row()], after: 300))
        #expect(!needsUpdate(state([row(resetsIn: nil)]), [row(resetsIn: nil)], after: 700))
        #expect(!needsUpdate(state([row(resetsIn: 300)]), [row(resetsIn: 300)], after: 700))
    }

    @Test func aNewReadingNeedsAnUpdate() {
        #expect(needsUpdate(state([row()]), [row(used: 41, age: -300)], after: 300))
    }

    @Test func aNewOrderNeedsAnUpdate() {
        #expect(needsUpdate(state([row(), row("codex")]), [row("codex"), row()], after: 0))
    }

    @Test func changedSettingNeedsAnUpdate() {
        #expect(state([row()]).needsUpdate(to: state([row()], shows: .readingTime), at: now))
    }

    @Test func sameRowsAfterAResetNeedAnUpdate() {
        let rows = [row(resetsIn: nil), row("codex", used: 100, resetsIn: 900)]
        #expect(!needsUpdate(state(rows), rows, after: 600))
        #expect(needsUpdate(state(rows), rows, after: 900))
    }

    @Test func aRowThatDimmedEarlyNeedsAnUpdate() {
        let rows = [row(resetsIn: 300), row("codex", resetsIn: nil)]
        #expect(needsUpdate(state(rows), rows, after: 400))
    }

    @Test func unchangedRefreshAfterAgingArmsTheNextChange() {
        let published = state([row()])
        #expect(needsUpdate(published, [row()], after: 720))
        let armed = state([row()], after: 720)
        #expect(armed.changesAt == now.addingTimeInterval(3600))
        #expect(armed.phase(of: row(), isStale: true) == .resetPassed)
        #expect(!needsUpdate(armed, [row()], after: 1000))
    }

    @Test func twoResetsOneAfterTheOtherAreBothArmed() {
        let rows = [row(used: 100, resetsIn: 100), row("codex", used: 100, resetsIn: 200)]
        let first = state(rows)
        #expect(first.changesAt == now.addingTimeInterval(100))
        #expect(needsUpdate(first, rows, after: 150))
        let second = state(rows, after: 150)
        #expect(second.changesAt == now.addingTimeInterval(200))
        #expect(rows.map { second.phase(of: $0, isStale: true) } == [.shouldBeBack, .shouldBeBack])
        #expect(!needsUpdate(second, rows, after: 250))
    }
}
