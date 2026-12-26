import Foundation

public extension Locale {
    var isArabic: Bool { language.languageCode == .arabic }
}

public enum DisplayLocale {
    @TaskLocal static var testOverride: Locale?

    public static var current: Locale {
        testOverride ?? make(language: Bundle.main.preferredLocalizations.first ?? "en", base: .current)
    }

    public static func make(language: String, base: Locale) -> Locale {
        let target = Locale.Language.Components(identifier: language)
        let isArabic = target.languageCode == .arabic
        let hasWesternDigits = base.numberingSystem == .init("latn")
        if base.language.matches(target), !isArabic, hasWesternDigits { return base }
        var components = Locale.Components(locale: base)
        components.languageComponents = target
        if target.region == nil {
            components.languageComponents.region = base.region
        } else if let region = base.region {
            components.region = region
        }
        components.numberingSystem = .init("latn")
        if isArabic { components.calendar = .gregorian }
        return Locale(components: components)
    }

    static func fixedEnglish(or locale: Locale) -> Locale {
        locale.language.languageCode == .english ? Locale(identifier: "en_US_POSIX") : locale
    }
}

private extension Locale.Language {
    func matches(_ target: Components) -> Bool {
        languageCode == target.languageCode
            && (target.script == nil || target.script == script)
            && (target.region == nil || target.region == region)
    }
}
