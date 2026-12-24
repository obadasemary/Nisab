import Foundation
import Testing
@testable import NisabCore

@Suite struct ProviderCreditsTests {
    private static func date(_ text: String) -> Date? {
        ISO8601DateFormatter().date(from: text)
    }

    @Test func fixtureCodexCarriesAllThree() throws {
        let codex = try #require(ProviderCreditsDecoder.decode(Fixture.data("usage-2026-10-28.json"))["codex"])
        #expect(codex.resetCredits?.available == 2)
        #expect(codex.resetCredits?.nextExpiresAt == Self.date("2026-10-29T18:33:02Z"))
        #expect(codex.balance == ProviderCredits.Balance(remaining: 0, creditsAvailable: false))
        #expect(codex.extraUsage?.currencyCode == "Credits")
        #expect(codex.extraUsage?.used == 0)
        #expect(codex.extraUsage?.limit == 0)
    }

    @Test func fixtureClaudeHasExtraUsageOnly() throws {
        let credits = ProviderCreditsDecoder.decode(try Fixture.data("usage-2026-10-28.json"))
        let claude = try #require(credits["claude"])
        #expect(claude.extraUsage == ProviderCredits.ExtraUsage(
            used: 0, limit: 0, balance: 0, currencyCode: "USD", period: "Extra usage"
        ))
        #expect(claude.balance == nil)
        #expect(claude.resetCredits == nil)
        #expect(credits["cursor"]?.balance == nil)
        #expect(credits["cursor"]?.extraUsage == nil)
        #expect(credits["cursor"]?.resetCredits == nil)
    }

    @Test func v084FixtureDecodes() throws {
        let credits = ProviderCreditsDecoder.decode(try Fixture.data("usage-2026-11-10-v0.84.json"))
        #expect(credits["codex"]?.resetCredits?.available == 2)
    }

    @Test func wrongTypeDropsOnlyThatPart() {
        let json = """
        [{"provider": "codex",
          "credits": {"remaining": "lots"},
          "resetCredits": {"available": 3},
          "usage": {"providerCost": {"used": 1.5, "limit": 10, "currencyCode": "Credits", "period": "Extra usage"}}}]
        """
        let codex = ProviderCreditsDecoder.decode(Data(json.utf8))["codex"]
        #expect(codex?.balance == nil)
        #expect(codex?.resetCredits?.available == 3)
        #expect(codex?.extraUsage?.used == 1.5)
        #expect(codex?.extraUsage?.limit == 10)
    }

    @Test func failedBalanceReadIsNil() {
        let json = #"[{"provider": "codex", "credits": {"remaining": 5, "balanceReadSucceeded": false}}]"#
        #expect(ProviderCreditsDecoder.decode(Data(json.utf8))["codex"]?.balance == nil)
    }

    @Test func balanceDefaultsCreditsAvailableToFalse() {
        let json = #"[{"provider": "codex", "credits": {"remaining": 5}}]"#
        #expect(ProviderCreditsDecoder.decode(Data(json.utf8))["codex"]?.balance
            == ProviderCredits.Balance(remaining: 5, creditsAvailable: false))
    }

    @Test func firstElementPerProviderWins() {
        let json = """
        [{"provider": "codex", "credits": {"remaining": 1}},
         {"provider": "codex", "credits": {"remaining": 2}}]
        """
        #expect(ProviderCreditsDecoder.decode(Data(json.utf8))["codex"]?.balance?.remaining == 1)
    }

    @Test func extraUsageWithoutUsedIsNil() {
        let json = #"[{"provider": "codex", "usage": {"providerCost": {"limit": 10}}}]"#
        #expect(ProviderCreditsDecoder.decode(Data(json.utf8))["codex"]?.extraUsage == nil)
    }

    @Test func garbageInputGivesEmpty() {
        #expect(ProviderCreditsDecoder.decode(Data("nope".utf8)).isEmpty)
        #expect(ProviderCreditsDecoder.decode(Data(#"[1, {}, {"provider": 3}]"#.utf8)).isEmpty)
    }

    @Test func malformedResetCreditsKeepsProvider() throws {
        let json = #"[{"provider": "codex", "resetCredits": {"available": "two"}, "usage": {}}]"#
        let providers = try CodexBarUsageDecoder.decode(Data(json.utf8))
        let codex = try #require(providers.first)
        #expect(codex.error == nil)
        #expect(codex.resetCredits == nil)
    }
}
