import Testing
@testable import NisabCore

@Test func usageFixtureLoads() throws {
    let data = try Fixture.data("usage-2026-10-28.json")
    #expect(data.count > 4000)
}
