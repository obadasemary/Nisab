import Foundation
import Testing
@testable import NisabCore

@Suite struct CostFormatterTests {
    private static let now = Date(timeIntervalSince1970: 1_794_859_200)

    @Test func currencyUsesDollarsAndTwoDecimals() {
        #expect(CostFormatter.currency(4116.830297) == "$4,116.83")
        #expect(CostFormatter.currency(0) == "$0.00")
    }

    @Test func tokensAbbreviate() {
        #expect(CostFormatter.tokens(9_591_858_811) == "9.6B")
        #expect(CostFormatter.tokens(499_706_977) == "499.7M")
        #expect(CostFormatter.tokens(12_345) == "12.3K")
        #expect(CostFormatter.tokens(999) == "999")
        #expect(CostFormatter.tokens(999_949) == "999.9K")
        #expect(CostFormatter.tokens(999_950) == "1.0M")
        #expect(CostFormatter.tokens(999_950_000) == "1.0B")
    }

    @Test(arguments: [
        ("en", "en_US", "$1,234.50", "200.9M"), ("en", "de_DE", "$1,234.50", "200.9M"), ("en", "en_GB", "$1,234.50", "200.9M"),
        ("fr", "fr_FR", "1\u{202F}234,50\u{A0}$", "200,9M"), ("de", "de_DE", "1.234,50\u{A0}$", "200,9M"),
        ("de", "en_US", "1.234,50\u{A0}$", "200,9M"), ("es", "es_ES", "1234,50\u{A0}$", "200,9M"), ("es", "es_MX", "$1,234.50", "200.9M"),
        ("tr", "tr_TR", "$1.234,50", "200,9M"), ("fr", "ar_EG", "1\u{202F}234,50\u{A0}$", "200,9M"), ("fr", "fr_EG", "1\u{202F}234,50\u{A0}$", "200,9M"),
        ("fr", "fr_CA", "1\u{A0}234,50\u{A0}$", "200,9M"), ("pt-BR", "pt_PT", "$\u{A0}1.234,50", "200,9M"), ("zh-Hans", "zh_Hant_TW", "$1,234.50", "200.9M"),
        ("pt-BR", "pt_BR", "$\u{A0}1.234,50", "200,9M"),
        ("ja", "ja_JP", "$1,234.50", "200.9M"), ("zh-Hans", "zh_CN", "$1,234.50", "200.9M"),
        ("ar", "ar_EG", "\u{200F}1,234.50\u{A0}$", "200.9M"), ("ar", "ar_SA", "\u{200F}1,234.50\u{A0}$", "200.9M"),
    ])
    func amountsFollowTheLanguageOfTheApp(_ language: String, _ region: String, _ money: String, _ tokens: String) {
        let locale = DisplayLocale.make(language: language, base: Locale(identifier: region))
        #expect(CostFormatter.currency(1234.5, locale: locale) == money)
        #expect(CostFormatter.tokens(200_900_000, locale: locale) == tokens)
        #expect(CostFormatter.tokens(999, locale: locale) == "999")
    }

    @Test(arguments: [("fr", "fr_CA", "CAD"), ("es", "es_MX", "MXN"), ("ar", "ar_EG", "CAD")])
    func localDollarsAreNotTakenForUSDollars(_ language: String, _ region: String, _ code: String) {
        let locale = DisplayLocale.make(language: language, base: Locale(identifier: region))
        #expect(CostFormatter.currency(5, code: code, locale: locale).contains(code))
        #expect(!CostFormatter.currency(5, locale: locale).contains("USD"))
    }

    @Test func otherCurrenciesKeepTheirSymbols() {
        #expect(CostFormatter.currency(5, code: "CAD") == "CA$5.00")
        #expect(CostFormatter.currency(5, code: "EUR", locale: DisplayLocale.make(language: "fr", base: Locale(identifier: "fr_FR"))) == "5,00\u{A0}€")
    }

    @Test func shareRoundsToWholePercent() {
        #expect(CostFormatter.share(0.8234) == "82%")
    }

    @Test func staleBoundary() {
        let captured = Self.now.addingTimeInterval(-7800)
        #expect(!CostFreshness.isStale(capturedAt: captured, now: Self.now))
        #expect(CostFreshness.isStale(capturedAt: captured.addingTimeInterval(-1), now: Self.now))
    }

    @Test func staleMessageForToday() {
        let dates = [
            Date(timeIntervalSince1970: 1_794_841_920),
            Date(timeIntervalSince1970: 1_794_848_400)
        ]
        let message = CostFreshness.staleMessage(capturedAt: dates, now: Self.now, timeZone: .gmt)
        #expect(message == "Cost data from 3:12 PM")
    }

    @Test func staleMessageForEarlierDay() {
        let dates = [Date(timeIntervalSince1970: 1_794_777_120)]
        let message = CostFreshness.staleMessage(capturedAt: dates, now: Self.now, timeZone: .gmt)
        #expect(message == "Cost data from Nov 15, 9:12 PM")
    }

    @Test func noStaleDatesMeansNoMessage() {
        let dates = [Date(timeIntervalSince1970: 1_794_855_600)]
        #expect(CostFreshness.staleMessage(capturedAt: dates, now: Self.now, timeZone: .gmt) == nil)
    }
}
