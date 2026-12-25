import Foundation

public enum SavedLanguage {
    public static let appGroup = BuildIdentifier.appGroup.required()
    static let key = "chosenLanguage"

    public static func save(choice: String?, resolved: String, in defaults: UserDefaults) {
        save(choice: choice, resolved: resolved, translations: CoreStrings.bundle.localizations, in: defaults)
    }

    static func save(choice: String?, resolved: String, translations: [String], in defaults: UserDefaults) {
        guard choice != nil, let language = translation(of: resolved, in: translations) else {
            defaults.removeObject(forKey: key)
            return
        }
        defaults.set(language, forKey: key)
    }

    private static func translation(of resolved: String, in translations: [String]) -> String? {
        if translations.contains(resolved) { return resolved }
        guard let code = Locale.Language(identifier: resolved).languageCode else { return nil }
        let best = Bundle.preferredLocalizations(from: translations, forPreferences: [resolved]).first
        guard let best, Locale.Language(identifier: best).languageCode == code else { return code.identifier }
        return best
    }

    public static func locale(in defaults: UserDefaults?, bundleLanguage: String?, base: Locale = .current) -> Locale {
        DisplayLocale.make(language: defaults?.string(forKey: key) ?? bundleLanguage ?? "en", base: base)
    }
}
