import Foundation
import NisabCore
import Testing
@testable import Nisab

@MainActor
@Suite struct DemoLanguageTests {
    private let now = Date(timeIntervalSince1970: 1_798_113_600)

    private func calendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    private func shownTexts(_ data: DemoData, locale: Locale) throws -> [String] {
        let codex = try #require(data.snapshot.providers.first)
        let row = try #require(codex.details.first?.rows.first)
        let share = try #require(ShareSnapshot.make(snapshot: data.snapshot, histories: data.costs, now: now, locale: locale))
        let plans = Set(share.subscriptions.map(\.plan))
        #expect(data.heartbeat.macName == data.snapshot.macName)
        #expect(plans == [codex.identity?.loginMethod])
        return [data.snapshot.macName, try #require(plans.first ?? nil), row.label, row.value]
    }

    @Test(arguments: [
        ("en", ["Sample Mac", "Sample plan", "Account", "Sample account"]),
        ("ar", ["جهاز Mac تجريبي", "اشتراك تجريبي", "الحساب", "حساب تجريبي"]),
        ("es", ["Mac de ejemplo", "Plan de ejemplo", "Cuenta", "Cuenta de ejemplo"]),
        ("fr", ["Mac d’exemple", "Abonnement fictif", "Compte", "Compte d’exemple"]),
        ("tr", ["Örnek Mac", "Örnek abonelik", "Hesap", "Örnek hesap"]),
        ("de", ["Beispiel-Mac", "Beispielabo", "Account", "Beispielaccount"]),
        ("pt-BR", ["Mac de exemplo", "Plano de exemplo", "Conta", "Conta de exemplo"]),
        ("ja", ["サンプルMac", "サンプルプラン", "アカウント", "サンプルアカウント"]),
        ("zh-Hans", ["示例Mac", "示例套餐", "账户", "示例账户"])
    ])
    func sampleTextsFollowTheLanguage(_ language: String, _ expected: [String]) throws {
        let locale = DisplayLocale.make(language: language, base: Locale(identifier: "en_US"))
        #expect(try shownTexts(DemoData(now: now, calendar: calendar(), locale: locale), locale: locale) == expected)
    }

    @Test(arguments: LocalizationTests.languages)
    func onlyTheTextsChangeWithTheLanguage(_ language: String) throws {
        let english = Locale(identifier: "en_US")
        let locale = DisplayLocale.make(language: language, base: english)
        let original = DemoData(now: now, calendar: calendar(), locale: english)
        let translated = DemoData(now: now, calendar: calendar(), locale: locale)
        for (text, source) in zip(try shownTexts(translated, locale: locale), try shownTexts(original, locale: english)) where language != "de" || source != "Account" {
            #expect(text != source)
        }
        #expect(translated.snapshot.providers.map(\.provider) == original.snapshot.providers.map(\.provider))
        #expect(translated.snapshot.providers.map(\.primary) == original.snapshot.providers.map(\.primary))
        #expect(translated.snapshot.providers.map(\.secondary) == original.snapshot.providers.map(\.secondary))
        #expect(translated.history == original.history)
        #expect(translated.costs == original.costs)
        #expect(translated.alerts == original.alerts)
    }
}
