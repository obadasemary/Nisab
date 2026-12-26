import Foundation
import Testing
@testable import NisabCore

struct BudgetFormatTests {
    private static let amounts: [(String, String, Double)] = [
        ("$1,234.50", "en_US", 1234.5), ("$1,234.50", "de_DE", 1234.5), ("$1,234.50", "ar_EG", 1234.5),
        ("1,5", "en_US", 1.5), ("1,5", "de_DE", 1.5), ("1.5", "ar_SA", 1.5), ("1234.5", "ar_SA", 1234.5),
        ("1,234", "en_US", 1234), ("1.234", "de_DE", 1234), ("1.234,50", "de_DE", 1234.5), ("$1,234", "de_DE", 1234),
        ("1,234,567", "en_US", 1_234_567), ("٥٠", "ar_EG", 50), ("١٬٢٣٤٫٥", "ar_EG", 1234.5), ("١٫٥", "en_US", 1.5),
        ("1.5", "en_US", 1.5), ("1.5", "de_DE", 1.5), ("1.5", "ar_EG", 1.5), ("١٫٥", "ar_EG", 1.5),
        ("0.5", "en_US", 0.5), ("0.5", "de_DE", 0.5), ("0,5", "de_DE", 0.5), ("0.5", "ar_EG", 0.5), ("٠٫٥", "ar_EG", 0.5),
        (".5", "en_US", 0.5), ("0.500", "de_DE", 0.5), ("0,500", "en_US", 0.5),
        ("1’234.50", "de_CH", 1234.5), ("1'234", "de_CH", 1234), ("1’234’567.50", "de_CH", 1_234_567.5),
        ("1.", "en_US", 1), ("1,", "de_DE", 1), ("1,234.", "en_US", 1234),
    ]

    private func format(_ region: String) -> BudgetFormat {
        BudgetFormat(region: Locale(identifier: region))
    }

    @Test(arguments: amounts)
    func readsBudgets(_ text: String, _ region: String, _ value: Double) throws {
        #expect(try format(region).parse(text) == value)
    }

    @Test(arguments: ["", "$", "$1$", "abc", "1.2.3,4,5", "1.5.", "0.5.", "1,5,", "12,34.5", "0,500,000", "1234,567.5"])
    func rejectsWhatIsNotAnAmount(_ text: String) {
        #expect(throws: (any Error).self) { try format("en_US").parse(text) }
    }

    @Test(arguments: [("1234,567", "en_US"), ("$1234,567", "en_US"), ("1234.567", "de_DE"), ("1٬5", "ar_EG")])
    func rejectsABadlyGroupedThousand(_ text: String, _ region: String) {
        #expect(throws: (any Error).self) { try format(region).parse(text) }
    }

    @Test(arguments: [("en", "en_US", "$1,234.50"), ("en", "de_DE", "$1,234.50"), ("de", "de_DE", "1.234,50\u{A0}$"), ("fr", "en_US", "1\u{202F}234,50\u{A0}$")])
    func showsDollarsInTheLanguageOfTheApp(_ language: String, _ region: String, _ text: String) {
        let locale = DisplayLocale.make(language: language, base: Locale(identifier: region))
        #expect(format(region).shownText(1234.5, locale: locale) == text)
        #expect(format(region).shownText(nil, locale: locale).isEmpty)
    }

    @Test(arguments: ["en", "ar", "es", "fr", "tr", "de", "pt-BR", "ja", "zh-Hans"], ["en_US", "de_DE", "fr_FR", "ar_EG", "de_CH", "de_LI", "de_AT", "fr_CA", "es_MX", "es_ES", "pt_PT"])
    func pastedShownTextReadsBack(_ language: String, _ region: String) throws {
        let locale = DisplayLocale.make(language: language, base: Locale(identifier: region))
        for amount in [0.5, 150, 1234.5, 1_000_000] {
            #expect(try format(region).parse(format(region).shownText(amount, locale: locale)) == amount)
        }
    }

    @Test(arguments: [
        ("en_US", 1234.5, "1234.5"), ("ar_EG", 1234.5, "1234.5"), ("de_DE", 1234.5, "1234,5"),
        ("en_US", 1500, "1500"), ("de_DE", 0.5, "0,5"), ("en_US", 1.239, "1.24"),
    ])
    func editsAPlainNumber(_ region: String, _ amount: Double, _ text: String) {
        #expect(format(region).editText(amount) == text)
        #expect(format(region).editText(nil).isEmpty)
    }

    @Test(arguments: ["en_US", "de_DE", "ar_EG"], [0.5, 1.5, 150, 1234.5, 1_000_000])
    func editTextReadsBack(_ region: String, _ amount: Double) throws {
        #expect(try format(region).parse(format(region).editText(amount)) == amount)
    }

    @Test func readableTextReplacesTheAmount() {
        #expect(format("en_US").amount(typed: "0.5", keeping: 150) == 0.5)
        #expect(format("en_US").amount(typed: "1,50", keeping: nil) == 1.5)
    }

    @Test(arguments: ["", " "])
    func emptyTextClearsTheAmount(_ text: String) {
        #expect(format("en_US").amount(typed: text, keeping: 150) == nil)
    }

    @Test(arguments: [".", "abc", "1.5."])
    func unreadableTextKeepsTheAmount(_ text: String) {
        #expect(format("en_US").amount(typed: text, keeping: 150) == 150)
        #expect(format("en_US").amount(typed: text, keeping: nil) == nil)
    }

    @Test func openingTheFieldDoesNotRoundTheAmount() {
        #expect(format("en_US").amount(typed: "1.24", keeping: 1.239) == 1.239)
    }
}
