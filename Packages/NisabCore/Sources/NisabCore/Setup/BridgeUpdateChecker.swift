#if os(macOS)
import Foundation

public struct BridgeUpdateChecker: Sendable {
    public enum Result: Equatable, Sendable {
        case upToDate
        case available(version: String, pageURL: URL)
        case noRelease
        case failed(detail: String)
    }

    public typealias Fetch = @Sendable (URL) async throws -> (data: Data, statusCode: Int)

    private static let releasesURL = URL(string: "https://api.github.com/repos/obadasemary/Nisab/releases?per_page=100")!
    private static let limit = Int(ReleaseDownloadRules.releaseLimit)
    private static var oversized: String {
        Self.text(LocalizedStringResource("The GitHub response exceeded 2 MB.", bundle: .core))
    }

    private let fetch: Fetch

    public init() {
        fetch = Self.fetchReleases
    }

    public init(fetch: @escaping Fetch) {
        self.fetch = fetch
    }

    public func check(runningVersion: String) async -> Result {
        do {
            let (data, statusCode) = try await fetch(Self.releasesURL)
            if statusCode == 404 { return .noRelease }
            guard (200..<300).contains(statusCode) else {
                let code = String(statusCode)
                return .failed(detail: Self.text(LocalizedStringResource("GitHub returned HTTP \(code).", bundle: .core, comment: "An error code such as 503")))
            }
            guard data.count <= Self.limit else { return .failed(detail: Self.oversized) }
            return try Self.compareReleases(data, runningVersion: runningVersion)
        } catch {
            return .failed(detail: error.localizedDescription)
        }
    }

    private static func compareReleases(_ data: Data, runningVersion: String) throws -> Result {
        let releases = try JSONDecoder().decode([BridgeRelease].self, from: data)
        guard let latest = releases.compactMap(\.candidate).max(by: { $0.version < $1.version }) else { return .noRelease }
        guard let pageURL = URL(string: latest.page), isGitHubPage(pageURL) else {
            return .failed(detail: Self.text(LocalizedStringResource("The release page is not a valid GitHub URL.", bundle: .core)))
        }
        guard let running = BridgeVersion(runningVersion) else {
            return .failed(detail: Self.text(LocalizedStringResource("The installed version could not be read.", bundle: .core)))
        }
        return running < latest.version ? .available(version: latest.version.text, pageURL: pageURL) : .upToDate
    }

    private static func text(_ resource: LocalizedStringResource) -> String {
        var resource = resource
        resource.locale = DisplayLocale.current
        return String(localized: resource)
    }

    private static func isGitHubPage(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host()?.lowercased() == "github.com"
            && (url.port == nil || url.port == 443) && url.user() == nil && url.password() == nil
            && url.path(percentEncoded: false).hasPrefix("/obadasemary/Nisab/releases/")
            && !url.path(percentEncoded: false).split(separator: "/").contains { $0 == "." || $0 == ".." }
    }

    private static func fetchReleases(_ url: URL) async throws -> (data: Data, statusCode: Int) {
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(from: url)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(response.statusCode) else { return (Data(), response.statusCode) }
        guard response.expectedContentLength <= Int64(limit) else { throw TransferError.oversized }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw TransferError.oversized }
            data.append(byte)
        }
        return (data, response.statusCode)
    }

    private enum TransferError: LocalizedError {
        case oversized

        var errorDescription: String? { BridgeUpdateChecker.oversized }
    }
}

private struct BridgeRelease: Decodable {
    let tag: String
    let page: String
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tag = "tag_name"
        case page = "html_url"
        case draft, prerelease, assets
    }

    struct Asset: Decodable {
        let name: String
    }

    var candidate: (version: BridgeVersion, page: String)? {
        let prefix = "bridge-v"
        guard !draft, !prerelease, tag.hasPrefix(prefix),
              assets.contains(where: { $0.name.lowercased().hasSuffix(".dmg") }),
              let version = BridgeVersion(String(tag.dropFirst(prefix.count))) else { return nil }
        return (version, page)
    }
}

private struct BridgeVersion {
    let text: String
    let components: [Int]

    init?(_ text: String) {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { part -> Int? in
            guard part.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(part)
        }
        guard !numbers.isEmpty, numbers.count == parts.count else { return nil }
        self.text = text
        components = Array(numbers.reversed().drop(while: { $0 == 0 }).reversed())
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.components.lexicographicallyPrecedes(rhs.components)
    }
}
#endif
