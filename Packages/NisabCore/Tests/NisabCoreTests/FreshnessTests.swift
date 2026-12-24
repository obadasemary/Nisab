import Foundation
import Testing
@testable import NisabCore

@Test func freshnessBoundary() {
    let t = Date()
    #expect(!Freshness.isStale(generatedAt: t, now: t.addingTimeInterval(660)))
    #expect(Freshness.isStale(generatedAt: t, now: t.addingTimeInterval(661)))
}
