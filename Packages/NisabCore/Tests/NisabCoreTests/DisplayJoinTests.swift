import Foundation
import Testing
@testable import NisabCore

struct DisplayJoinTests {
    private static let english = Locale(identifier: "en_US")
    private static let arabic = DisplayLocale.make(language: "ar", base: Locale(identifier: "ar_EG"))
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func englishJoinsAreUnchanged() {
        #expect(DisplayText.joined(["a", "b"], .dot, locale: Self.english) == "a · b")
        #expect(DisplayText.joined(["a", "b"], .comma, locale: Self.english) == "a, b")
        #expect(DisplayText.isolated("Pro (5x)", locale: Self.english) == "Pro (5x)")
    }

    @Test func arabicJoinsIsolateEachPart() {
        #expect(DisplayText.joined(["Codex", "$3"], .dot, locale: Self.arabic) == "\u{200F}\u{2068}Codex\u{2069} · \u{2068}$3\u{2069}")
        #expect(DisplayText.joined(["Codex", "$3"], .comma, locale: Self.arabic) == "\u{200F}\u{2068}Codex\u{2069}، \u{2068}$3\u{2069}")
        #expect(DisplayText.joined(["Codex"], .dot, locale: Self.arabic) == "\u{2068}Codex\u{2069}")
        #expect(DisplayText.isolated("Pro (5x)", locale: Self.arabic) == "\u{2068}Pro (5x)\u{2069}")
    }

    @Test(arguments: ["ja", "zh-Hans"])
    func japaneseAndChineseJoinsUseTheirOwnComma(_ code: String) {
        let locale = TranslatedLanguage.locale(code)
        #expect(DisplayText.joined(["Claude", "Codex"], .comma, locale: locale) == "Claude、Codex")
        #expect(DisplayText.joined(["Claude", "Codex"], .dot, locale: locale) == "Claude · Codex")
    }

    @Test func shortDurationsMatchTodayInEnglish() {
        #expect(DisplayDuration.short(AlertDuration(seconds: 183_600), locale: Self.english) == "2d 3h")
        #expect(DisplayDuration.short(AlertDuration(seconds: 4_800), locale: Self.english) == "1h 20m")
        #expect(CountdownFormatter.short(Self.now.addingTimeInterval(4_800), now: Self.now, locale: Self.english) == "1h 20m")
        #expect(CountdownFormatter.short(Self.now.addingTimeInterval(60), now: Self.now, locale: Self.english) == "now")
    }

    @Test(arguments: [
        (-3_600.0, "the next one has expired"),
        (0.0, "the next one has expired"),
        (0.5, "next expires in less than a minute"),
        (59.9, "next expires in less than a minute"),
        (60.0, "next expires in 1m"),
        (7_200.0, "next expires in 2h"),
    ])
    func expiredResetCreditHasItsOwnSentence(_ offset: Double, _ text: String) {
        let resets = ResetCredits(available: 1, nextExpiresAt: Self.now.addingTimeInterval(offset))
        let credits = ProviderCredits(resetCredits: resets, balance: nil, extraUsage: nil)
        let lines = CreditsCard.lines(details: [], credits: credits, now: Self.now, timeZone: .gmt, locale: Self.english)
        #expect(lines.first?.secondary == text)
    }

    @Test(arguments: [(172_800, "2d"), (7_200, "2h"), (2_700, "45m")])
    func shortDurationsWithOneUnit(_ seconds: Int, _ text: String) {
        #expect(DisplayDuration.short(AlertDuration(seconds: seconds), locale: Self.english) == text)
    }

    @Test func arabicShareImageIsolatesFiguresAndNames() throws {
        let share = try #require(try ShareSnapshot.make(
            snapshot: ShareSnapshotTests.usage(), histories: CostOverviewTests.fixtureHistories(),
            now: ShareSnapshotTests.now, locale: Self.arabic
        ))
        #expect(share.tokensText == "\u{2068}~30.8M\u{2069}")
        #expect(share.spendText == "\u{2068}~\u{200F}307.50\u{A0}$\u{2069}")
        #expect(share.subscriptions.first?.detail == "\u{200F}\u{2068}30.0M\u{2069} · \u{2068}\u{200F}300.00\u{A0}$\u{2069}")
        #expect(share.topModels.first?.providerNames == "\u{2068}Claude\u{2069}")
    }
}
