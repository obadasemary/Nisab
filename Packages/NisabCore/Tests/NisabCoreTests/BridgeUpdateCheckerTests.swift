#if os(macOS)
import Foundation
import NisabCore
import Testing

@Suite struct BridgeUpdateCheckerTests {
    @Test(arguments: [
        BridgeReleaseFixture(tag: "v0.1.6"),
        BridgeReleaseFixture(tag: "bridge-v5", draft: true),
        BridgeReleaseFixture(tag: "bridge-v5", prerelease: true),
        BridgeReleaseFixture(tag: "bridge-v5", asset: "NisabBridge.dmg.sha256"),
        BridgeReleaseFixture(tag: "bridge-v1..5"),
    ])
    func ignoresIneligibleReleases(_ release: BridgeReleaseFixture) async throws {
        let checker = try checker([release])
        #expect(await checker.check(runningVersion: "0.1") == .noRelease)
    }

    @Test func picksHighestNumericVersion() async throws {
        let latest = BridgeReleaseFixture(tag: "bridge-v1.10")
        let checker = try checker([latest, BridgeReleaseFixture(tag: "bridge-v1.9"), BridgeReleaseFixture(tag: "v9.0")])
        let pageURL = try #require(URL(string: latest.page))
        #expect(await checker.check(runningVersion: "1.9") == .available(version: "1.10", pageURL: pageURL))
    }

    @Test(arguments: ["0.1.9", "0.1.13", "0.1.14"])
    func versionOneIsNewerThanEveryBeta(_ installed: String) async throws {
        let latest = BridgeReleaseFixture(tag: "bridge-v1.0.15")
        let checker = try checker([BridgeReleaseFixture(tag: "bridge-v0.1.14"), latest])
        let pageURL = try #require(URL(string: latest.page))
        #expect(await checker.check(runningVersion: installed) == .available(version: "1.0.15", pageURL: pageURL))
    }

    @Test(arguments: ["1.10", "1.10.0.0", "1.10.1", "2"])
    func equalOrNewerInstallationIsUpToDate(_ installed: String) async throws {
        let checker = try checker([BridgeReleaseFixture(tag: "bridge-v1.10.0")])
        #expect(await checker.check(runningVersion: installed) == .upToDate)
    }

    @Test func missingRepositoryHasNoRelease() async {
        let checker = BridgeUpdateChecker { url in
            #expect(url.absoluteString == "https://api.github.com/repos/obadasemary/Nisab/releases?per_page=100")
            return (Data(), 404)
        }
        #expect(await checker.check(runningVersion: "1") == .noRelease)
    }

    @Test(arguments: [Data("{".utf8), Data(repeating: 32, count: 2_000_001)])
    func rejectsUnreadableResponses(_ data: Data) async {
        let checker = BridgeUpdateChecker { _ in (data, 200) }
        guard case .failed = await checker.check(runningVersion: "1") else {
            Issue.record("Expected the response to fail")
            return
        }
    }

    @Test(arguments: [
        "https://example.org/releases/bridge-v2",
        "http://github.com/obadasemary/Nisab/releases/tag/bridge-v2",
        "https://github.com@example.org/releases/bridge-v2",
        "https://github.com/someone-else/not-nisab/releases/tag/bridge-v2",
        "https://github.com/obadasemary/Nisab/releases/../../../attacker/Nisab/releases/tag/bridge-v2",
        "https://github.com/obadasemary/Nisab/releases/%2e%2e/%2e%2e/%2e%2e/attacker/Nisab/releases/tag/bridge-v2",
    ])
    func rejectsInvalidReleasePage(_ page: String) async throws {
        let checker = try checker([BridgeReleaseFixture(tag: "bridge-v2", page: page)])
        #expect(await checker.check(runningVersion: "1") == .failed(detail: "The release page is not a valid GitHub URL."))
    }

    private func checker(_ releases: [BridgeReleaseFixture]) throws -> BridgeUpdateChecker {
        let data = try JSONEncoder().encode(releases)
        return BridgeUpdateChecker { _ in (data, 200) }
    }
}

struct BridgeReleaseFixture: Encodable {
    let tag: String
    let page: String
    let draft: Bool
    let prerelease: Bool
    let assets: [[String: String]]

    enum CodingKeys: String, CodingKey {
        case tag = "tag_name"
        case page = "html_url"
        case draft, prerelease, assets
    }

    init(tag: String, draft: Bool = false, prerelease: Bool = false, asset: String = "NisabBridge.dmg", page: String? = nil) {
        self.tag = tag
        self.page = page ?? "https://github.com/obadasemary/Nisab/releases/tag/\(tag)"
        self.draft = draft
        self.prerelease = prerelease
        assets = [["name": asset]]
    }
}
#endif
