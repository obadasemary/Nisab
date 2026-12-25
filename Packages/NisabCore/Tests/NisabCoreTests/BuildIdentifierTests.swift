import Foundation
import Testing
@testable import NisabCore

struct BuildIdentifierTests {
    @Test func readsTheIDsFromTheInfoPlist() {
        let info = ["NisabAppGroup": "group.com.example.Nisab", "NisabCloudContainer": "iCloud.com.example-1.Nisab"]
        #expect(BuildIdentifier.appGroup.value(in: info) == "group.com.example.Nisab")
        #expect(BuildIdentifier.cloudContainer.value(in: info) == "iCloud.com.example-1.Nisab")
    }

    @Test(arguments: ["", " ", "iCloud.", "iCloud..Nisab", "iCloud.com.example.", "group.com.example.Nisab", "$(NISAB_ICLOUD_CONTAINER)", "iCloud.$(NISAB_ID_PREFIX).Nisab"])
    func refusesAnIncompleteContainer(value: String) {
        #expect(BuildIdentifier.cloudContainer.value(in: ["NisabCloudContainer": value]) == nil)
    }

    @Test func refusesAMissingKey() {
        #expect(BuildIdentifier.cloudContainer.value(in: nil) == nil)
        #expect(BuildIdentifier.appGroup.value(in: ["NisabCloudContainer": "iCloud.com.example.Nisab"]) == nil)
    }

    @Test func stopsWithoutAContainer() async {
        await #expect(processExitsWith: .failure) { _ = CloudRecords.container }
    }

    @Test func stopsWithoutAnAppGroup() async {
        await #expect(processExitsWith: .failure) { _ = SavedLanguage.appGroup }
    }
}
