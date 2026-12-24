import Foundation
import NisabCore

enum SavedLanguageUpdate {
    static func run(
        domainName: String? = Bundle.main.bundleIdentifier,
        preferences: UserDefaults = .standard,
        resolved: String? = Bundle.main.preferredLocalizations.first,
        shared: UserDefaults? = UserDefaults(suiteName: SavedLanguage.appGroup)
    ) {
        guard let domainName, let resolved, let shared else { return }
        let choices = preferences.persistentDomain(forName: domainName)?["AppleLanguages"] as? [String]
        SavedLanguage.save(choice: choices?.first, resolved: resolved, in: shared)
    }
}
