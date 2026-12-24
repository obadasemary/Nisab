#if os(macOS)
import Foundation
@testable import NisabCore
import Testing

@Suite struct CodexBarReleaseTests {
    private static let digest = String(repeating: "ab", count: 32)
    private static let zipURL = "https://github.com/steipete/CodexBar/releases/download/v0.87.0/CodexBar-macos-universal-0.87.0.zip"

    @Test func picksUniversalZip() throws {
        let release = try CodexBarRelease.decode(releaseJSON())
        #expect(release.version == "0.87.0")
        #expect(release.downloadURL.absoluteString == Self.zipURL)
        #expect(release.sha256 == Self.digest)
    }

    @Test(arguments: ["null", #""sha256:""#, #""sha256:not-a-digest""#, #""sha512:aabb""#])
    func missingDigestThrows(digest: String) {
        #expect(throws: InstallError.releaseUnreadable) {
            try CodexBarRelease.decode(releaseJSON(digest: digest))
        }
    }

    @Test func missingZipThrows() {
        #expect(throws: InstallError.releaseUnreadable) {
            try CodexBarRelease.decode(releaseJSON(includeZip: false))
        }
    }

    @Test(arguments: [
        "http://github.com/steipete/CodexBar/file.zip",
        "https://github.example/steipete/CodexBar/file.zip",
        "https://github.com/another/CodexBar/file.zip",
        "https://github.com/steipete/CodexBar-other/file.zip",
        "https://github.com/steipete/CodexBar/%2e%2e/other/file.zip",
    ])
    func nonHTTPSOrForeignHostThrows(url: String) {
        #expect(throws: InstallError.releaseUnreadable) {
            try CodexBarRelease.decode(releaseJSON(zipURL: url))
        }
    }

    @Test(arguments: [
        ("https://github.com/download", true),
        ("https://api.github.com/download", true),
        ("https://githubusercontent.com/download", true),
        ("https://release-assets.githubusercontent.com/download", true),
        ("https://a.b.GitHubUserContent.com/download", true),
        ("http://github.com/download", false),
        ("https://www.github.com/download", false),
        ("https://notgithubusercontent.com/download", false),
        ("https://a..githubusercontent.com/download", false),
        ("https://githubusercontent.com.example.org/download", false),
        ("https://github.com@example.org/download", false),
        ("https://user@github.com/download", false),
        ("https://github.com:444/download", false),
    ])
    func redirect(url: String, allowed: Bool) {
        #expect(ReleaseDownloadRules.allowsRedirect(URL(string: url)) == allowed)
    }

    @Test(arguments: [ReleaseDownloadRules.releaseLimit, ReleaseDownloadRules.archiveLimit])
    func downloadLimit(limit: Int64) {
        #expect(ReleaseDownloadRules.acceptsLength(-1, limit: limit))
        #expect(ReleaseDownloadRules.acceptsLength(limit, limit: limit))
        #expect(!ReleaseDownloadRules.acceptsLength(limit + 1, limit: limit))
        #expect(ReleaseDownloadRules.acceptsChunk(1, received: limit - 1, limit: limit))
        #expect(!ReleaseDownloadRules.acceptsChunk(2, received: limit - 1, limit: limit))
        #expect(!ReleaseDownloadRules.acceptsChunk(Int64.max, received: 1, limit: limit))
    }

    private func releaseJSON(
        zipURL: String = Self.zipURL,
        digest: String = "\"sha256:\(Self.digest)\"",
        includeZip: Bool = true
    ) -> Data {
        let universalAsset = """
        , {"name": "CodexBar-macos-universal-0.87.0.zip", "browser_download_url": "\(zipURL)", "digest": \(digest)}
        """
        let json = """
        {"tag_name": "v0.87.0", "assets": [
          {"name": "CodexBar-macos-universal-0.87.0.dSYM.zip", "browser_download_url": "\(Self.zipURL).dSYM.zip", "digest": "sha256:\(Self.digest)"},
          {"name": "CodexBar-macos-universal-0.87.0.zip.sha256", "browser_download_url": "\(Self.zipURL).sha256", "digest": null},
          {"name": "CodexBar-linux-arm64.tar.gz", "browser_download_url": "\(Self.zipURL).tar.gz", "digest": "sha256:\(Self.digest)"},
          {"name": "CodexBar-linux-x86_64.zip", "browser_download_url": "\(Self.zipURL)-linux.zip", "digest": "sha256:\(Self.digest)"}
          \(includeZip ? universalAsset : "")
        ]}
        """
        return Data(json.utf8)
    }
}
#endif
