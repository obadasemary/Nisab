import Foundation

extension AlertMessage {
    public func title(locale: Locale = DisplayLocale.current) -> String {
        switch windowName {
        case "session":
            String(localized: LocalizedStringResource(
                "alert.title.session", defaultValue: "\(providerName) session", locale: locale, bundle: .core, comment: "Alert title: provider and its session limit"
            ))
        case "weekly":
            String(localized: LocalizedStringResource(
                "alert.title.weekly", defaultValue: "\(providerName) weekly", locale: locale, bundle: .core, comment: "Alert title: provider and its weekly limit"
            ))
        case "total":
            String(localized: LocalizedStringResource(
                "alert.title.total", defaultValue: "\(providerName) total", locale: locale, bundle: .core, comment: "Alert title: provider and its total limit"
            ))
        default:
            String(localized: LocalizedStringResource(
                "alert.title.other", defaultValue: "\(providerName) \(windowName)", locale: locale, bundle: .core, comment: "Alert title: provider and a limit name from CodexBar"
            ))
        }
    }

    public func body(locale: Locale = DisplayLocale.current) -> String {
        fact.text(locale: locale)
    }
}

private extension AlertMessage.Fact {
    func text(locale: Locale) -> String {
        switch self {
        case let .aheadOfPace(percent, runsOutIn):
            Self.ahead(DisplayText.percent(String(percent), locale: locale), runsOutIn.map { DisplayDuration.text($0, locale: locale) }, locale)
        case let .runsOutEarly(duration):
            Self.runsOutEarly(DisplayDuration.text(duration, locale: locale), locale)
        case let .usedUp(duration):
            Self.usedUp(DisplayDuration.text(duration, locale: locale), locale)
        case let .used(percent, resetsIn):
            Self.used(DisplayText.percent(String(percent), locale: locale), resetsIn.map { DisplayDuration.text($0, locale: locale) }, locale)
        case .resetNewWindow:
            String(localized: LocalizedStringResource(
                "alert.resetNewWindow", defaultValue: "Reset — a new window is available", locale: locale, bundle: .core, comment: "Alert: the limit reset"
            ))
        case let .resetAvailable(duration):
            Self.resetAvailable(DisplayDuration.text(duration, locale: locale), locale)
        case let .resetHours(hours):
            String(localized: LocalizedStringResource(
                "alert.resetHours", defaultValue: "Reset — \(hours) hours available", locale: locale, bundle: .core, comment: "Alert: the limit reset, with the length of the new window"
            ))
        }
    }

    static func ahead(_ percent: String, _ duration: String?, _ locale: Locale) -> String {
        guard let duration else {
            return String(localized: LocalizedStringResource(
                "alert.ahead", defaultValue: "\(percent) ahead of pace", locale: locale, bundle: .core, comment: "Alert: use is faster than the limit allows"
            ))
        }
        return String(localized: LocalizedStringResource(
            "alert.aheadRunsOut", defaultValue: "\(percent) ahead of pace — runs out in \(duration)", locale: locale, bundle: .core,
            comment: "Alert: use is faster than the limit allows"
        ))
    }

    static func used(_ percent: String, _ duration: String?, _ locale: Locale) -> String {
        guard let duration else {
            return String(localized: LocalizedStringResource(
                "alert.usedResetting", defaultValue: "\(percent) used — resetting…", locale: locale, bundle: .core, comment: "Alert: share of the session used, reset due now"
            ))
        }
        return String(localized: LocalizedStringResource(
            "alert.used", defaultValue: "\(percent) used — resets in \(duration)", locale: locale, bundle: .core, comment: "Alert: share of the session used"
        ))
    }

    static func runsOutEarly(_ duration: String, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "alert.runsOutEarly", defaultValue: "Runs out \(duration) before the reset", locale: locale, bundle: .core, comment: "Alert: the limit ends before it resets"
        ))
    }

    static func usedUp(_ duration: String, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "alert.usedUp", defaultValue: "Used up — resets in \(duration)", locale: locale, bundle: .core, comment: "Alert: nothing left until the reset"
        ))
    }

    static func resetAvailable(_ duration: String, _ locale: Locale) -> String {
        String(localized: LocalizedStringResource(
            "alert.resetAvailable", defaultValue: "Reset — \(duration) available", locale: locale, bundle: .core, comment: "Alert: the limit reset, with the time left"
        ))
    }
}
