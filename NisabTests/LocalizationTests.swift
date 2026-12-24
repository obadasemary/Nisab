import Foundation
import NisabCore
import Testing

struct LocalizationTests {
    @Test func alertKeysAreFormatStrings() {
        let missing = "<missing>"
        #expect(Bundle.main.localizedString(forKey: AlertSubscription.titleKey, value: missing, table: nil) == "%@")
        #expect(Bundle.main.localizedString(forKey: AlertSubscription.bodyKey, value: missing, table: nil) == "%@")
    }

    @Test func photoPermissionTextIsInTheCatalog() {
        let text = Bundle.main.localizedString(forKey: "NSPhotoLibraryAddUsageDescription", value: "<missing>", table: "InfoPlist")
        #expect(text == "Nisab saves the usage image you share to your photo library.")
    }

    @Test func alertKeysExistInArabic() throws {
        let arabic = try Self.arabicBundle(in: .main)
        for key in [AlertSubscription.titleKey, AlertSubscription.bodyKey] {
            #expect(arabic.localizedString(forKey: key, value: "<missing>", table: nil) == "%@")
        }
    }

    @Test func sharedTableIsInBothBundles() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let widgets = try #require(Bundle(url: plugIns.appending(path: "NisabWidgets.appex")))
        for bundle in [Bundle.main, widgets] {
            let text = try Self.arabicBundle(in: bundle).localizedString(forKey: "No usage", value: "<missing>", table: "Shared")
            #expect(text != "<missing>")
            #expect(text != "No usage")
            #expect(!text.contains { $0.isASCII && $0.isLetter })
        }
    }

    @Test func extensionIsReadyForArabic() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let service = try #require(Bundle(url: plugIns.appending(path: "NisabNotificationService.appex")))
        #expect(Set(service.localizations).isSuperset(of: ["en", "ar"]))
        for key in ["CFBundleShortVersionString", "CFBundleVersion"] {
            let version = try #require(service.object(forInfoDictionaryKey: key) as? String)
            #expect(version == Bundle.main.object(forInfoDictionaryKey: key) as? String)
        }
        let declaration = try #require(service.object(forInfoDictionaryKey: "NSExtension") as? [String: Any])
        #expect(declaration["NSExtensionPointIdentifier"] as? String == "com.apple.usernotifications.service")
        #expect(declaration["NSExtensionPrincipalClass"] as? String == "NisabNotificationService.NotificationService")
        let coreURL = try #require(service.url(forResource: "NisabCore_NisabCore", withExtension: "bundle"))
        let core = try #require(Bundle(url: coreURL))
        let title = try Self.arabicBundle(in: core).localizedString(forKey: "alert.title.weekly", value: "<missing>", table: nil)
        #expect(title != "<missing>")
        #expect(title.contains { $0.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) } })
    }

    private static func arabicBundle(in bundle: Bundle) throws -> Bundle {
        let url = try #require(bundle.url(forResource: "ar", withExtension: "lproj"))
        return try #require(Bundle(url: url))
    }
}
