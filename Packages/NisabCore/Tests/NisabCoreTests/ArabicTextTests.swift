import Foundation
import Testing
@testable import NisabCore

private let arabic = DisplayLocale.make(language: "ar", base: Locale(identifier: "ar_EG"))

private extension String {
    var withoutIsolates: String {
        String(unicodeScalars.filter { !["\u{200F}", "\u{2068}", "\u{2069}"].contains($0) }.map(Character.init))
    }
}

extension String {
    var hasArabic: Bool { unicodeScalars.contains(where: Self.isArabic) }

    var startsWithArabic: Bool { unicodeScalars.first.map(Self.isArabic) == true }

    private static func isArabic(_ scalar: Unicode.Scalar) -> Bool { ("\u{0621}"..."\u{064A}").contains(scalar) }
}

struct ArabicTextTests {
    struct Sample: Sendable, CustomTestStringConvertible {
        let fact: AlertMessage.Fact
        let text: String

        var testDescription: String { text }
    }

    static let wireSamples: [Sample] = [
        .init(fact: .aheadOfPace(percent: 7, runsOutIn: nil), text: "استخدامك أسرع من المعدل بـ 7%"),
        .init(
            fact: .aheadOfPace(percent: 7, runsOutIn: .days(2, hours: 3)),
            text: "استخدامك أسرع من المعدل بـ 7%، وينفد الحد بعد يومين و3 ساعات"
        ),
        .init(fact: .runsOutEarly(by: .days(1, hours: 0)), text: "ينفد الحد قبل يوم من موعد التجدد"),
        .init(fact: .usedUp(resetsIn: .hours(3, minutes: 0)), text: "نفد الحد، ويتجدد بعد 3 ساعات"),
        .init(fact: .used(percent: 80, resetsIn: .hours(1, minutes: 20)), text: "استُخدم 80%، ويتجدد الحد بعد ساعة و20 دقيقة"),
        .init(fact: .used(percent: 80, resetsIn: nil), text: "استُخدم 80%، والحد يتجدد الآن"),
        .init(fact: .resetNewWindow, text: "تجدد الحد، وبدأت فترة جديدة"),
        .init(fact: .resetAvailable(.minutes(45)), text: "تجدد الحد، وهو متاح لمدة 45 دقيقة"),
        .init(fact: .resetHours(1), text: "تجدد الحد، وهو متاح لمدة ساعة"),
        .init(fact: .resetHours(5), text: "تجدد الحد، وهو متاح لمدة 5 ساعات"),
    ]

    @Test(arguments: [
        (AlertDuration.days(1, hours: 0), "يوم"), (.days(2, hours: 0), "يومين"), (.days(3, hours: 0), "3 أيام"),
        (.days(11, hours: 0), "11 يومًا"), (.days(100, hours: 0), "100 يوم"),
        (.hours(1, minutes: 0), "ساعة"), (.hours(2, minutes: 0), "ساعتين"), (.hours(3, minutes: 0), "3 ساعات"), (.hours(11, minutes: 0), "11 ساعة"),
        (.minutes(0), "أقل من دقيقة"), (.minutes(1), "دقيقة"), (.minutes(2), "دقيقتين"), (.minutes(3), "3 دقائق"), (.minutes(11), "11 دقيقة"),
        (.days(2, hours: 3), "يومين و3 ساعات"),
    ])
    func arabicDurations(_ duration: AlertDuration, _ text: String) {
        #expect(DisplayDuration.text(duration, locale: arabic).withoutIsolates == text)
    }

    @Test(arguments: [(AlertDuration.days(2, hours: 3), "2ي 3س"), (.minutes(5), "5د")])
    func arabicShortDurations(_ duration: AlertDuration, _ text: String) {
        #expect(DisplayDuration.short(duration, locale: arabic).withoutIsolates == text)
    }

    @Test(arguments: wireSamples)
    func arabicAlertsForEveryShape(_ sample: Sample) {
        let body = AlertMessage(provider: "codex", windowName: "weekly", fact: sample.fact).body(locale: arabic)
        #expect(body.withoutIsolates == sample.text)
        #expect(body.startsWithArabic)
        #expect(!body.contains("%lld"))
        #expect(!body.contains { $0.isASCII && $0.isLetter })
    }

    @Test(arguments: [
        ("session", "حد جلسة Codex"), ("weekly", "حد Codex الأسبوعي"),
        ("total", "الحد الإجمالي لخدمة Codex"), ("Fable only", "حد Codex: Fable only"),
    ])
    func arabicAlertTitles(_ window: String, _ text: String) {
        let title = AlertMessage(provider: "codex", windowName: window, fact: .resetNewWindow).title(locale: arabic)
        #expect(title.withoutIsolates == text)
        #expect(title.startsWithArabic)
    }

    @Test(arguments: [
        (0, "أقل من ساعة"), (1, "ساعة"), (2, "ساعتين"), (3, "3 ساعات"), (11, "11 ساعة"), (100, "100 ساعة"),
    ])
    func arabicHours(_ hours: Int, _ text: String) {
        let body = AlertMessage(provider: "codex", windowName: "session", fact: .resetHours(hours)).body(locale: arabic)
        #expect(body.withoutIsolates == "تجدد الحد، وهو متاح لمدة \(text)")
    }

    @Test(arguments: ["ar_EG", "ar_SA", "ar_AE"])
    func arabicRegionsAgree(_ identifier: String) throws {
        let locale = DisplayLocale.make(language: "ar", base: Locale(identifier: identifier))
        let date = try Date("2026-10-08T15:05:00Z", strategy: .iso8601)
        let day = DisplayDate.text(date, .monthDayYear, timeZone: .gmt, locale: locale)
        #expect(day == DisplayDate.text(date, .monthDayYear, timeZone: .gmt, locale: arabic))
        #expect(day.contains("أكتوبر"))
        #expect(day.contains("2026"))
        #expect(DisplayDuration.text(.days(11, hours: 0), locale: locale) == "11 يومًا")

        let usage = ProviderCredits.ExtraUsage(used: 1_234.5, limit: 2_000, balance: nil, currencyCode: "USD", period: nil)
        let credits = ProviderCredits(resetCredits: nil, balance: nil, extraUsage: usage)
        let line = try #require(CreditsCard.lines(details: [], credits: credits, now: date, timeZone: .gmt, locale: locale).first)
        #expect(line.label == "استخدام إضافي")
        #expect(line.value.withoutIsolates == "استُخدم $1,234.50 من $2,000.00")
    }

    @Test func wireTextIgnoresArabic() {
        for sample in AlertWireSample.all {
            let message = AlertMessage(provider: "codex", windowName: "weekly", fact: sample.fact)
            #expect(message.body(locale: arabic).hasArabic)
            #expect(message.wireBody == sample.body)
            #expect(!message.wireTitle.hasArabic)
        }
        for error in [HelperError.codexBarMissing, .noProviders, .timedOut, .other("exit 3")] {
            #expect(error.text(locale: arabic).hasArabic)
            #expect(!error.wireText.hasArabic)
        }
    }
}

struct ArabicReminderTests {
    private static let title = "حد جلسة Claude"
    private static let body = "تجدد الحد، وهو متاح لمدة 5 ساعات"
    private let now = Date(timeIntervalSince1970: 1_793_214_000)
    private let resetsAt = Date(timeIntervalSince1970: 1_793_221_200)

    private func snapshot() throws -> UsageSnapshot {
        let json = """
        [{"provider": "claude", "usage": {"primary": {"usedPercent": 85, "resetsAt": "\(resetsAt.ISO8601Format())", "windowMinutes": 300}}}]
        """
        return try UsageSnapshot(generatedAt: now, cliVersion: "0.84.0", macName: "mbp", usageJSON: Data(json.utf8))
    }

    @Test func arabicReminder() throws {
        let english = try #require(SessionResetFallback.reminder(
            for: snapshot().providers[0], observedAt: now, settings: .defaults, now: now, locale: Locale(identifier: "en_US")
        ))
        let fromUsage = try #require(SessionResetFallback.reminder(
            for: snapshot().providers[0], observedAt: now, settings: .defaults, now: now, locale: arabic
        ))
        let fromPush = try #require(SessionResetFallback.reminder(
            provider: "claude", windowMinutes: 300, resetsAt: resetsAt, observedAt: now, primaryLabel: "Session",
            settings: .defaults, now: now, locale: arabic
        ))
        for reminder in [fromUsage, fromPush] {
            #expect(reminder.title.withoutIsolates == Self.title)
            #expect(reminder.body.withoutIsolates == Self.body)
            #expect(reminder.userInfo == english.userInfo)
            #expect(reminder.identifier == english.identifier)
        }
    }

    @Test func reconcileWritesArabicReminders() throws {
        let result = SessionResetFallback.reconcile(
            pending: [], snapshot: try snapshot(), settings: .defaults, now: now, resetAlertKeys: [], locale: arabic
        )
        let added = try #require(result.add.first)
        #expect(added.title.withoutIsolates == Self.title)
        #expect(added.body.withoutIsolates == Self.body)
    }
}

struct ArabicCreditsTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func lines(_ row: DetailRow, _ credits: ProviderCredits? = nil) -> [CreditsCardLine] {
        CreditsCard.lines(details: [DetailSection(rows: [row])], credits: credits, now: now, timeZone: .gmt, locale: arabic)
    }

    @Test(arguments: [
        ("Resets 2026-12-29T12:00:00Z", "يتجدد في 29 ديسمبر، 2026"), ("Expires 2026-12-29T12:00:00Z", "تنتهي الصلاحية في 29 ديسمبر، 2026"),
    ])
    func creditDates(_ raw: String, _ text: String) {
        let line = lines(DetailRow(label: "Claude Duet credit", value: "$75.00 of $100.00 remaining", secondaryValue: raw)).first
        #expect(line?.secondary?.withoutIsolates == text)
    }

    @Test func textFromCodexBarIsIsolated() {
        let line = lines(DetailRow(label: "Claude Duet credit", value: "$75.00 of $100.00 remaining", secondaryValue: "Expires tomorrow")).first
        #expect(line?.label == "\u{2068}Claude Duet credit\u{2069}")
        #expect(line?.value == "\u{2068}$75.00 of $100.00 remaining\u{2069}")
        #expect(line?.secondary == "\u{2068}Expires tomorrow\u{2069}")
    }

    @Test func resetCreditsFromCodexBarAreInArabic() {
        let resets = ResetCredits(available: 3, nextExpiresAt: now.addingTimeInterval(2 * 86_400))
        let row = DetailRow(label: "LIMIT RESET CREDITS", value: "3 available", secondaryValue: "Expires tomorrow, 10:00 AM")
        let found = lines(row, ProviderCredits(resetCredits: resets, balance: nil, extraUsage: nil))
        #expect(found.count == 1)
        #expect(found.first?.label == "أرصدة تجديد الحد")
        #expect(found.first?.value == "3 أرصدة متاحة")
        #expect(found.first?.secondary?.withoutIsolates == "تنتهي صلاحية أقرب رصيد بعد يومين")
        #expect(found.first?.resetCredits == resets)
        #expect(lines(row).first?.label == "أرصدة تجديد الحد")
    }

    @Test func resetCreditInItsLastMinuteIsInArabic() {
        let resets = ResetCredits(available: 1, nextExpiresAt: now.addingTimeInterval(30))
        let found = lines(DetailRow(label: "LIMIT RESET CREDITS", value: "1 available"), ProviderCredits(resetCredits: resets, balance: nil, extraUsage: nil))
        #expect(found.first?.secondary?.withoutIsolates == "تنتهي صلاحية أقرب رصيد خلال أقل من دقيقة")
    }

    @Test func extraUsageFromCodexBarIsInArabic() {
        func label(_ period: String) -> String? {
            let usage = ProviderCredits.ExtraUsage(used: 1, limit: 2, balance: nil, currencyCode: "USD", period: period)
            let credits = ProviderCredits(resetCredits: nil, balance: nil, extraUsage: usage)
            return CreditsCard.lines(details: [], credits: credits, now: now, timeZone: .gmt, locale: arabic).first?.label
        }
        #expect(label("Extra usage") == "استخدام إضافي")
        #expect(label("Monthly") == "\u{2068}Monthly\u{2069}")
    }
}

struct ArabicSentences {
    struct Line: Sendable {
        let group: String
        let english: String
        let arabic: String
    }

    private static let counts = [0, 1, 2, 3, 11, 100]
    private static let now = Date(timeIntervalSince1970: 1_800_000_000)
    private static let english = Locale(identifier: "en_US")

    static let all: [Line] = [
        alertTitles, alertTexts, resetHours, countdowns, shortCountdowns, pace, resetCredits, expiries, extraUsage, extraBalance,
        ranges, shareTitles, noModels, providerErrors, helperErrors, staleCost, quietZone,
    ].flatMap { $0 }

    private static func lines<Sample>(_ group: String, _ samples: [Sample], _ text: (Sample, Locale) -> String?) -> [Line] {
        samples.compactMap { sample in
            guard let english = text(sample, english), let arabic = text(sample, arabic) else { return nil }
            return Line(group: group, english: english, arabic: arabic)
        }
    }

    private static let alertTitles = lines("Alert titles", ["session", "weekly", "total", "Fable only"]) { window, locale in
        AlertMessage(provider: "codex", windowName: window, fact: .resetNewWindow).title(locale: locale)
    }

    private static let alertTexts = lines("Alert texts", AlertWireSample.all.map(\.fact)) { fact, locale in
        AlertMessage(provider: "codex", windowName: "weekly", fact: fact).body(locale: locale)
    }

    private static let resetHours = lines("Alert text with a count of hours", counts) { hours, locale in
        AlertMessage(provider: "codex", windowName: "session", fact: .resetHours(hours)).body(locale: locale)
    }

    private static let countdowns: [Line] = {
        let minutes = [30, 90, 150, 210, 690, 2_730]
        let hours = [3_600, 7_200, 10_800, 39_600, 4_800]
        let days = [1, 2, 3, 11, 100].map { $0 * 86_400 }
        return lines("Time until a limit resets", minutes + hours + days + [183_600]) { seconds, locale in
            CountdownFormatter.resets(now.addingTimeInterval(Double(seconds)), now: now, locale: locale)
        }
    }()

    private static let shortCountdowns = lines("The same in a small widget", [30, 330, 10_800, 4_800, 183_600]) { seconds, locale in
        CountdownFormatter.short(now.addingTimeInterval(Double(seconds)), now: now, locale: locale)
    }

    private static let paceSamples: [(delta: Int, eta: Int?)] = [(7, 183_600), (7, 7_200), (7, nil), (-12, nil), (0, nil)]

    private static let pace = lines("Pace line on a provider's card", paceSamples) { sample, locale in
        let pace = Pace(
            deltaPercent: sample.delta, expectedUsedPercent: 40, etaSeconds: sample.eta, willLastToReset: sample.eta == nil, stage: .unknown, summary: ""
        )
        guard let text = PaceTextBuilder.text(for: pace, now: now, locale: locale) else { return nil }
        guard let detail = text.detail else { return text.headline }
        return DisplayText.joined([text.headline, detail], .dot, locale: locale)
    }

    private static func credit(_ credits: ProviderCredits, _ locale: Locale) -> CreditsCardLine? {
        CreditsCard.lines(details: [], credits: credits, now: now, timeZone: .gmt, locale: locale).first
    }

    private static func resets(_ count: Int, days: Double) -> ProviderCredits {
        let expiry = now.addingTimeInterval(days * 86_400)
        return ProviderCredits(resetCredits: ResetCredits(available: count, nextExpiresAt: expiry), balance: nil, extraUsage: nil)
    }

    private static func extra(_ code: String?, limit: Double) -> ProviderCredits {
        ProviderCredits(resetCredits: nil, balance: nil, extraUsage: .init(used: 7.5, limit: limit, balance: 12, currencyCode: code, period: nil))
    }

    private static let resetCredits = lines("Limit reset credits", counts.dropFirst().map { resets($0, days: 1) }) { credit($0, $1)?.value }

    private static let expiries = lines("When the next reset credit expires", [resets(3, days: 2), resets(3, days: 30.0 / 86_400), resets(3, days: 0)]) { credit($0, $1)?.secondary }

    private static let extraSamples = [extra("USD", limit: 20), extra("USD", limit: 0), extra(nil, limit: 20), extra(nil, limit: 0)]

    private static let extraUsage = lines("Extra usage", extraSamples) { credit($0, $1)?.value }

    private static let extraBalance = lines("Balance left for extra usage", [extraSamples[0], extraSamples[2]]) { credit($0, $1)?.secondary }

    private static let shareRanges: [ShareRange] = [.today, .since(dayKey: "2026-11-03")] + counts.map { .days($0) }

    private static let ranges = lines("Period buttons in the Cost tab", CostRange.allCases) { $0.label(locale: $1) }

    private static let shareTitles = lines("Title of the shared image", shareRanges) { $0.previewTitle(locale: $1) }

    private static let noModels = lines("Shared image with no models to list", shareRanges) { $0.emptyModelsText(locale: $1) }

    private static let providerErrors = lines(
        "A provider that could not be read", ["not logged in", "keychain", "timed out", "exit 3"]
    ) { error, locale in
        ProviderErrorText.message(providerTitle: "Claude", rawError: error, locale: locale)
    }

    private static let helperErrors = lines("Problem on the Mac", [HelperError.codexBarMissing, .noProviders, .timedOut, .other("Connection lost")]) {
        $0.text(locale: $1)
    }

    private static let staleSamples: [(hours: Double, providers: [String])] = [(3, []), (30, []), (3, ["Claude", "Codex"])]

    private static let staleCost = lines("Old cost data", staleSamples) { sample, locale in
        CostFreshness.staleMessage(
            capturedAt: [now.addingTimeInterval(-sample.hours * 3600)], providers: sample.providers, now: now, timeZone: .gmt, locale: locale
        )
    }

    private static let quietZone = lines("Note under quiet hours", ["Africa/Cairo"]) { zone, locale in
        AlertText.quietZoneNote(storedZone: zone, current: .gmt, locale: locale)
    }
}

struct ArabicSentencesTests {
    @Test func sentencesAreCompleteAndFitOnOneLine() {
        #expect(ArabicSentences.all.count > 60)
        for line in ArabicSentences.all {
            #expect(line.arabic.hasArabic, "\(line.english)")
            #expect(!line.english.hasArabic)
            for text in [line.group, line.english, line.arabic] {
                #expect(!text.isEmpty && !text.contains("%l") && !text.contains { $0.isNewline || $0 == "\t" })
            }
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["NISAB_SENTENCES_FILE"] != nil))
    func writesSentencesWhenAsked() throws {
        let path = try #require(ProcessInfo.processInfo.environment["NISAB_SENTENCES_FILE"])
        let text = ArabicSentences.all.map { "\($0.group)\t\($0.english)\t\($0.arabic)\n" }.joined()
        try text.write(toFile: path, atomically: true, encoding: .utf8)
        #expect(FileManager.default.fileExists(atPath: path))
    }
}
