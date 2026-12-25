import Foundation
import NisabCore

enum AlertSettingsMirror {
    static let key = "alertSettingsMirror"

    static func write(_ settings: AlertSettings, to defaults: UserDefaults?) {
        guard let defaults, let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: key)
    }

    static func remove(from defaults: UserDefaults?) {
        defaults?.removeObject(forKey: key)
    }

    static func read(from defaults: UserDefaults) -> AlertSettings? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(AlertSettings.self, from: $0) }
    }
}
