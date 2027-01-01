import Foundation
import NisabCore
import Testing

struct LocalizationTests {
    @Test func alertKeysAreFormatStrings() {
        let missing = "<missing>"
        #expect(Bundle.main.localizedString(forKey: AlertSubscription.titleKey, value: missing, table: nil) == "%@")
        #expect(Bundle.main.localizedString(forKey: AlertSubscription.bodyKey, value: missing, table: nil) == "%@")
    }

    @Test func photoPermissionTextIsInTheCatalog() throws {
        let text = try Self.bundle(in: .main, for: "en").localizedString(forKey: "NSPhotoLibraryAddUsageDescription", value: "<missing>", table: "InfoPlist")
        #expect(text == "Nisab saves the usage image you share to your photo library.")
    }

    nonisolated static let languages = Bundle.main.localizations.filter { $0 != "en" && $0 != "Base" }.sorted()

    @Test(arguments: languages)
    func alertKeysExistInEveryLanguage(_ language: String) throws {
        let table = try Self.bundle(in: .main, for: language)
        for key in [AlertSubscription.titleKey, AlertSubscription.bodyKey] {
            #expect(table.localizedString(forKey: key, value: "<missing>", table: nil) == "%@")
        }
    }

    @Test(arguments: languages)
    func sharedTableIsInBothBundles(_ language: String) throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let widgets = try #require(Bundle(url: plugIns.appending(path: "NisabWidgets.appex")))
        for bundle in [Bundle.main, widgets] {
            let text = try Self.bundle(in: bundle, for: language).localizedString(forKey: "No usage", value: "<missing>", table: "Shared")
            #expect(text != "<missing>")
            #expect(text != "No usage")
        }
    }

    @Test func alertExtensionHasEveryLanguage() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let service = try #require(Bundle(url: plugIns.appending(path: "NisabNotificationService.appex")))
        #expect(Set(Self.languages).isSuperset(of: ["ar", "es", "fr", "tr", "de", "pt-BR", "ja", "zh-Hans"]))
        #expect(Set(service.localizations).isSuperset(of: Self.languages + ["en"]))
        for key in ["CFBundleShortVersionString", "CFBundleVersion"] {
            let version = try #require(service.object(forInfoDictionaryKey: key) as? String)
            #expect(version == Bundle.main.object(forInfoDictionaryKey: key) as? String)
        }
        let declaration = try #require(service.object(forInfoDictionaryKey: "NSExtension") as? [String: Any])
        #expect(declaration["NSExtensionPointIdentifier"] as? String == "com.apple.usernotifications.service")
        #expect(declaration["NSExtensionPrincipalClass"] as? String == "NisabNotificationService.NotificationService")
        let coreURL = try #require(service.url(forResource: "NisabCore_NisabCore", withExtension: "bundle"))
        let core = try #require(Bundle(url: coreURL))
        let english = try Self.bundle(in: core, for: "en").localizedString(forKey: "alert.title.weekly", value: "<missing>", table: nil)
        for language in Self.languages {
            let title = try Self.bundle(in: core, for: language).localizedString(forKey: "alert.title.weekly", value: "<missing>", table: nil)
            #expect(title != "<missing>")
            #expect(title != english)
        }
    }

    @Test(arguments: ["es", "fr", "pt-BR"], ["Mac d’exemple", "Mac de ejemplo", "iMac", "MacBook Pro de Marie"])
    func macNameStandsAloneAfterTheUpdateTime(_ language: String, _ mac: String) throws {
        let format = try Self.bundle(in: .main, for: language).localizedString(forKey: "Updated %@ from %@", value: nil, table: nil)
        #expect(String(format: format, "5 min", mac).hasSuffix(" 5 min · \(mac)"))
    }

    private static func bundle(in bundle: Bundle, for language: String) throws -> Bundle {
        let url = try #require(bundle.url(forResource: language, withExtension: "lproj"))
        return try #require(Bundle(url: url))
    }
}
