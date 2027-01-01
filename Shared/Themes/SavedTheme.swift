import Foundation
import NisabCore

enum SavedTheme {
    static let key = "theme"

    static func load(from defaults: UserDefaults? = UserDefaults(suiteName: WidgetData.appGroup)) -> Theme {
        Theme.saved(defaults?.string(forKey: key))
    }

    static func save(_ theme: Theme, in defaults: UserDefaults) {
        if let name = theme.savedName {
            defaults.set(name, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }
}
