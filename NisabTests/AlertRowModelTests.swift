import Foundation
import NisabCore
import Testing
@testable import Nisab

struct AlertRowModelTests {
    private let event = AlertEvent(
        key: "claude.session.session.threshold.80.2026111710",
        firedAt: Date(timeIntervalSince1970: 1_794_000_000),
        provider: "claude",
        kind: .sessionThreshold,
        threshold: 80,
        title: "Claude session",
        body: "80% used — resets in 34m",
        windowResetsAt: nil
    )

    @Test @MainActor func alertDayIsGregorianInArabic() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let phone = Locale(identifier: "ar_SA@calendar=islamic-umalqura")
        let locale = DisplayLocale.make(language: "ar", base: phone)
        let day = Date(timeIntervalSince1970: 1_791_028_800)

        let title = AlertHistorySection.dayTitle(day, timeZone: utc, locale: locale)

        #expect(title.contains("أكتوبر"))
        #expect(!title.contains("هـ"))
    }

    @Test(.comparesWithEnglish) func isNavigableOnlyWhenProviderIsKnown() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))

        let known = AlertRowModel(event, providers: ["claude", "codex"], timeZone: utc)
        let unknown = AlertRowModel(event, providers: ["codex"], timeZone: utc)

        #expect(known.isNavigable)
        #expect(!unknown.isNavigable)
        #expect(known.provider == "claude")
        #expect(known.title == "Claude session")
        #expect(known.body == "80% used — resets in 34m")
    }

    @Test func historyReadsTheAlertAgain() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))

        let row = AlertRowModel(
            alert(title: "Codex weekly", body: "7% ahead of pace — runs out in 2d 3h"),
            providers: [], timeZone: utc, locale: Locale(identifier: "en_US")
        )

        #expect(row.title == "Codex weekly")
        #expect(row.body == "7% ahead of pace — runs out in 2d 3h")
    }

    @Test func historyIsInTheGivenLanguage() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let arabic = DisplayLocale.make(language: "ar", base: Locale(identifier: "ar_EG"))

        let row = AlertRowModel(
            alert(title: "Codex weekly", body: "7% ahead of pace — runs out in 2d 3h"), providers: [], timeZone: utc, locale: arabic
        )

        #expect(row.title.withoutIsolates == "حد Codex الأسبوعي")
        #expect(row.body.withoutIsolates == "استخدامك أسرع من المعدل بـ 7%، وينفد الحد بعد يومين و3 ساعات")
    }

    @Test(.comparesWithEnglish, arguments: [("Codex weekly", "Something new"), ("", ""), ("🎉", "7% ahead of pace")])
    func unknownAlertKeepsItsText(_ title: String, _ body: String) throws {
        let utc = try #require(TimeZone(identifier: "UTC"))

        let row = AlertRowModel(alert(title: title, body: body), providers: [], timeZone: utc)

        #expect(row.title == title)
        #expect(row.body == body)
    }

    private func alert(title: String, body: String) -> AlertEvent {
        AlertEvent(
            key: "codex.weekly", firedAt: event.firedAt, provider: "codex", kind: .sessionThreshold,
            threshold: 80, title: title, body: body, windowResetsAt: nil
        )
    }

    @Test func timeUsesTheGivenZone() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let tokyo = try #require(TimeZone(identifier: "Asia/Tokyo"))

        let inUTC = AlertRowModel(event, providers: [], timeZone: utc).time
        let inTokyo = AlertRowModel(event, providers: [], timeZone: tokyo).time

        var format = Date.FormatStyle.dateTime.hour().minute().locale(DisplayLocale.current)
        format.timeZone = utc
        #expect(inUTC == event.firedAt.formatted(format))
        format.timeZone = tokyo
        #expect(inTokyo == event.firedAt.formatted(format))
        #expect(inUTC != inTokyo)
    }
}
