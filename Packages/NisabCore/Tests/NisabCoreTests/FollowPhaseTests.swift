import Foundation
import Testing
@testable import NisabCore

struct FollowPhaseTests {
    private let now = Date(timeIntervalSince1970: 1_793_000_000)

    private func row(
        used: Double = 40, resetsIn: TimeInterval? = 3600, age: TimeInterval = 60,
        weeklyUsedUp: Bool = false, weeklyReturnsIn: TimeInterval? = nil
    ) -> FollowRow {
        FollowRow(
            provider: "claude", usedPercent: used, resetsAt: resetsIn.map(now.addingTimeInterval), isSession: true,
            observedAt: now.addingTimeInterval(-age), weeklyReturnsAt: weeklyReturnsIn.map(now.addingTimeInterval),
            isWeeklyUsedUp: weeklyUsedUp
        )
    }

    @Test func freshReadingIsCurrent() {
        #expect(row().phase(at: now) == .current)
        #expect(row(resetsIn: nil).phase(at: now) == .current)
    }

    @Test func readingIsOldAfterElevenMinutes() {
        #expect(row(age: 660).phase(at: now) == .current)
        #expect(row(age: 661).phase(at: now) == .old)
        #expect(row(resetsIn: nil, age: 661).phase(at: now) == .old)
    }

    @Test func readingFromTheFutureIsOldBeyondTheTolerance() {
        #expect(row(age: -300).phase(at: now) == .current)
        #expect(row(age: -301).phase(at: now) == .old)
    }

    @Test func fullUsageIsRunOut() {
        #expect(row(used: 99.9).phase(at: now) == .current)
        #expect(row(used: 100).phase(at: now) == .runOut)
        #expect(row(used: 104, age: 7200).phase(at: now) == .runOut)
        #expect(row(used: 100, resetsIn: nil).phase(at: now) == .runOut)
    }

    @Test func runOutShouldBeBackFromTheResetOn() {
        #expect(row(used: 100, resetsIn: 1).phase(at: now) == .runOut)
        #expect(row(used: 100, resetsIn: 0).phase(at: now) == .shouldBeBack)
        #expect(row(used: 100, resetsIn: -9000, age: 9900).phase(at: now) == .shouldBeBack)
    }

    @Test func percentageOfTheLastSessionIsHiddenAfterTheReset() {
        #expect(row(used: 60, resetsIn: 1).phase(at: now) == .current)
        #expect(row(used: 60, resetsIn: 0).phase(at: now) == .resetPassed)
        #expect(row(used: 60, resetsIn: -9000, age: 9900).phase(at: now) == .resetPassed)
    }

    @Test func usedUpWeekComesFirst() {
        #expect(row(weeklyUsedUp: true, weeklyReturnsIn: 86_400).phase(at: now) == .weeklyUsedUp)
        #expect(row(used: 100, resetsIn: -60, age: 7200, weeklyUsedUp: true, weeklyReturnsIn: 1).phase(at: now) == .weeklyUsedUp)
        #expect(row(weeklyUsedUp: true, weeklyReturnsIn: nil).phase(at: now) == .weeklyUsedUp)
    }

    @Test func usedUpWeekEndsAtItsReset() {
        #expect(row(used: 100, resetsIn: -60, weeklyUsedUp: true, weeklyReturnsIn: 0).phase(at: now) == .shouldBeBack)
        #expect(row(used: 60, resetsIn: -60, weeklyUsedUp: true, weeklyReturnsIn: 0).phase(at: now) == .resetPassed)
    }
}
