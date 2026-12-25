#if os(macOS)
@testable import NisabCore
import Testing

@Suite struct BridgeUpdateSourceTests {
    @Test(arguments: [
        ("com.SamuraiStudios.NisabBridge", BridgeUpdateSource.maintainerFeed, "key", true),
        ("com.example.NisabBridge", BridgeUpdateSource.maintainerFeed, "key", false),
        ("com.example.NisabBridge", "https://example.com/appcast.xml", "key", true),
        ("com.SamuraiStudios.NisabBridge", BridgeUpdateSource.maintainerFeed, "", false),
        ("com.SamuraiStudios.NisabBridge", "", "key", false),
    ])
    func installsOnlyFromItsOwnFeed(id: String, feed: String, key: String, expected: Bool) {
        let info = ["CFBundleIdentifier": id, "SUFeedURL": feed, "SUPublicEDKey": key]
        #expect(BridgeUpdateSource.canInstall(info: info) == expected)
    }

    @Test func missingSettingsTurnInstallingOff() {
        #expect(!BridgeUpdateSource.canInstall(info: [:]))
    }

    @Test func releaseNotesOpenTheHelperRelease() {
        #expect(BridgeUpdateSource.releaseNotes(for: "0.1.14").absoluteString
            == "https://github.com/obadasemary/Nisab/releases/tag/bridge-v0.1.14")
    }
}
#endif
