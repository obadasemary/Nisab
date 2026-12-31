import Foundation
import Testing
@testable import NisabCore

private let now = FollowFixture.now

struct FollowBlockedSessionTests {
    private func blocked(resetsIn: TimeInterval?, used: Double = 62) -> FollowRow {
        FollowRow(
            provider: "claude", usedPercent: used, resetsAt: resetsIn.map(now.addingTimeInterval), isSession: true, observedAt: now,
            weeklyReturnsAt: now.addingTimeInterval(259_200), isWeeklyUsedUp: true, windowMinutes: 300,
            week: .init(usedPercent: 100, resetsAt: now.addingTimeInterval(259_200), windowMinutes: 10_080)
        )
    }

    private func current() -> FollowRow {
        FollowRow(provider: "codex", usedPercent: 35, resetsAt: now.addingTimeInterval(7_200), isSession: true, observedAt: now)
    }

    @Test func aSessionThatResetsBeforeTheNextRedrawIsWithheldWhileTheWeekIsUsedUp() {
        let row = blocked(resetsIn: 3_600)
        let state = FollowState(rows: [row], preparedAt: now)
        #expect(state.sessionPercent(of: row, isStale: false) == nil)
        #expect(state.sessionPercent(of: row, isStale: true) == nil)
    }

    @Test func aSessionThatOutlastsTheNextRedrawIsShownWhileTheWeekIsUsedUp() {
        let row = blocked(resetsIn: 3_600)
        let state = FollowState(rows: [row, current()], preparedAt: now)
        #expect(state.sessionPercent(of: row, isStale: false) == 62)
        #expect(state.sessionPercent(of: row, isStale: true) == 62)
    }

    @Test func aSessionThatHasResetIsWithheldWhileTheWeekIsUsedUp() {
        let row = blocked(resetsIn: -60)
        #expect(FollowState(rows: [row, current()], preparedAt: now).sessionPercent(of: row, isStale: false) == nil)
    }

    @Test func aSessionWithoutAResetIsShown() {
        let row = blocked(resetsIn: nil)
        #expect(FollowState(rows: [row], preparedAt: now).sessionPercent(of: row, isStale: false) == 62)
    }

    @Test func everyOtherPhaseKeepsItsPercentage() {
        let row = current()
        let state = FollowState(rows: [row], preparedAt: now)
        #expect(state.sessionPercent(of: row, isStale: false) == 35)
        #expect(state.sessionPercent(of: row, isStale: true) == 35)
    }
}
