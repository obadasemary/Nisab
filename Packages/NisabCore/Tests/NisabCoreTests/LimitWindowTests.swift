import Foundation
import Testing
@testable import NisabCore

struct LimitWindowTests {
    private func usage(_ provider: String) throws -> ProviderUsage {
        try #require(try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-12-24-v0.88.json")).first { $0.provider == provider })
    }

    @Test func antigravityListsEachLimitOnce() throws {
        let windows = try usage("antigravity").limitWindows
        #expect(windows.map(\.label) == ["Gemini 5-hour", "Gemini weekly", "Claude 5-hour", "Claude weekly"])
        #expect(windows.map(\.window.usedPercent) == [85.25, 40.5, 0, 0])
    }

    @Test func otherProvidersKeepMainWindowsFirst() throws {
        let claude = try usage("claude")
        #expect(claude.limitWindows.map(\.label) == ["Session", "Weekly", "Fable only"])
        #expect(claude.limitWindows.map(\.pace) == [claude.primaryPace, nil, nil])
        #expect(claude.primaryPace != nil)
    }
}
