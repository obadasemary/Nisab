import Foundation
import Testing
@testable import NisabCore

struct FollowContinuationTests {
    private static let start = Date(timeIntervalSince1970: 1_798_000_000)
    private static let offer = start + FollowLifetime.continueAfter

    private func state(preparedAt: Date, observedAt: Date? = nil, used: Double = 40, resetsAt: Date? = nil) -> FollowState {
        let row = FollowRow(
            provider: "claude", usedPercent: used, resetsAt: resetsAt, isSession: true, observedAt: observedAt ?? preparedAt
        )
        return FollowState(rows: [row], preparedAt: preparedAt)
    }

    @Test func theOfferComesBeforeTheEnd() {
        #expect(FollowLifetime.limit == 8 * 3_600)
        #expect(FollowLifetime.continueAfter < FollowLifetime.limit)
    }

    @Test func aFreshCardHasNoButton() {
        #expect(!state(preparedAt: Self.start).offersContinue(since: Self.start, isStale: false))
        #expect(!state(preparedAt: Self.offer - 1).offersContinue(since: Self.start, isStale: false))
    }

    @Test func anUpdateNearTheEndHasTheButton() {
        #expect(state(preparedAt: Self.offer).offersContinue(since: Self.start, isStale: false))
    }

    @Test func theSampleNeverHasTheButton() {
        let state = state(preparedAt: Self.offer)
        #expect(!state.offersContinue(since: nil, isStale: false))
        #expect(!state.offersContinue(since: nil, isStale: true))
        #expect(!state.needsContinue(since: nil, at: Self.offer))
        #expect(state.staleDate(since: nil) == state.changesAt)
    }

    @Test func theRedrawForTheReadingIsKept() {
        let state = state(preparedAt: Self.start)
        #expect(state.changesAt == Self.start + Freshness.staleAfter)
        #expect(state.staleDate(since: Self.start) == state.changesAt)
        #expect(state.isOutdated(since: Self.start, isStale: true))
        #expect(!state.isOutdated(since: Self.start, isStale: false))
        #expect(!state.offersContinue(since: Self.start, isStale: true))
    }

    @Test func aReadingThatChangesNearTheEndBringsTheButton() {
        let state = state(preparedAt: Self.offer - 60)
        #expect(state.staleDate(since: Self.start) == state.changesAt)
        #expect(state.isOutdated(since: Self.start, isStale: true))
        #expect(state.offersContinue(since: Self.start, isStale: true))
    }

    @Test(arguments: [nil, FollowLifetime.limit, FollowLifetime.limit + 3_600])
    func aCardWithNothingElseToRedrawRedrawsForTheButton(_ resetsIn: TimeInterval?) {
        let prepared = Self.start + 3_600
        let state = state(preparedAt: prepared, observedAt: Self.start, resetsAt: resetsIn.map { Self.start + $0 })
        #expect(state.changesAt == resetsIn.map { Self.start + $0 })
        #expect(state.staleDate(since: Self.start) == Self.offer)
        #expect(state.offersContinue(since: Self.start, isStale: true))
        #expect(!state.isOutdated(since: Self.start, isStale: true))
    }

    @Test func aCardThatHasTheButtonKeepsItsOwnRedraw() {
        let state = state(preparedAt: Self.offer, observedAt: Self.start, resetsAt: Self.start + FollowLifetime.limit + 60)
        #expect(state.staleDate(since: Self.start) == state.changesAt)
    }

    @Test func anUpdateIsNeededOnceForTheButton() {
        let old = state(preparedAt: Self.start)
        #expect(!old.needsContinue(since: Self.start, at: Self.offer - 1))
        #expect(old.needsContinue(since: Self.start, at: Self.offer))
        #expect(!state(preparedAt: Self.offer).needsContinue(since: Self.start, at: Self.offer + 60))
        let redrawn = state(preparedAt: Self.start + 3_600, observedAt: Self.start)
        #expect(!redrawn.needsContinue(since: Self.start, at: Self.offer + 60))
    }
}
