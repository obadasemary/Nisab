import Foundation
import Testing
@testable import NisabCore

struct DisplayTextTests {
    private static let english = Locale(identifier: "en_US")
    private let october3 = Date(timeIntervalSince1970: 1_791_028_800)

    @Test(arguments: [("en", "Oct\u{A0}3"), ("de", "3.\u{A0}Okt."), ("pt-BR", "3\u{A0}de\u{A0}out.")])
    func aDateStaysOnOneLine(_ language: String, _ text: String) {
        let locale = DisplayLocale.make(language: language, base: Self.english)
        #expect(DisplayText.unbroken(DisplayDate.text(october3, .monthDay, timeZone: .gmt, locale: locale)) == text)
    }

    @Test(arguments: [("365 etkin gün", "365\u{A0}etkin gün"), ("使用365天", "使用365天")])
    func aCountStaysWithItsUnit(_ text: String, _ expected: String) {
        #expect(DisplayText.keepingCount(text) == expected)
    }

    @Test func arabicDatesIgnoreAHijriPhone() {
        let phone = Locale(identifier: "ar_SA@calendar=islamic-umalqura")
        let locale = DisplayLocale.make(language: "ar", base: phone)
        let text = october3.formatted(.display(locale: locale, timeZone: .gmt).month(.abbreviated).day().year())
        #expect(text == "3 أكتوبر، 2026")
        #expect(locale.displayCalendar(timeZone: .gmt).component(.year, from: october3) == 2026)
    }

    @Test func englishKeepsThePhonesCalendar() {
        let locale = DisplayLocale.make(language: "en", base: Locale(identifier: "en_SA@calendar=islamic-umalqura"))
        let text = october3.formatted(.display(locale: locale, timeZone: .gmt).month(.abbreviated).day().year())
        #expect(text.contains("1448"))
    }

    @Test(arguments: AlertWireSample.all)
    func englishDisplayMatchesTheWire(_ sample: AlertWireSample) {
        for window in ["session", "weekly", "total", "Fable only"] {
            let message = AlertMessage(provider: "codex", windowName: window, fact: sample.fact)
            #expect(message.title(locale: Self.english) == message.wireTitle)
            #expect(message.body(locale: Self.english) == sample.body)
        }
    }

    @Test(arguments: [(59, "0m"), (3_599, "59m"), (3_600, "1h"), (4_800, "1h 20m"), (86_400, "1d"), (183_600, "2d 3h")])
    func durations(_ seconds: Int, _ text: String) {
        #expect(DisplayDuration.text(AlertDuration(seconds: seconds), locale: Self.english) == text)
    }

    @Test(arguments: [
        (DisplayDate.Style.monthDay, "Oct 8"),
        (.monthDayYear, "Oct 8, 2026"),
        (.time, "3:05 PM"),
        (.monthDayTime, "Oct 8, 3:05 PM"),
    ])
    func fixedEnglishDates(_ style: DisplayDate.Style, _ text: String) throws {
        let date = try Date("2026-10-08T15:05:00Z", strategy: .iso8601)
        #expect(DisplayDate.text(date, style, timeZone: .gmt, locale: Self.english) == text)
        #expect(DisplayDate.text(date, style, timeZone: .gmt, locale: Locale(identifier: "en_GB")) == text)
    }

    @Test(arguments: ["ar_EG", "ar_SA"])
    func arabicDatesUseWesternDigits(_ identifier: String) throws {
        let date = try Date("2026-10-08T15:05:00Z", strategy: .iso8601)
        let locale = DisplayLocale.make(language: "ar", base: Locale(identifier: identifier))
        let text = DisplayDate.text(date, .monthDayYear, timeZone: .gmt, locale: locale)
        #expect(text.contains("2026"))
        #expect(text.contains("8"))
        #expect(!text.contains("Oct"))
    }
}
