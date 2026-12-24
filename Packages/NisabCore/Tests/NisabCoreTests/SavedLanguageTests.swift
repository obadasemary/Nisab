import Foundation
import Testing
import UserNotifications
@testable import NisabCore

struct SavedLanguageTests {
    private static let base = Locale(identifier: "en_EG")

    private static func withDefaults(_ body: (UserDefaults) throws -> Void) throws {
        let name = "SavedLanguageTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        try body(defaults)
    }

    private static func language(in defaults: UserDefaults?, bundleLanguage: String?) -> String? {
        SavedLanguage.locale(in: defaults, bundleLanguage: bundleLanguage, base: base).language.languageCode?.identifier
    }

    @Test func savesAnArabicChoiceAsItsLanguageCode() throws {
        try Self.withDefaults { defaults in
            SavedLanguage.save(choice: "ar-US", resolved: "ar", in: defaults)

            #expect(defaults.string(forKey: SavedLanguage.key) == "ar")
        }
    }

    @Test func dropsTheRegionOfTheResolvedLanguage() throws {
        try Self.withDefaults { defaults in
            SavedLanguage.save(choice: "ar-EG", resolved: "ar-EG", in: defaults)

            #expect(defaults.string(forKey: SavedLanguage.key) == "ar")
        }
    }

    @Test func noChoiceRemovesTheSavedLanguage() throws {
        try Self.withDefaults { defaults in
            SavedLanguage.save(choice: "ar-US", resolved: "ar", in: defaults)
            SavedLanguage.save(choice: nil, resolved: "en", in: defaults)

            #expect(defaults.object(forKey: SavedLanguage.key) == nil)
        }
    }

    @Test(arguments: [("ar", "en"), ("en", "ar")])
    func savedLanguageWinsOverTheExtensions(_ saved: String, _ bundleLanguage: String) throws {
        try Self.withDefaults { defaults in
            SavedLanguage.save(choice: saved, resolved: saved, in: defaults)

            #expect(Self.language(in: defaults, bundleLanguage: bundleLanguage) == saved)
        }
    }

    @Test(arguments: ["en", "ar"])
    func nothingSavedUsesTheExtensionsLanguage(_ bundleLanguage: String) throws {
        try Self.withDefaults { defaults in
            #expect(Self.language(in: defaults, bundleLanguage: bundleLanguage) == bundleLanguage)
        }
        #expect(Self.language(in: nil, bundleLanguage: bundleLanguage) == bundleLanguage)
    }

    @Test func noLanguageAtAllIsEnglish() {
        #expect(Self.language(in: nil, bundleLanguage: nil) == "en")
    }

    @Test func arabicKeepsWesternDigitsAndTheGregorianCalendar() throws {
        try Self.withDefaults { defaults in
            SavedLanguage.save(choice: "ar-US", resolved: "ar", in: defaults)
            let locale = SavedLanguage.locale(in: defaults, bundleLanguage: "en", base: Locale(identifier: "ar_SA"))

            #expect(42.formatted(.number.locale(locale)) == "42")
            #expect(locale.calendar.identifier == .gregorian)
        }
    }

    @Test func savedArabicRewritesAnAlertInAnEnglishExtension() throws {
        try Self.withDefaults { defaults in
            SavedLanguage.save(choice: "ar-US", resolved: "ar", in: defaults)
            let content = UNMutableNotificationContent()
            content.title = "Codex weekly"
            content.body = "7% ahead of pace — runs out in 2d 3h"
            content.userInfo = ["ck": ["qry": ["af": ["provider": "codex"]]]]

            let result = AlertBanner.make(
                from: content, locale: SavedLanguage.locale(in: defaults, bundleLanguage: "en", base: Self.base)
            )

            #expect(result.outcome == .rewritten)
            #expect(result.content.title.contains("الأسبوعي"))
            #expect(result.content.body.contains("استخدامك أسرع من المعدل"))
            #expect(result.content.body.contains("يومين"))
        }
    }
}
