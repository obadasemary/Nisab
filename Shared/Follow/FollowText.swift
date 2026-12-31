import Foundation
import NisabCore

enum FollowText {
    static func clock(_ date: Date, _ locale: Locale) -> String {
        WidgetReadingDate.formatted(date, relativeTo: date, locale: locale)
    }

    static func reading(_ time: String, isOld: Bool, locale: Locale) -> String {
        if isOld {
            return text(LocalizedStringResource("Old reading from \(time)", table: "Shared", locale: locale, comment: "Live Activity: the time of a reading that is no longer current"))
        }
        return text(LocalizedStringResource("Read at \(time)", table: "Shared", locale: locale, comment: "Live Activity: the time of the reading"))
    }

    static func back(_ time: String, _ locale: Locale) -> String {
        text(LocalizedStringResource("Back at \(time)", table: "Shared", locale: locale, comment: "Live Activity: when a used-up session can be used again"))
    }

    static func backSince(_ time: String, _ locale: Locale) -> String {
        text(LocalizedStringResource(
            "Back since \(time)", table: "Shared", locale: locale, comment: "Live Activity: the time a session was due to reset, 15 minutes or more ago"
        ))
    }

    static func runsOut(_ time: String, _ locale: Locale) -> String {
        text(LocalizedStringResource("Runs out around \(time)", table: "Shared", locale: locale, comment: "Live Activity: the time a session is expected to be used up"))
    }

    static func runsOutSoon(_ locale: Locale) -> String {
        text(LocalizedStringResource(
            "Could run out any minute", table: "Shared", locale: locale, comment: "Live Activity: shown instead of a time that could pass before the next update"
        ))
    }

    static func used(_ name: String, _ percent: String, _ locale: Locale) -> String {
        text(LocalizedStringResource("\(name), \(percent) used", table: "Shared", locale: locale, comment: "Read by VoiceOver: a provider, then a percentage"))
    }

    static func resets(_ time: String, _ locale: Locale) -> String {
        text(LocalizedStringResource("resets \(time)", table: "Shared", locale: locale, comment: "Read by VoiceOver: a time, or a date and a time"))
    }

    static func usageHidden(_ locale: Locale) -> String {
        text(LocalizedStringResource("Usage hidden", table: "Shared", locale: locale))
    }

    static func used(_ limit: String, of percent: String, _ locale: Locale) -> String {
        text(LocalizedStringResource("\(limit) \(percent) used", table: "Shared", locale: locale, comment: "The limit, then a percentage"))
    }

    static func hours(_ count: Int, _ locale: Locale) -> String {
        text(LocalizedStringResource(
            "\(String(count))h", table: "Shared", locale: locale,
            comment: "Live Activity: the length of a limit in hours, such as 5h. Beside a percentage or above a column. Very little room"
        ))
    }

    static func week(_ locale: Locale) -> String {
        text(LocalizedStringResource(
            "Week", table: "Shared", locale: locale, comment: "Live Activity: name of the weekly limit, beside a percentage or above a column. Little room"
        ))
    }

    static func shortWeek(_ locale: Locale) -> String {
        text(LocalizedStringResource(
            "Wk", table: "Shared", locale: locale,
            comment: "Dynamic Island: the weekly limit, before a percentage. Use one letter if the short form has more than two. Very little room"
        ))
    }

    static func month(_ locale: Locale) -> String {
        text(LocalizedStringResource("Month", table: "Shared", locale: locale, comment: "Live Activity: name of a monthly limit, beside a percentage. Little room"))
    }

    static func resetWithoutReading(_ locale: Locale) -> String {
        status(.resetPassed, isSession: false, locale)
    }

    static func status(_ phase: FollowRow.Phase, isSession: Bool, _ locale: Locale) -> String {
        switch phase {
        case .shouldBeBack:
            text(LocalizedStringResource(
                "should be back", table: "Shared", locale: locale,
                comment: "Live Activity: beside the provider's name after the reset, before a new reading confirms it"
            ))
        case .weeklyUsedUp:
            text(LocalizedStringResource("Weekly limit used up", table: "Shared", locale: locale, comment: "Live Activity: the weekly limit blocks the provider"))
        case _ where isSession:
            text(LocalizedStringResource(
                "New session, waiting for a reading", table: "Shared", locale: locale,
                comment: "Live Activity: a session has reset and no new percentage has arrived"
            ))
        default:
            text(LocalizedStringResource(
                "Reset, waiting for a reading", table: "Shared", locale: locale,
                comment: "Live Activity: a monthly limit has reset and no new percentage has arrived"
            ))
        }
    }

    private static func text(_ resource: LocalizedStringResource) -> String {
        String(localized: resource)
    }
}
