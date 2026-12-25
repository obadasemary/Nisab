import Foundation
import Testing
@testable import Nisab

@Suite struct PrivacyManifestTests {
    @Test func notificationExtensionDeclaresTheSharedDefaults() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let bundle = try #require(Bundle(url: plugIns.appending(path: "NisabNotificationService.appex")))
        #expect(try declaredReasons(in: bundle) == ["NSPrivacyAccessedAPICategoryUserDefaults": ["1C8F.1"]])
    }

    @Test func coreDeclaresTheSharedDefaults() throws {
        let resources = try #require(Bundle.main.url(forResource: "NisabCore_NisabCore", withExtension: "bundle").flatMap(Bundle.init(url:)))
        #expect(try declaredReasons(in: resources) == ["NSPrivacyAccessedAPICategoryUserDefaults": ["1C8F.1"]])
    }

    private func declaredReasons(in bundle: Bundle) throws -> [String: [String]] {
        let url = try #require(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let manifest = try #require(try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any])
        #expect(manifest["NSPrivacyTracking"] as? Bool == false)
        let declared = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        return Dictionary(uniqueKeysWithValues: declared.compactMap { entry in
            guard let category = entry["NSPrivacyAccessedAPIType"] as? String,
                  let reasons = entry["NSPrivacyAccessedAPITypeReasons"] as? [String] else { return nil }
            return (category, reasons)
        })
    }
}
