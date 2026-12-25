import Foundation

public enum SavedLanguage {
    public static let appGroup = BuildIdentifier.appGroup.required()
    static let key = "chosenLanguage"

    public static func save(choice: String?, resolved: String, in defaults: UserDefaults) {
        guard choice != nil, let language = Locale.Language(identifier: resolved).languageCode?.identifier else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(language, forKey: key)
    }

    public static func locale(in defaults: UserDefaults?, bundleLanguage: String?, base: Locale = .current) -> Locale {
        DisplayLocale.make(language: defaults?.string(forKey: key) ?? bundleLanguage ?? "en", base: base)
    }
}
