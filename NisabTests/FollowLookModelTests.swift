import Foundation
import NisabCore
import Testing
@testable import Nisab

struct FollowLookModelTests {
    typealias Kind = FollowSamples.Kind
    typealias Week = FollowSamples.Week

    private let now = FollowSamples.evening
    private let english = FollowSamples.english

    private func model(
        _ kind: Kind, _ week: Week = .current, _ shows: FollowLook.Shows, isStale: Bool = false, isHidden: Bool = false, runsOutIn: TimeInterval? = nil
    ) -> FollowModel {
        let state = FollowSamples.state(FollowSamples.row(kind, runsOutIn: runsOutIn, week: week)).looking(FollowLook(shows: shows))
        return FollowModel(state, isStale: isStale, isHidden: isHidden, locale: english)
    }

    private func row(_ kind: Kind, _ week: Week = .current, _ shows: FollowLook.Shows, isStale: Bool = false, isHidden: Bool = false) throws -> FollowRowModel {
        try #require(model(kind, week, shows, isStale: isStale, isHidden: isHidden).rows.first)
    }

    @Test func theSessionAloneKeepsItsName() throws {
        let row = try row(.current, .current, .session)
        #expect(row.percent == "62%")
        #expect(row.label == .hours(5))
        #expect(row.week == nil)
        #expect(!row.spoken.contains("Weekly"))
        #expect(row.spoken.contains("Session 62% used"))
    }

    @Test func theWeekAloneTakesTheMainPlace() throws {
        let row = try row(.current, .current, .week)
        #expect(row.percent == "41%")
        #expect(row.number == "41")
        #expect(row.fraction == 0.41)
        #expect(row.label == .week)
        #expect(row.time == .days(3))
        #expect(row.week == nil)
        #expect(row.mark == .none)
        #expect(row.spoken.hasPrefix("Claude, Weekly 41% used, resets"))
        #expect(!row.spoken.contains("62"))
    }

    @Test(arguments: [FollowLook.Shows.session, .week], [Kind.runOut, .shouldBeBack])
    func aUsedUpSessionAndItsReturnStayVisible(_ shows: FollowLook.Shows, _ kind: Kind) throws {
        let chosen = try row(kind, .current, shows)
        let both = try row(kind, .current, .both)
        #expect(chosen.mark == both.mark)
        #expect(chosen.status == both.status)
        #expect(chosen.time == both.time)
        #expect(chosen.spoken.contains(both.status ?? ""))
    }

    @Test(arguments: [FollowLook.Shows.session, .week])
    func aUsedUpWeekStaysVisible(_ shows: FollowLook.Shows) throws {
        let row = try row(.weeklyUsedUp, .current, shows)
        #expect(row.mark == .waiting)
        #expect(row.status == "Weekly limit used up")
        #expect(row.spoken.contains("Weekly limit used up"))
        #expect(row.week?.percent ?? row.percent == "100%")
    }

    @Test func aFullWeekStaysVisibleBesideAnOpenSession() throws {
        #expect(try row(.current, .full, .session).week?.percent == "100%")
        #expect(try row(.current, .full, .week).percent == "100%")
    }

    @Test(arguments: FollowLook.Shows.allCases, [Kind.old, .resetPassed])
    func anOldReadingIsAlwaysMarked(_ shows: FollowLook.Shows, _ kind: Kind) throws {
        let model = model(kind, .current, shows)
        #expect(model.isOld)
        let row = try #require(model.rows.first)
        #expect(row.mark == .old || row.status != nil)
        #expect(row.spoken.contains("Old reading from"))
    }

    @Test func aStaleWeekIsMarkedOld() throws {
        let row = try row(.current, .current, .week, isStale: true)
        #expect(row.mark == .old)
        #expect(row.isDimmed)
    }

    @Test(arguments: [Week.withheld, .gone])
    func aWithheldWeekShowsADash(_ week: Week) throws {
        let row = try row(.current, week, .week)
        #expect(row.percent == "–")
        #expect(row.fraction == 0)
        #expect(!row.spoken.contains("41"))
    }

    @Test(arguments: FollowLook.Shows.allCases, [Kind.current, .old, .runOut, .weeklyUsedUp])
    func aProviderWithoutAWeekLooksTheSame(_ shows: FollowLook.Shows, _ kind: Kind) throws {
        #expect(try row(kind, .none, shows) == row(kind, .none, .both))
        #expect(try row(.days, .current, shows) == row(.days, .current, .both))
    }

    @Test func theSessionPaceLeavesWithTheSession() {
        #expect(model(.current, .current, .session, runsOutIn: 3_000).pace != nil)
        #expect(model(.current, .current, .week, runsOutIn: 3_000).pace == nil)
    }

    @Test(arguments: FollowLook.Shows.allCases)
    func hiddenUsageShowsNoNumber(_ shows: FollowLook.Shows) throws {
        for kind in [Kind.current, .runOut, .weeklyUsedUp] {
            let row = try row(kind, .current, shows, isHidden: true)
            #expect(row.percent == "–")
            #expect(row.fraction == 0)
            #expect(row.week?.percent ?? "–" == "–")
            #expect(row.spoken.hasPrefix("Claude, Usage hidden"))
            #expect(row.mark == .none)
        }
    }
}
