import Foundation

public enum HelperError: Sendable, Equatable {
    case codexBarMissing, noProviders, timedOut
    case other(String)

    public init(wireText: String) {
        let known: [HelperError] = [.codexBarMissing, .noProviders, .timedOut]
        self = known.first { $0.wireText == wireText } ?? .other(wireText)
    }

    public var wireText: String {
        switch self {
        case .codexBarMissing: "CodexBar is not installed on this Mac"
        case .noProviders: "CodexBar returned no providers"
        case .timedOut: "timedOut"
        case let .other(text): text
        }
    }

    public func text(locale: Locale = DisplayLocale.current) -> String {
        switch self {
        case .codexBarMissing:
            String(localized: LocalizedStringResource(
                "helper.codexBarMissing", defaultValue: "CodexBar is not installed on this Mac", locale: locale, bundle: .core,
                comment: "Sent by the Mac, shown on the iPhone"
            ))
        case .noProviders:
            String(localized: LocalizedStringResource("CodexBar returned no providers", locale: locale, bundle: .core))
        case .timedOut:
            String(localized: LocalizedStringResource("helper.timedOut", defaultValue: "timedOut", locale: locale, bundle: .core, comment: "CodexBar took too long to answer"))
        case let .other(text):
            if locale.language.languageCode == .english {
                text
            } else {
                String(localized: LocalizedStringResource(
                    "helper.unknown", defaultValue: "Something went wrong on your Mac", locale: locale, bundle: .core,
                    comment: "An error from the Mac with no translation; the English text is shown under Details"
                ))
            }
        }
    }

    public func fullText(locale: Locale = DisplayLocale.current) -> String {
        details(locale: locale) ?? text(locale: locale)
    }

    public func details(locale: Locale = DisplayLocale.current) -> String? {
        guard case let .other(text) = self, locale.language.languageCode != .english else { return nil }
        return text
    }
}
