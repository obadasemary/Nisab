import Foundation

struct WidgetLink: Equatable {
    let provider: String?
    let isSample: Bool

    init?(url: URL) {
        guard url.scheme?.lowercased() == "nisab" else { return nil }
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let host = components?.host?.lowercased()
        isSample = host == "sample"
        guard let components, host == "provider" || host == "sample",
              components.user == nil, components.password == nil, components.port == nil,
              components.percentEncodedQuery == nil, components.percentEncodedFragment == nil,
              components.percentEncodedPath.hasPrefix("/"),
              let identifier = components.percentEncodedPath.dropFirst().removingPercentEncoding,
              Self.isProviderIdentifier(identifier) else {
            provider = nil
            return
        }
        provider = identifier
    }

    static func url(provider: String? = nil, isSample: Bool = false) -> URL? {
        let host = isSample ? "sample" : "provider"
        guard let provider, isProviderIdentifier(provider) else { return URL(string: "nisab://\(host)") }
        return URL(string: "nisab://\(host)/\(provider)")
    }

    private static func isProviderIdentifier(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.allSatisfy { byte in
            switch byte {
            case 45, 48...57, 65...90, 95, 97...122: true
            default: false
            }
        }
    }
}
