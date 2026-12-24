import Foundation

public enum ProviderErrorText {
    public static func message(providerTitle: String, rawError: String, locale: Locale = DisplayLocale.current) -> String {
        let error = rawError.lowercased()
        if ["session", "log in", "sign in", "not logged in", "cookie"].contains(where: { error.contains($0) }) {
            return String(localized: LocalizedStringResource("Sign in to \(providerTitle) on your Mac", locale: locale, bundle: .core, comment: "A provider, such as Claude"))
        }
        if ["keychain", "full disk access", "permission", "not permitted"].contains(where: { error.contains($0) }) {
            return String(localized: LocalizedStringResource("Allow access for \(providerTitle) on your Mac", locale: locale, bundle: .core, comment: "A provider, such as Claude"))
        }
        if error.contains("timeout") || error.contains("timed out") {
            return String(localized: LocalizedStringResource("\(providerTitle) took too long to answer", locale: locale, bundle: .core, comment: "A provider, such as Claude"))
        }
        return String(localized: LocalizedStringResource("Couldn't read \(providerTitle) on your Mac", locale: locale, bundle: .core, comment: "A provider, such as Claude"))
    }
}
