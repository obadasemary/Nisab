import Foundation
import Testing
@testable import NisabCore

private let now = FollowFixture.now

struct FollowPublishedTests {
    private func used(_ state: FollowState?) -> [Double]? {
        state?.rows.map(\.usedPercent)
    }

    private func claude(_ percent: Double) -> ProviderUsage {
        FollowFixture.usage(primary: FollowFixture.window(percent, resetsIn: 3600))
    }

    @Test(arguments: 1...5)
    func rowsFollowTheChosenOrder(count: Int) {
        let names = Array(["cursor", "claude", "codex", "gemini", "antigravity"].prefix(count))
        let state = FollowFixture.state(names.sorted().map { FollowFixture.usage($0) }, choice: names, shows: .readingTime)
        #expect(state?.rows.map(\.provider) == names)
        #expect(state?.oldReadingShows == .readingTime)
        #expect(state?.preparedAt == now)
        #expect(state?.changesAt == now.addingTimeInterval(600))
    }

    @Test func aProviderThatWasNeverReadIsLeftOut() {
        #expect(FollowFixture.state([claude(40)], choice: ["codex", "claude"])?.rows.map(\.provider) == ["claude"])
    }

    @Test func nothingToShowIsNil() {
        #expect(FollowFixture.state([]) == nil)
        #expect(FollowFixture.state([claude(40)], choice: ["codex"]) == nil)
        #expect(FollowFixture.state([FollowFixture.usage(error: "failed")]) == nil)
    }

    @Test func newerReadingReplacesTheRow() {
        let published = FollowFixture.state([claude(40)], age: 300)
        #expect(used(FollowFixture.state([claude(50)], age: 0, published: published)) == [50])
    }

    @Test func olderReadingKeepsTheNewerRow() {
        let published = FollowFixture.state([claude(50)], age: 0)
        #expect(used(FollowFixture.state([claude(40)], age: 300, published: published)) == [50])
    }

    @Test func readingReplacesARowFromTheFuture() {
        let published = FollowFixture.state([claude(90)], age: -7200)
        #expect(used(FollowFixture.state([claude(40)], age: 60, published: published)) == [40])
    }

    @Test func errorAndMissingProviderKeepTheLastRow() {
        let published = FollowFixture.state([claude(40), FollowFixture.usage("codex")], age: 900)
        let next = FollowFixture.state([FollowFixture.usage(error: "failed")], age: 0, choice: ["claude", "codex"], published: published)
        #expect(next?.rows == published?.rows)
        #expect(next?.rows.map { $0.phase(at: now) } == [.old, .old])
    }

    @Test func readingWithoutWindowsKeepsTheLastRow() {
        let published = FollowFixture.state([claude(40)], age: 300)
        #expect(used(FollowFixture.state([FollowFixture.usage(primary: nil, secondary: nil)], age: 0, published: published)) == [40])
    }

    @Test func aProviderThatIsNoLongerChosenGoes() {
        let published = FollowFixture.state([claude(40), FollowFixture.usage("codex")])
        #expect(FollowFixture.state([], choice: ["codex"], published: published)?.rows.map(\.provider) == ["codex"])
    }

    @Test func choosingOneProviderBringsThePaceLineBack() {
        let usage = FollowFixture.usage(pace: FollowFixture.pace(eta: 1800))
        let both = FollowFixture.state([usage, FollowFixture.usage("codex")])
        #expect(FollowFixture.state([usage], published: both)?.rows.first?.runsOutAt == now.addingTimeInterval(1740))
    }

    @Test func choosingAnotherProviderRemovesThePaceLine() {
        let one = FollowFixture.state([FollowFixture.usage(pace: FollowFixture.pace(eta: 1800))])
        #expect(one?.rows.first?.runsOutAt != nil)
        let both = FollowFixture.state([FollowFixture.usage("codex")], choice: ["claude", "codex"], published: one)
        #expect(both?.rows.map(\.runsOutAt) == [nil, nil])
    }

    @Test func aKeptRowLosesARunOutTimeThatHasPassed() {
        let one = FollowFixture.state([FollowFixture.usage(pace: FollowFixture.pace(eta: 1800))])
        let later = FollowFixture.state([], choice: ["claude"], published: one, at: now.addingTimeInterval(1740))
        #expect(later?.rows.map(\.runsOutAt) == [nil])
    }
}

struct FollowSizeTests {
    private struct Attributes: Encodable {
        let isSample: Bool
        let startedAt: Date
    }

    private struct Payload: Encodable {
        let attributes: Attributes
        let state: FollowState
    }

    @Test(arguments: ["a", "/", "\"", "é", "ن", "🙂", "\u{1}"])
    func fiveProvidersFitTheLimit(character: String) throws {
        let date = Date(timeIntervalSinceReferenceDate: 820_000_000.123_456_7)
        let filler = String(repeating: character, count: (FollowChoice.maximumIdentifierBytes - 1) / character.utf8.count)
        let choice = FollowChoice((1...FollowChoice.maximum).map { "\($0)\(filler)" })
        #expect(choice.providers.count == FollowChoice.maximum)
        let rows = choice.providers.map {
            FollowRow(
                provider: $0, usedPercent: 33.333_333_333_333_336, resetsAt: date, isSession: false, observedAt: date,
                weeklyReturnsAt: date, isWeeklyUsedUp: false, runsOutAt: date, windowMinutes: 44_640,
                week: .init(usedPercent: 33.333_333_333_333_336, resetsAt: date, windowMinutes: 10_080)
            )
        }
        let state = FollowState(
            rows: rows, preparedAt: date.addingTimeInterval(-60), oldReadingShows: .readingTime,
            look: FollowLook(shows: .session, compact: .rings, besideOne: .nothing, layout: .columns)
        )
        #expect(state.changesAt != nil)
        let payload = Payload(attributes: .init(isSample: false, startedAt: date), state: state)
        let size = try JSONEncoder().encode(payload).count
        #expect(size < (character == "\u{1}" ? 4096 : 3072))
    }

    @Test func aStateReadsBackUnchanged() throws {
        let state = try #require(FollowFixture.state([FollowFixture.usage(pace: FollowFixture.pace(eta: 1800))], shows: .readingTime))
        #expect(try JSONDecoder().decode(FollowState.self, from: JSONEncoder().encode(state)) == state)
    }
}
