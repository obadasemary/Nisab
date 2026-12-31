import Foundation
import Testing
@testable import NisabCore

private let now = FollowFixture.now

struct FollowLookTests {
    private static let custom = FollowLook(shows: .week, compact: .rings, besideOne: .nothing, layout: .columns)

    private func row(
        used: Double = 62, resetsIn: TimeInterval = 7_200, age: TimeInterval = 60, week: Double? = 41, weekResetsIn: TimeInterval = 86_400,
        isBlocked: Bool = false
    ) -> FollowRow {
        FollowRow(
            provider: "claude", usedPercent: used, resetsAt: now.addingTimeInterval(resetsIn), isSession: true, observedAt: now.addingTimeInterval(-age),
            weeklyReturnsAt: isBlocked ? now.addingTimeInterval(weekResetsIn) : nil, isWeeklyUsedUp: isBlocked, windowMinutes: 300,
            week: week.map { .init(usedPercent: $0, resetsAt: now.addingTimeInterval(weekResetsIn), windowMinutes: 10_080) }
        )
    }

    private func shown(_ row: FollowRow, _ shows: FollowLook.Shows, isStale: Bool = false) -> FollowLook.Shows {
        FollowState(rows: [row], preparedAt: now, look: FollowLook(shows: shows)).shows(of: row, isStale: isStale)
    }

    @Test func theDefaultLookAddsNothingToTheState() throws {
        let plain = FollowState(rows: [row()], preparedAt: now)
        let looking = FollowState(rows: [row()], preparedAt: now, look: FollowLook())
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(try encoder.encode(plain) == encoder.encode(looking))
        #expect(try !#require(String(bytes: encoder.encode(looking), encoding: .utf8)).contains("look"))
        #expect(looking.look == FollowLook())
    }

    @Test func aChangedLookReadsBack() throws {
        let state = FollowState(rows: [row()], preparedAt: now, look: Self.custom)
        let copy = try JSONDecoder().decode(FollowState.self, from: JSONEncoder().encode(state))
        #expect(copy == state)
        #expect(copy.look == Self.custom)
    }

    @Test func anUnknownValueFallsBackAlone() throws {
        let json = Data(#"{"shows":"month","compact":"rings","layout":7}"#.utf8)
        #expect(try JSONDecoder().decode(FollowLook.self, from: json) == FollowLook(compact: .rings))
    }

    @Test func aChangedLookNeedsAnUpdate() {
        let plain = FollowState(rows: [row()], preparedAt: now)
        let custom = plain.looking(Self.custom)
        #expect(plain.needsUpdate(to: custom, at: now))
        #expect(custom.needsUpdate(to: plain, at: now))
        #expect(!custom.needsUpdate(to: custom, at: now))
        #expect(custom.rows == plain.rows)
        #expect(custom.changesAt == plain.changesAt)
    }

    @Test(arguments: FollowLook.Shows.allCases)
    func aCurrentRowShowsWhatWasChosen(_ shows: FollowLook.Shows) {
        #expect(shown(row(), shows) == shows)
        #expect(shown(row(), shows, isStale: true) == shows)
    }

    @Test func aUsedUpWeekIsNeverHidden() {
        #expect(shown(row(week: 100, isBlocked: true), .session) == .both)
        #expect(shown(row(week: 100), .session) == .both)
        #expect(shown(row(week: 100, weekResetsIn: -60), .session) == .session)
    }

    @Test func aUsedUpSessionIsNeverHidden() {
        #expect(shown(row(used: 100), .week) == .both)
        #expect(shown(row(used: 100, resetsIn: -60), .week) == .both)
    }

    @Test func aSessionThatOnlyResetStaysHidden() {
        #expect(shown(row(resetsIn: -60), .week) == .week)
        #expect(shown(row(week: 100, isBlocked: true), .week) == .week)
        #expect(shown(row(age: 1_200), .week) == .week)
    }

    @Test(arguments: FollowLook.Shows.allCases)
    func aProviderWithOneLimitShowsIt(_ shows: FollowLook.Shows) {
        #expect(shown(row(week: nil), shows) == .session)
    }
}
