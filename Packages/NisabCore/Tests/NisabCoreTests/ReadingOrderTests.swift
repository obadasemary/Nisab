import Foundation
import Testing
@testable import NisabCore

struct ReadingOrderTests {
    private let now = Date(timeIntervalSince1970: 1_793_000_000)

    @Test func anyReadingIsAcceptedWhenNothingIsSaved() {
        #expect(ReadingOrder.accepts(now.addingTimeInterval(-86_400), over: nil, now: now))
    }

    @Test func newerWins() {
        #expect(ReadingOrder.accepts(now, over: now.addingTimeInterval(-1), now: now))
    }

    @Test func olderAndEqualLose() {
        let saved = now.addingTimeInterval(-60)
        #expect(!ReadingOrder.accepts(saved.addingTimeInterval(-1), over: saved, now: now))
        #expect(!ReadingOrder.accepts(saved, over: saved, now: now))
    }

    @Test func savedFutureReadingLosesToAnyReading() {
        #expect(ReadingOrder.accepts(now.addingTimeInterval(-60), over: now.addingTimeInterval(7200), now: now))
    }

    @Test(arguments: [299.0, 300.0])
    func savedReadingWithinToleranceStays(ahead: TimeInterval) {
        #expect(!ReadingOrder.accepts(now, over: now.addingTimeInterval(ahead), now: now))
    }
}
