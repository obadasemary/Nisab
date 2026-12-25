import Foundation

public enum BridgeStatus: Sendable, Equatable {
    case starting, syncing, published, failed, skippedBusy

    private static let longestMenuError = 80

    public func text(locale: Locale = DisplayLocale.current) -> String {
        switch self {
        case .starting: String(localized: LocalizedStringResource("Starting", locale: locale, bundle: .core, comment: "State of the Mac helper"))
        case .syncing: String(localized: LocalizedStringResource("Syncing", locale: locale, bundle: .core, comment: "State of the Mac helper"))
        case .published: String(localized: LocalizedStringResource("Published", locale: locale, bundle: .core, comment: "State of the Mac helper: the last reading is in iCloud"))
        case .failed: String(localized: LocalizedStringResource("Failed", locale: locale, bundle: .core, comment: "State of the Mac helper: the last sync failed"))
        case .skippedBusy:
            String(localized: LocalizedStringResource(
                "Skipped, previous cycle still running", locale: locale, bundle: .core, comment: "State of the Mac helper: a sync is already running"
            ))
        }
    }

    public func menuText(lastError: String?, locale: Locale = DisplayLocale.current) -> String {
        switch self {
        case .published: String(localized: LocalizedStringResource("Up to date", locale: locale, bundle: .core, comment: "Menu bar: the last sync worked"))
        case .syncing: String(localized: LocalizedStringResource("Syncing…", locale: locale, bundle: .core, comment: "Menu bar"))
        case .failed:
            lastError.flatMap { Self.menuError($0, locale: locale) }
                ?? String(localized: LocalizedStringResource("Sync failed", locale: locale, bundle: .core, comment: "Menu bar"))
        case .starting, .skippedBusy: text(locale: locale)
        }
    }

    private static func menuError(_ wireText: String, locale: Locale) -> String? {
        let error = HelperError(wireText: wireText)
        guard error.details(locale: locale) == nil else { return nil }
        let text = error.text(locale: locale)
        return text.count > longestMenuError ? "\(text.prefix(longestMenuError - 1))…" : text
    }
}

public enum LoginItemStatus: Sendable, Equatable {
    case enabled, needsApproval, notRegistered, notFound, offInDebug, unknown

    public func text(locale: Locale = DisplayLocale.current) -> String {
        switch self {
        case .enabled: String(localized: LocalizedStringResource("Enabled", locale: locale, bundle: .core, comment: "Opening the Mac helper at login"))
        case .needsApproval: String(localized: LocalizedStringResource("Disabled in System Settings", locale: locale, bundle: .core, comment: "Opening the Mac helper at login"))
        case .notRegistered: String(localized: LocalizedStringResource("Not registered", locale: locale, bundle: .core, comment: "Opening the Mac helper at login"))
        case .notFound: String(localized: LocalizedStringResource("Not found", locale: locale, bundle: .core, comment: "Opening the Mac helper at login"))
        case .offInDebug: String(localized: LocalizedStringResource("Not registered by Debug builds", locale: locale, bundle: .core, comment: "Opening the Mac helper at login"))
        case .unknown: String(localized: LocalizedStringResource("Unknown", locale: locale, bundle: .core))
        }
    }
}
