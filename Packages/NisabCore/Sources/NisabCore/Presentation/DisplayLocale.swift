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

    public static func numbers(for locale: Locale) -> Locale {
        guard locale.language.languageCode != .english else { return Locale(identifier: "en_US") }
        var components = Locale.Components(locale: locale)
        components.region = nil
        if !isKnown(locale.language) { components.languageComponents.region = nil }
        return Locale(components: components)
    }

    private static let knownIdentifiers = Set(Locale.availableIdentifiers)

    private static func isKnown(_ language: Locale.Language) -> Bool {
        let code = language.languageCode?.identifier
        let region = language.region?.identifier
        return [[code, region], [code, language.script?.identifier, region]].contains {
            knownIdentifiers.contains($0.compactMap(\.self).joined(separator: "_"))
        }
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
