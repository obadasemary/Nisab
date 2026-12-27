import Foundation
import Testing
@testable import NisabCore

enum TranslatedLanguage {
    static let codes = CoreStrings.bundle.localizations.filter { $0 != "en" && $0 != "Base" }.sorted()

    static func locale(_ code: String) -> Locale {
        DisplayLocale.make(language: code, base: Locale(identifier: code))
    }
}

struct TranslatedSentences {
    let locale: Locale

    struct Line: Sendable {
        let group: String
        let english: String
        let translation: String
    }

    private static let counts = [0, 1, 2, 3, 11, 100]
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let english = Locale(identifier: "en_US")

    var all: [Line] {
        [
            alertTitles, alertTexts, resetHours, countdowns, shortCountdowns, pace, resetCredits, expiries, extraUsage, extraBalance,
            ranges, shareTitles, noModels, providerErrors, helperErrors, staleCost, quietZone,
        ].flatMap { $0 }
    }

    private func lines<Sample>(_ group: String, _ samples: [Sample], _ text: (Sample, Locale) -> String?) -> [Line] {
        samples.compactMap { sample in
            guard let english = text(sample, Self.english), let translation = text(sample, locale) else { return nil }
            return Line(group: group, english: english, translation: translation)
        }
    }

    private var alertTitles: [Line] {
        lines("Alert titles", ["session", "weekly", "total", "Fable only"]) { window, locale in
            AlertMessage(provider: "codex", windowName: window, fact: .resetNewWindow).title(locale: locale)
        }
    }

    private var alertTexts: [Line] {
        lines("Alert texts", AlertWireSample.all.map(\.fact)) { fact, locale in
            AlertMessage(provider: "codex", windowName: "weekly", fact: fact).body(locale: locale)
        }
    }

    private var resetHours: [Line] {
        lines("Alert text with a count of hours", Self.counts) { hours, locale in
            AlertMessage(provider: "codex", windowName: "session", fact: .resetHours(hours)).body(locale: locale)
        }
    }

    private var countdowns: [Line] {
        let minutes = [30, 90, 150, 210, 690, 2_730]
        let hours = [3_600, 7_200, 10_800, 39_600, 4_800]
        let days = [1, 2, 3, 11, 100].map { $0 * 86_400 }
        return lines("Time until a limit resets", minutes + hours + days + [183_600]) { seconds, locale in
            CountdownFormatter.resets(Self.now.addingTimeInterval(Double(seconds)), now: Self.now, locale: locale)
        }
    }

    private var shortCountdowns: [Line] {
        lines(TranslatedTextTests.compactGroup, [30, 330, 10_800, 4_800, 183_600]) { seconds, locale in
            CountdownFormatter.short(Self.now.addingTimeInterval(Double(seconds)), now: Self.now, locale: locale)
        }
    }

    private static let paceSamples: [(delta: Int, eta: Int?)] = [(7, 183_600), (7, 7_200), (7, nil), (-12, nil), (0, nil)]

    private var pace: [Line] {
        lines("Pace line on a provider's card", Self.paceSamples) { sample, locale in
            let pace = Pace(
                deltaPercent: sample.delta, expectedUsedPercent: 40, etaSeconds: sample.eta, willLastToReset: sample.eta == nil, stage: .unknown, summary: ""
            )
            guard let text = PaceTextBuilder.text(for: pace, now: Self.now, locale: locale) else { return nil }
            guard let detail = text.detail else { return text.headline }
            return DisplayText.joined([text.headline, detail], .dot, locale: locale)
        }
    }

    private static func credit(_ credits: ProviderCredits, _ locale: Locale) -> CreditsCardLine? {
        CreditsCard.lines(details: [], credits: credits, now: Self.now, timeZone: .gmt, locale: locale).first
    }

    private static func resets(_ count: Int, days: Double) -> ProviderCredits {
        let expiry = now.addingTimeInterval(days * 86_400)
        return ProviderCredits(resetCredits: ResetCredits(available: count, nextExpiresAt: expiry), balance: nil, extraUsage: nil)
    }

    private static func extra(_ code: String?, limit: Double) -> ProviderCredits {
        ProviderCredits(resetCredits: nil, balance: nil, extraUsage: .init(used: 7.5, limit: limit, balance: 12, currencyCode: code, period: nil))
    }

    private var resetCredits: [Line] {
        lines("Limit reset credits", Self.counts.dropFirst().map { Self.resets($0, days: 1) }) { Self.credit($0, $1)?.value }
    }

    private var expiries: [Line] {
        lines("When the next reset credit expires", [Self.resets(3, days: 2), Self.resets(3, days: 30.0 / 86_400), Self.resets(3, days: 0)]) { Self.credit($0, $1)?.secondary }
    }

    private static let extraSamples = [extra("USD", limit: 20), extra("USD", limit: 0), extra(nil, limit: 20), extra(nil, limit: 0)]

    private var extraUsage: [Line] {
        lines("Extra usage", Self.extraSamples) { Self.credit($0, $1)?.value }
    }

    private var extraBalance: [Line] {
        lines("Balance left for extra usage", [Self.extraSamples[0], Self.extraSamples[2]]) { Self.credit($0, $1)?.secondary }
    }

    private static let shareRanges: [ShareRange] = [.today, .since(dayKey: "2026-11-03")] + Self.counts.map { .days($0) }

    private var ranges: [Line] {
        lines("Period buttons in the Cost tab", CostRange.allCases) { $0.label(locale: $1) }
    }

    private var shareTitles: [Line] {
        lines("Title of the shared image", Self.shareRanges) { $0.previewTitle(locale: $1) }
    }

    private var noModels: [Line] {
        lines("Shared image with no models to list", Self.shareRanges) { $0.emptyModelsText(locale: $1) }
    }

    private var providerErrors: [Line] {
        lines(
            "A provider that could not be read", ["not logged in", "keychain", "timed out", "exit 3"]
        ) { error, locale in
            ProviderErrorText.message(providerTitle: "Claude", rawError: error, locale: locale)
        }
    }

    private var helperErrors: [Line] {
        lines("Problem on the Mac", [HelperError.codexBarMissing, .noProviders, .timedOut, .other("Connection lost")]) {
            $0.text(locale: $1)
        }
    }

    private static let staleSamples: [(hours: Double, providers: [String])] = [(3, []), (30, []), (3, ["Claude", "Codex"])]

    private var staleCost: [Line] {
        lines("Old cost data", Self.staleSamples) { sample, locale in
            CostFreshness.staleMessage(
                capturedAt: [Self.now.addingTimeInterval(-sample.hours * 3600)], providers: sample.providers, now: Self.now, timeZone: .gmt, locale: locale
            )
        }
    }

    private var quietZone: [Line] {
        lines("Note under quiet hours", ["Africa/Cairo"]) { zone, locale in
            AlertText.quietZoneNote(storedZone: zone, current: .gmt, locale: locale)
        }
    }
}

struct TranslatedTextTests {
    static let compactGroup = "The same in a small widget"

    @Test func findsTheLanguagesOfTheCatalog() {
        #expect(Set(TranslatedLanguage.codes).isSuperset(of: ["ar", "es", "fr", "tr", "de", "pt-BR", "ja", "zh-Hans"]))
    }

    @Test(arguments: TranslatedLanguage.codes)
    func sentencesAreCompleteAndFitOnOneLine(_ code: String) {
        let sentences = TranslatedSentences(locale: TranslatedLanguage.locale(code)).all
        #expect(sentences.count > 60)
        for line in sentences {
            #expect(line.translation != line.english || line.group == Self.compactGroup)
            for text in [line.group, line.english, line.translation] {
                #expect(!text.isEmpty && !text.contains("%l") && !text.contains { $0.isNewline || $0 == "\t" })
            }
        }
    }

    @Test(arguments: [
        ("es", 0, "0 días"), ("es", 1, "1 día"), ("es", 2, "2 días"), ("es", 100, "100 días"),
        ("fr", 0, "0 jour"), ("fr", 1, "1 jour"), ("fr", 2, "2 jours"), ("fr", 100, "100 jours"),
        ("tr", 0, "0 gün"), ("tr", 1, "1 gün"), ("tr", 2, "2 gün"), ("tr", 100, "100 gün"),
        ("de", 0, "0 Tage"), ("de", 1, "1 Tag"), ("de", 2, "2 Tage"), ("de", 100, "100 Tage"),
        ("pt-BR", 0, "0 dia"), ("pt-BR", 1, "1 dia"), ("pt-BR", 2, "2 dias"), ("pt-BR", 100, "100 dias"),
        ("ja", 0, "0日間"), ("ja", 1, "1日間"), ("ja", 2, "2日間"), ("ja", 100, "100日間"),
        ("zh-Hans", 0, "0天"), ("zh-Hans", 1, "1天"), ("zh-Hans", 2, "2天"), ("zh-Hans", 100, "100天"),
    ])
    func countsUseTheFormsOfTheLanguage(_ code: String, _ days: Int, _ text: String) {
        #expect(ShareRange.days(days).text(locale: TranslatedLanguage.locale(code)) == text)
    }

    @Test(arguments: [("es", "de días"), ("fr", "de jours"), ("pt-BR", "de dias")])
    func wholeMillionsUseTheirOwnForm(_ code: String, _ ending: String) {
        #expect(ShareRange.days(1_000_000).text(locale: TranslatedLanguage.locale(code)).hasSuffix(ending))
    }

    @Test(arguments: [
        ("es", "es_ES"), ("es", "es_MX"), ("es", "es_US"), ("fr", "fr_FR"), ("fr", "fr_CA"), ("fr", "fr_CH"),
        ("tr", "tr_TR"), ("tr", "tr_CY"), ("tr", "en_US"),
        ("de", "de_DE"), ("de", "de_AT"), ("de", "de_CH"),
        ("pt-BR", "pt_BR"), ("pt-BR", "pt_PT"), ("pt-BR", "pt_US"), ("pt-BR", "en_US"),
        ("ja", "ja_JP"), ("ja", "ja_US"), ("ja", "en_US"),
        ("zh-Hans", "zh_CN"), ("zh-Hans", "zh_Hans_SG"), ("zh-Hans", "zh_Hant_TW"), ("zh-Hans", "zh_Hant_HK"), ("zh-Hans", "en_US"),
    ])
    func creditsFollowTheRegionAndPercentagesTheLanguage(_ language: String, _ identifier: String) {
        let locale = DisplayLocale.make(language: language, base: Locale(identifier: identifier))
        let usage = ProviderCredits.ExtraUsage(used: 1_234.5, limit: 2_000, balance: nil, currencyCode: "USD", period: nil)
        let credits = ProviderCredits(resetCredits: nil, balance: nil, extraUsage: usage)
        let line = CreditsCard.lines(details: [], credits: credits, now: .now, timeZone: .gmt, locale: locale).first
        #expect(line?.value.contains(CostFormatter.currency(1_234.5, locale: locale)) == true)
        #expect(line?.value.contains(CostFormatter.currency(2_000, locale: locale)) == true)
        #expect(DisplayText.percent(42, locale: locale) == (language == "tr" ? "%42" : "42%"))
    }

    @Test func creditCountsFollowTheLanguage() {
        let credits = ProviderCredits(resetCredits: nil, balance: .init(remaining: 1_234.5, creditsAvailable: true), extraUsage: nil)
        let line = CreditsCard.lines(details: [], credits: credits, now: .now, timeZone: .gmt, locale: TranslatedLanguage.locale("de")).first
        #expect(line?.value.contains("1.234,5") == true)
    }

    @Test func turkishPutsThePercentSignFirst() {
        let locale = TranslatedLanguage.locale("tr")
        let alert = AlertMessage(provider: "codex", windowName: "session", fact: .used(percent: 80, resetsIn: .hours(1, minutes: 20)))
        let pace = Pace(deltaPercent: 7, expectedUsedPercent: 40, etaSeconds: nil, willLastToReset: false, stage: .unknown, summary: "")
        #expect(alert.body(locale: locale) == "%80 kullanıldı. Limit 1 sa 20 dk sonra sıfırlanacak")
        #expect(alert.wireBody == "80% used — resets in 1h 20m")
        #expect(PaceTextBuilder.text(for: pace, now: .now, locale: locale)?.headline == "Temponun %7 üzerinde")
        #expect(CostFormatter.share(0.8234, locale: locale) == "%82")
        #expect(DisplayText.percent("62,5", locale: locale) == "%62,5")
    }

    @Test func germanTextsReadAsSentences() {
        let locale = TranslatedLanguage.locale("de")
        let session = AlertMessage(provider: "codex", windowName: "session", fact: .used(percent: 80, resetsIn: .hours(1, minutes: 20)))
        let weekly = AlertMessage(provider: "codex", windowName: "weekly", fact: .aheadOfPace(percent: 7, runsOutIn: .days(2, hours: 3)))
        #expect(session.title(locale: locale) == "Codex: Sitzungslimit")
        #expect(session.body(locale: locale) == "80% genutzt. Reset in 1\u{A0}Std.\u{A0}20\u{A0}Min.")
        #expect(weekly.title(locale: locale) == "Codex: Wochenlimit")
        #expect(weekly.body(locale: locale) == "Nutzung 7% über dem Solltempo. Limit wird in 2\u{A0}Tg.\u{A0}3\u{A0}Std. erreicht.")
        #expect(ShareRange.since(dayKey: "2026-11-03").text(locale: locale) == "Seit 3. Nov.")
    }

    @Test(arguments: ["pt_BR", "pt_PT", "en_PT", "en_US"])
    func brazilianPortugueseTextsReadAsSentences(_ region: String) {
        let locale = DisplayLocale.make(language: "pt-BR", base: Locale(identifier: region))
        let session = AlertMessage(provider: "codex", windowName: "session", fact: .used(percent: 80, resetsIn: .hours(1, minutes: 20)))
        let weekly = AlertMessage(provider: "codex", windowName: "weekly", fact: .aheadOfPace(percent: 7, runsOutIn: .days(2, hours: 3)))
        #expect(session.title(locale: locale) == "Codex: limite de sessão")
        #expect(session.body(locale: locale) == "80% usado. Redefinição em 1\u{A0}h\u{A0}20\u{A0}min")
        #expect(weekly.title(locale: locale) == "Codex: limite semanal")
        #expect(weekly.body(locale: locale) == "Uso 7% acima do ritmo. O limite se esgota em 2\u{A0}d\u{A0}3\u{A0}h")
        #expect(ShareRange.days(0).text(locale: locale) == "0 dia")
        #expect(ShareRange.days(2).text(locale: locale) == "2 dias")
    }

    @Test(arguments: ["ja_JP", "en_JP", "en_US"])
    func japaneseTextsReadAsSentences(_ region: String) {
        let locale = DisplayLocale.make(language: "ja", base: Locale(identifier: region))
        let session = AlertMessage(provider: "codex", windowName: "session", fact: .used(percent: 80, resetsIn: .hours(1, minutes: 20)))
        let weekly = AlertMessage(provider: "codex", windowName: "weekly", fact: .aheadOfPace(percent: 7, runsOutIn: .days(2, hours: 3)))
        #expect(session.title(locale: locale) == "Codex: セッション制限")
        #expect(session.body(locale: locale) == "80%使用済み。1時間20分後にリセットされます。")
        #expect(weekly.title(locale: locale) == "Codex: 週間制限")
        #expect(weekly.body(locale: locale) == "ペースを7%超過しています。あと2日3時間で使い切る見込みです。")
        let reset = AlertMessage(provider: "codex", windowName: "session", fact: .resetHours(5))
        #expect(reset.body(locale: locale) == "リセットされました。新しい期間は5時間です。")
        #expect(ShareRange.since(dayKey: "2026-11-03").text(locale: locale) == "11月3日以降")
    }

    @Test func japanesePutsTheLimitBeforeTheAmount() {
        let usage = ProviderCredits.ExtraUsage(used: 7.5, limit: 20, balance: nil, currencyCode: "USD", period: nil)
        let credits = ProviderCredits(resetCredits: nil, balance: nil, extraUsage: usage)
        let line = CreditsCard.lines(details: [], credits: credits, now: .now, timeZone: .gmt, locale: TranslatedLanguage.locale("ja")).first
        #expect(line?.value == "$20.00のうち$7.50使用済み")
    }

    @Test(arguments: [
        (["pt-BR", "en"], "pt-BR"), (["pt", "en"], "pt-BR"), (["pt-AO", "en"], "pt-BR"),
        (["pt-PT", "en"], "en"), (["pt-PT", "fr", "en"], "fr"), (["pt-PT"], "pt-BR"),
    ])
    func portugueseDevicesGetWhatTheSystemPicks(_ preferences: [String], _ expected: String) {
        let translations = CoreStrings.bundle.localizations.filter { $0 != "Base" }
        #expect(Bundle.preferredLocalizations(from: translations, forPreferences: preferences).first == expected)
    }

    @Test(arguments: ["zh_CN", "zh_Hans_SG", "zh_Hant_TW", "en_TW", "zh_Hant_HK", "en_US"])
    func chineseTextsReadAsSentences(_ region: String) {
        let locale = DisplayLocale.make(language: "zh-Hans", base: Locale(identifier: region))
        let session = AlertMessage(provider: "codex", windowName: "session", fact: .used(percent: 80, resetsIn: .hours(1, minutes: 20)))
        let weekly = AlertMessage(provider: "codex", windowName: "weekly", fact: .aheadOfPace(percent: 7, runsOutIn: .days(2, hours: 3)))
        let reset = AlertMessage(provider: "codex", windowName: "session", fact: .resetHours(5))
        #expect(session.title(locale: locale) == "Codex：会话限额")
        #expect(session.body(locale: locale) == "已使用80%。将在1小时20分钟后重置。")
        #expect(weekly.title(locale: locale) == "Codex：每周限额")
        #expect(weekly.body(locale: locale) == "用量超出预期进度7%。限额将在2天3小时后用完。")
        #expect(reset.body(locale: locale) == "限额已重置。本周期剩余5小时。")
        #expect(ShareRange.since(dayKey: "2026-11-03").text(locale: locale) == "11月3日至今")
    }

    @Test(arguments: [
        (["zh-Hans-CN", "en"], "zh-Hans"), (["zh-Hans-SG", "en"], "zh-Hans"), (["zh-Hans-TW", "en"], "zh-Hans"),
        (["zh", "en"], "zh-Hans"), (["zh-CN", "en"], "zh-Hans"),
        (["zh-Hant-TW", "en"], "en"), (["zh-Hant-HK", "en"], "en"), (["zh-HK", "en"], "en"), (["zh-TW", "en"], "en"),
        (["zh-Hant-TW"], "en"), (["zh-Hant-HK", "ja", "en"], "ja"), (["zh-Hant-TW", "zh-Hans-TW", "en"], "zh-Hans"),
    ])
    func chineseDevicesGetWhatTheSystemPicks(_ preferences: [String], _ expected: String) throws {
        let translations = CoreStrings.bundle.localizations.filter { $0 != "Base" }
        let resolved = Bundle.preferredLocalizations(from: translations, forPreferences: preferences).first
        #expect(resolved == expected)
        try SavedLanguageTests.withDefaults { defaults in
            SavedLanguage.save(choice: preferences[0], resolved: try #require(resolved), translations: translations, in: defaults)
            #expect(defaults.string(forKey: SavedLanguage.key) == expected)
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["NISAB_SENTENCES_DIR"] != nil), arguments: TranslatedLanguage.codes)
    func writesSentencesWhenAsked(_ code: String) throws {
        let folder = try #require(ProcessInfo.processInfo.environment["NISAB_SENTENCES_DIR"])
        let file = URL(filePath: folder).appending(path: "\(code).tsv")
        let sentences = TranslatedSentences(locale: TranslatedLanguage.locale(code)).all
        try sentences.map { "\($0.group)\t\($0.english)\t\($0.translation)\n" }.joined().write(to: file, atomically: true, encoding: .utf8)
    }
}
