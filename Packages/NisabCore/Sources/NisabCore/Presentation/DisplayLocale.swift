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
        let target = Locale.Language(identifier: language)
        let isArabic = target.languageCode == .arabic
        let hasWesternDigits = base.numberingSystem == .init("latn")
        if target.languageCode == base.language.languageCode, !isArabic, hasWesternDigits { return base }
        var components = Locale.Components(locale: base)
        components.languageComponents = Locale.Language.Components(identifier: language)
        components.languageComponents.region = base.region
        components.numberingSystem = .init("latn")
        if isArabic { components.calendar = .gregorian }
        return Locale(components: components)
    }

    static func fixedEnglish(or locale: Locale) -> Locale {
        locale.language.languageCode == .english ? Locale(identifier: "en_US_POSIX") : locale
    }
}
