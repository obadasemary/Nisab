#if os(macOS)
import Foundation

public enum BridgeUpdateSource {
    public static let releasePage = URL(string: "https://github.com/obadasemary/Nisab/releases/latest")!
    static let maintainerID = "com.SamuraiStudios.NisabBridge"
    static let maintainerFeed = "https://raw.githubusercontent.com/obadasemary/Nisab/updates/appcast.xml"

    public static func canInstall(info: [String: Any]) -> Bool {
        guard let key = info["SUPublicEDKey"] as? String, !key.isEmpty,
              let feed = info["SUFeedURL"] as? String, !feed.isEmpty else { return false }
        return feed != maintainerFeed || info["CFBundleIdentifier"] as? String == maintainerID
    }

    public static func releaseNotes(for version: String) -> URL {
        URL(string: "https://github.com/obadasemary/Nisab/releases/tag/bridge-v\(version)") ?? releasePage
    }
}
#endif
