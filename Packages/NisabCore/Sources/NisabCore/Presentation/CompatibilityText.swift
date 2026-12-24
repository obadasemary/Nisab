import Foundation

public enum CompatibilityText {
    private static let updateNoteWindow: TimeInterval = 7 * 86_400

    public static func banner(_ heartbeat: Heartbeat, locale: Locale = DisplayLocale.current) -> String? {
        guard heartbeat.compatibility == .degraded || heartbeat.compatibility == .unreadable else { return nil }
        let version = heartbeat.cliVersion ?? "?"
        let lead = String(localized: LocalizedStringResource("CodexBar \(version): some data isn't readable yet.", locale: locale, bundle: .core, comment: "The version of CodexBar"))
        guard locale.language.languageCode == .english, let issue = heartbeat.compatibilityIssues.first else { return lead }
        return "\(lead) \(issue)"
    }

    public static func versionValue(_ heartbeat: Heartbeat, locale: Locale = DisplayLocale.current) -> String {
        heartbeat.cliVersion ?? unknown(locale)
    }

    public static func updateNote(_ heartbeat: Heartbeat, now: Date, locale: Locale = DisplayLocale.current) -> String? {
        guard let previous = heartbeat.previousCliVersion,
              let updatedAt = heartbeat.cliUpdatedAt,
              now.timeIntervalSince(updatedAt) < updateNoteWindow
        else { return nil }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = DisplayLocale.fixedEnglish(or: locale)
        formatter.unitsStyle = .full
        let relative = formatter.localizedString(for: updatedAt, relativeTo: now)
        return String(localized: LocalizedStringResource("updated from \(previous) · \(relative)", locale: locale, bundle: .core, comment: "CodexBar version, then how long ago"))
    }

    public static func status(_ heartbeat: Heartbeat, locale: Locale = DisplayLocale.current) -> String {
        switch heartbeat.compatibility {
        case .ok: String(localized: LocalizedStringResource("OK", locale: locale, bundle: .core, comment: "Status: this version of CodexBar works"))
        case .degraded, .unreadable: heartbeat.compatibilityIssues.joined(separator: "\n")
        case nil: unknown(locale)
        }
    }

    private static func unknown(_ locale: Locale) -> String {
        String(localized: LocalizedStringResource("Unknown", locale: locale, bundle: .core))
    }
}
