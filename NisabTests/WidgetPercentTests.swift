import Foundation
import NisabCore
import Testing
@testable import Nisab

struct WidgetPercentTests {
    private static let english = Locale(identifier: "en_US")
    private static let others = [
        ("ar", "ar_EG"), ("es", "es_ES"), ("es", "es_MX"), ("fr", "fr_FR"), ("fr", "fr_CA"), ("de", "de_DE"), ("de", "de_CH"),
        ("pt-BR", "pt_BR"), ("pt-BR", "pt_PT"), ("ja", "ja_JP"), ("ja", "en_US"),
        ("zh-Hans", "zh_CN"), ("zh-Hans", "zh_Hant_TW"), ("zh-Hans", "en_US"),
    ].map { language, region in
        DisplayLocale.make(language: language, base: Locale(identifier: region))
    }

    @Test(arguments: [english] + others)
    func isTheNumberAndASign(_ locale: Locale) {
        #expect(WidgetContent.WindowEntry.percentText(32, locale: locale) == "32%")
    }

    @Test(arguments: Array(stride(from: 0.5, through: 99.5, by: 1)) + [62.5])
    func roundsLikeTheSystem(_ used: Double) {
        let system = (used / 100).formatted(.percent.precision(.fractionLength(0)).locale(Self.english))
        for locale in [Self.english] + Self.others {
            #expect(WidgetContent.WindowEntry.percentText(used, locale: locale) == system)
        }
    }

    @Test(arguments: ["tr_TR", "en_US"])
    func turkishPutsTheSignFirst(_ region: String) {
        let locale = DisplayLocale.make(language: "tr", base: Locale(identifier: region))
        #expect(WidgetContent.WindowEntry.percentText(32, locale: locale) == "%32")
    }
}
