import Foundation
import NisabCore
import Testing
@testable import Nisab

@Suite @MainActor
struct SavedLanguageUpdateTests {
    private static let base = Locale(identifier: "en_EG")

    private static func withSuites(_ body: (UserDefaults, String, UserDefaults) throws -> Void) throws {
        let appName = "SavedLanguageUpdateTests-app-\(UUID().uuidString)"
        let sharedName = "SavedLanguageUpdateTests-shared-\(UUID().uuidString)"
        let app = try #require(UserDefaults(suiteName: appName))
        let shared = try #require(UserDefaults(suiteName: sharedName))
        defer {
            app.removePersistentDomain(forName: appName)
            shared.removePersistentDomain(forName: sharedName)
        }
        try body(app, appName, shared)
    }

    private static func saved(in shared: UserDefaults) -> String? {
        SavedLanguage.locale(in: shared, bundleLanguage: "fr", base: base).language.languageCode?.identifier
    }

    @Test func savesNisabsOwnChoice() throws {
        try Self.withSuites { app, name, shared in
            app.set(["ar-US", "en-US"], forKey: "AppleLanguages")

            SavedLanguageUpdate.run(domainName: name, preferences: app, resolved: "ar", shared: shared)

            #expect(Self.saved(in: shared) == "ar")
        }
    }

    @Test func ignoresTheIPhonesLanguagesAndForgetsARemovedChoice() throws {
        try Self.withSuites { app, name, shared in
            app.set(["ar-US"], forKey: "AppleLanguages")
            SavedLanguageUpdate.run(domainName: name, preferences: app, resolved: "ar", shared: shared)
            app.removeObject(forKey: "AppleLanguages")
            #expect(app.object(forKey: "AppleLanguages") != nil)

            SavedLanguageUpdate.run(domainName: name, preferences: app, resolved: "en", shared: shared)

            #expect(Self.saved(in: shared) == "fr")
        }
    }
}
