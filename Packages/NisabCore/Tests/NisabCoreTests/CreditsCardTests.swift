import Foundation
import Testing
@testable import NisabCore

@Suite struct CreditsCardTests {
    private static let utc = TimeZone(identifier: "UTC") ?? .gmt
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    private static func lines(
        details: [DetailSection] = [],
        resetCredits: ResetCredits? = nil,
        balance: ProviderCredits.Balance? = nil,
        extraUsage: ProviderCredits.ExtraUsage? = nil,
        now: Date = CreditsCardTests.now
    ) -> [CreditsCardLine] {
        let credits = ProviderCredits(resetCredits: resetCredits, balance: balance, extraUsage: extraUsage)
        return CreditsCard.lines(details: details, credits: credits, now: now, timeZone: utc)
    }

    private static func line(_ label: String, _ value: String, _ secondary: String? = nil) -> CreditsCardLine {
        CreditsCardLine(label: label, value: value, secondary: secondary)
    }

    @Test func claudeFixtureShowsCloudCreditsOnly() throws {
        let data = try Fixture.data("usage-2026-10-28.json")
        let claude = try CodexBarUsageDecoder.decode(data)[0]
        let credits = try #require(ProviderCreditsDecoder.decode(data)["claude"])
        let result = CreditsCard.lines(details: claude.details, credits: credits, now: Self.now, timeZone: Self.utc)
        #expect(result == [Self.line("Cloud credits", "$250.00 of $250.00 remaining", "Expires Nov 5, 2026")])
    }

    @Test func codexFixtureShowsResetCreditsOnly() throws {
        let data = try Fixture.data("usage-2026-10-28.json")
        let codex = try CodexBarUsageDecoder.decode(data)[1]
        let credits = try #require(ProviderCreditsDecoder.decode(data)["codex"])
        let next = try #require(credits.resetCredits?.nextExpiresAt)
        let now = next.addingTimeInterval(-(23 * 3600 + 54 * 60))
        let result = CreditsCard.lines(details: codex.details, credits: credits, now: now, timeZone: Self.utc)
        #expect(result == [CreditsCardLine(label: "Limit Reset Credits", value: "2 available", secondary: "next expires in 23h 54m", resetCredits: credits.resetCredits)])
    }

    @Test func v084ClaudeResetRowIsNotDuplicated() throws {
        let claude = try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-11-10-v0.84.json"))[0]
        let credits = ProviderCredits(resetCredits: ResetCredits(available: 3), balance: nil, extraUsage: nil)
        let result = CreditsCard.lines(details: claude.details, credits: credits, now: Self.now, timeZone: Self.utc)
        let resets = result.filter { $0.label.lowercased() == CreditsCard.resetCreditsLabel.lowercased() }
        #expect(resets.count == 1)
        #expect(resets.first?.value == "3 available")
        #expect(resets.first?.secondary == "Expires Mar 9 at 10:59\u{202F}AM")
    }

    @Test func balanceShowsWhenAvailable() {
        let available = Self.lines(balance: .init(remaining: 1250, creditsAvailable: true))
        #expect(available == [Self.line("Credits", "1,250 remaining")])
        let positive = Self.lines(balance: .init(remaining: 12.5, creditsAvailable: false))
        #expect(positive == [Self.line("Credits", "12.5 remaining")])
        #expect(Self.lines(balance: .init(remaining: 0, creditsAvailable: false)).isEmpty)
    }

    @Test func extraUsageMoney() {
        let usage = ProviderCredits.ExtraUsage(
            used: 12.34, limit: 50, balance: 7.5, currencyCode: "USD", period: "Extra usage"
        )
        #expect(Self.lines(extraUsage: usage) == [Self.line("Extra usage", "$12.34 of $50.00 used", "$7.50 balance")])
        let unlimited = ProviderCredits.ExtraUsage(
            used: 12.34, limit: 0, balance: 7.5, currencyCode: "USD", period: "Extra usage"
        )
        #expect(Self.lines(extraUsage: unlimited) == [Self.line("Extra usage", "$12.34 used", "$7.50 balance")])
    }

    @Test func extraUsageCredits() {
        let capped = ProviderCredits.ExtraUsage(used: 3, limit: 100, balance: nil, currencyCode: "Credits", period: nil)
        #expect(Self.lines(extraUsage: capped) == [Self.line("Extra usage", "3 of 100 credits used")])
        let balanceOnly = ProviderCredits.ExtraUsage(
            used: 0, limit: 0, balance: 7.5, currencyCode: "Credits", period: nil
        )
        #expect(Self.lines(extraUsage: balanceOnly) == [Self.line("Extra usage", "0 credits used", "7.5 credits balance")])
    }

    @Test func extraUsageLabelUsesPeriodWhenPresent() {
        let usage = ProviderCredits.ExtraUsage(used: 1, limit: 0, balance: nil, currencyCode: nil, period: "Monthly")
        #expect(Self.lines(extraUsage: usage) == [Self.line("Monthly", "1 credits used")])
        let empty = ProviderCredits.ExtraUsage(used: 1, limit: 0, balance: nil, currencyCode: nil, period: "")
        #expect(Self.lines(extraUsage: empty).first?.label == "Extra usage")
    }

    @Test func lowercaseCurrencyCodeIsNotMoney() {
        let usage = ProviderCredits.ExtraUsage(used: 2, limit: 0, balance: nil, currencyCode: "usd", period: nil)
        #expect(Self.lines(extraUsage: usage) == [Self.line("Extra usage", "2 credits used")])
    }

    @Test func isoResetDateIsFormatted() throws {
        let claude = try #require(try CodexBarUsageDecoder.decode(Fixture.data("usage-2026-12-24-v0.88.json")).first)
        let result = CreditsCard.lines(details: claude.details, credits: nil, now: Self.now, timeZone: Self.utc)
        #expect(result.last == Self.line("Claude Duet credit", "$75.00 of $100.00 remaining", "Resets Dec 29, 2026"))
    }

    @Test func nonISOExpiryPassesThrough() {
        let row = DetailRow(label: "Limit Reset Credits", value: "3 available", secondaryValue: "Expires Mar 9 at 10:59 AM")
        let result = Self.lines(details: [DetailSection(rows: [row])])
        #expect(result == [Self.line("Limit Reset Credits", "3 available", "Expires Mar 9 at 10:59 AM")])
    }

    @Test func orderIsDetailsResetsBalanceExtra() {
        let row = DetailRow(label: "Cloud credits", value: "x")
        let result = Self.lines(
            details: [DetailSection(rows: [row])],
            resetCredits: ResetCredits(available: 1),
            balance: .init(remaining: 5, creditsAvailable: true),
            extraUsage: .init(used: 1, limit: 2, balance: nil, currencyCode: "USD", period: nil)
        )
        #expect(result.map(\.label) == ["Cloud credits", "Limit Reset Credits", "Credits", "Extra usage"])
    }

    @Test func nothingGivesEmpty() {
        #expect(CreditsCard.lines(details: [], credits: nil, now: Self.now, timeZone: Self.utc).isEmpty)
    }
}
