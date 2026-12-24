import Foundation

public struct AlertDay: Sendable, Equatable, Identifiable {
    public let day: Date
    public let events: [AlertEvent]

    public var id: Date { day }

    public init(day: Date, events: [AlertEvent]) {
        self.day = day
        self.events = events
    }
}

public enum AlertHistory {
    public static func days(_ events: [AlertEvent], calendar: Calendar) -> [AlertDay] {
        Dictionary(grouping: events) { calendar.startOfDay(for: $0.firedAt) }
            .map { AlertDay(day: $0.key, events: $0.value.sorted(by: newestFirst)) }
            .sorted { $0.day > $1.day }
    }

    private static func newestFirst(_ lhs: AlertEvent, _ rhs: AlertEvent) -> Bool {
        lhs.firedAt == rhs.firedAt ? lhs.key < rhs.key : lhs.firedAt > rhs.firedAt
    }
}

public enum AlertText {
    public static func leadTime(hours: Int, locale: Locale = DisplayLocale.current) -> String {
        DisplayDuration.text(seconds: hours * 3600, locale: locale)
    }

    public static func quietZoneNote(storedZone: String?, current: TimeZone, locale: Locale = DisplayLocale.current) -> String? {
        guard let storedZone, let zone = TimeZone(identifier: storedZone), zone.identifier != current.identifier else { return nil }
        let name = zone.localizedName(for: .generic, locale: locale) ?? zone.identifier
        return String(localized: LocalizedStringResource(
            "These times are in \(name). Changing them switches to your current time zone.", locale: locale, bundle: .core
        ))
    }
}
