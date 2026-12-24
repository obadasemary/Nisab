import Foundation
import WidgetKit

@MainActor
enum WidgetLanguageReload {
    private static let key = "lastSeenLanguage"

    static func run(
        language: String? = Bundle.main.preferredLocalizations.first,
        defaults: UserDefaults = .standard,
        reload: () -> Void = { WidgetCenter.shared.reloadTimelines(ofKind: WidgetData.kind) }
    ) {
        guard let language, defaults.string(forKey: key) != language else { return }
        defaults.set(language, forKey: key)
        reload()
    }
}
