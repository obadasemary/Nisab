import Foundation
import Testing
@testable import NisabCore

struct DisplayLocaleTests {
    @Test(arguments: ["en_US", "en_GB", "en_EG"])
    func englishHostKeepsItsLocale(_ identifier: String) {
        let base = Locale(identifier: identifier)
        #expect(DisplayLocale.make(language: "en", base: base) == base)
    }

    @Test(arguments: ["ar_EG", "ar_SA", "ar_AE", "en_EG"])
    func arabicUsesWesternDigitsAndGregorianDates(_ identifier: String) {
        let base = Locale(identifier: identifier)
        let locale = DisplayLocale.make(language: "ar", base: base)
        #expect(locale.language.languageCode == .arabic)
        #expect(locale.region == base.region)
        #expect(locale.calendar.identifier == .gregorian)
        #expect(42.formatted(.number.locale(locale)) == "42")
    }

    @Test func englishOnAnArabicPhoneKeepsTheRegion() {
        let locale = DisplayLocale.make(language: "en", base: Locale(identifier: "ar_EG"))
        #expect(locale.language.languageCode == .english)
        #expect(locale.region == .egypt)
    }

    @Test func keepsTheTwentyFourHourChoice() {
        let locale = DisplayLocale.make(language: "ar", base: Locale(identifier: "en_US@hours=h23"))
        #expect(locale.hourCycle == .zeroToTwentyThree)
    }

    @Test(arguments: ["ar_EG@numbers=arab", "en_EG@numbers=arab"])
    func englishKeepsWesternDigits(_ identifier: String) {
        let base = Locale(identifier: identifier)
        let locale = DisplayLocale.make(language: "en", base: base)
        #expect(locale.region == base.region)
        #expect(DisplayDuration.text(seconds: 183_600, locale: locale) == "2d 3h")
        #expect(CostRange.month.label(locale: locale) == "30 days")
    }

    @Test func englishKeepsTheTwentyFourHourChoiceWithWesternDigits() {
        let locale = DisplayLocale.make(language: "en", base: Locale(identifier: "en_US@hours=h23;numbers=arab"))
        #expect(locale.hourCycle == .zeroToTwentyThree)
        #expect(42.formatted(.number.locale(locale)) == "42")
    }

    @Test func englishKeepsItsCalendar() {
        let base = Locale(identifier: "en_US@calendar=islamic-umalqura;numbers=arab")
        #expect(DisplayLocale.make(language: "en", base: base).calendar.identifier == .islamicUmmAlQura)
    }

    @Test(arguments: ["en_US", "en_PT", "pt_PT", "pt_US", "ar_EG", "pt_BR"])
    func brazilianPortugueseKeepsItsWordsAndTheDevicesRegion(_ identifier: String) {
        let base = Locale(identifier: identifier)
        let locale = DisplayLocale.make(language: "pt-BR", base: base)
        #expect(locale.language.languageCode == .portuguese)
        #expect(locale.language.region == .brazil)
        #expect(locale.region == base.region)
        #expect(42.formatted(.number.locale(locale)) == "42")
    }

    @Test(arguments: [
        ("pt-BR", "pt_BR"), ("pt-BR", "pt_BR@rg=ptzzzz"), ("zh-Hans", "zh_Hans_US"), ("zh-Hant", "zh_TW"), ("es", "es_MX"), ("de", "de_CH"),
        ("ja", "ja_JP@calendar=japanese"),
    ])
    func sameLanguageKeepsTheDevicesLocale(_ language: String, _ identifier: String) {
        let base = Locale(identifier: identifier)
        #expect(DisplayLocale.make(language: language, base: base) == base)
    }

    @Test(arguments: [
        ("es", "en_MX", "es_MX@numbers=latn"), ("fr", "en_CA", "fr_CA@numbers=latn"), ("tr", "en_US", "tr_US@numbers=latn"),
        ("de", "en_US", "de_US@numbers=latn"), ("ja", "en_US", "ja_US@numbers=latn"),
    ])
    func languagesWithoutARegionTakeTheDevicesRegion(_ language: String, _ identifier: String, _ expected: String) {
        #expect(DisplayLocale.make(language: language, base: Locale(identifier: identifier)) == Locale(identifier: expected))
    }
}
