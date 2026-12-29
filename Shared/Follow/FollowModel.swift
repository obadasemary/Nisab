import Foundation
import NisabCore

struct FollowRowModel: Equatable, Identifiable {
    enum Mark: Equatable { case none, old, waiting, back }
    enum Time: Equatable {
        case timer(ClosedRange<Date>)
        case days(Int)
    }

    private static let day: TimeInterval = 86_400
    private static let unknownPercent = "–"

    var id: String { provider }
    let provider: String
    let title: String
    let mark: Mark
    let isDimmed: Bool
    let fraction: Double
    let percent: String?
    let number: String?
    let status: String?
    let time: Time?
    let spoken: String

    init(_ row: FollowRow, in state: FollowState, isStale: Bool, isHidden: Bool = false, locale: Locale) {
        let phase = isHidden ? .current : state.phase(of: row, isStale: isStale)
        let used = min(max(row.usedPercent.isFinite ? row.usedPercent : 0, 0), 100)
        let percent = DisplayText.percent(used, locale: locale)
        let name = row.provider.prefix(1).uppercased() + row.provider.dropFirst()
        let time = Self.time(until: row.resetsAt, from: state.preparedAt)
        let reading = FollowText.reading(
            WidgetReadingDate.formatted(row.observedAt, relativeTo: state.shownAt(isStale: isStale), locale: locale), isOld: phase.hasOldReading, locale: locale
        )
        provider = row.provider
        title = name
        isDimmed = phase == .old
        let label: String
        switch phase {
        case .current, .old:
            mark = phase == .old ? .old : .none
            fraction = isHidden ? 0 : used / 100
            self.percent = isHidden ? Self.unknownPercent : percent
            number = isHidden ? Self.unknownPercent : used.formatted(.number.precision(.fractionLength(0)).locale(locale))
            status = nil
            self.time = time
            let usage = isHidden ? DisplayText.joined([name, FollowText.usageHidden(locale)], .comma, locale: locale) : FollowText.used(name, percent, locale)
            label = DisplayText.joined(
                [usage, row.resetsAt.map { FollowText.resets(WidgetReadingDate.formatted($0, relativeTo: state.preparedAt, locale: locale), locale) }]
                    .compactMap(\.self).prefix(isHidden ? 1 : 2) + [reading],
                .comma, locale: locale
            )
        case .runOut:
            mark = .waiting
            fraction = 1
            self.percent = percent
            number = nil
            self.time = time
            if case .timer = time, let resetsAt = row.resetsAt {
                status = FollowText.back(FollowText.clock(resetsAt, locale), locale)
            } else {
                status = nil
            }
            let reset = status ?? row.resetsAt.map { FollowText.resets(WidgetReadingDate.formatted($0, relativeTo: state.preparedAt, locale: locale), locale) }
            label = DisplayText.joined([FollowText.used(name, percent, locale), reset, reading].compactMap(\.self), .comma, locale: locale)
        case .shouldBeBack, .resetPassed, .weeklyUsedUp:
            mark = phase == .shouldBeBack ? .back : phase == .weeklyUsedUp ? .waiting : .none
            fraction = phase == .weeklyUsedUp ? 1 : 0
            self.percent = phase == .resetPassed ? Self.unknownPercent : nil
            number = self.percent
            self.time = nil
            let text = FollowText.status(phase, isSession: row.isSession, locale)
            status = text
            label = DisplayText.joined([name, text, reading], .comma, locale: locale)
        }
        spoken = label
    }

    private init(_ row: FollowRowModel, mark: Mark) {
        provider = row.provider
        title = row.title
        self.mark = mark
        isDimmed = false
        fraction = row.fraction
        percent = row.percent
        number = row.number
        status = row.status
        time = row.time
        spoken = row.spoken
    }

    func shortStatus(locale: Locale) -> String? {
        status.map { $0.prefix(1).uppercased(with: locale) + $0.dropFirst() }
    }

    var unmarked: Self { Self(self, mark: .none) }

    static func days(_ count: Int, locale: Locale) -> String {
        Duration.seconds(Double(count) * day).formatted(.units(allowed: [.days], width: .wide).locale(locale))
    }

    private static func time(until date: Date?, from start: Date) -> Time? {
        guard let date, date > start else { return nil }
        let seconds = date.timeIntervalSince(start)
        return seconds <= day ? .timer(start...date) : .days(Int(seconds / day))
    }
}

struct FollowModel: Equatable {
    let rows: [FollowRowModel]
    let isOld: Bool
    let readingTime: String
    let shortReadingTime: String
    let pace: String?
    let oldReadingClock: String?

    var spoken: String { rows.map(\.spoken).joined(separator: "\n") }

    init(_ state: FollowState, isStale: Bool, isHidden: Bool = false, locale: Locale) {
        rows = state.rows.map { FollowRowModel($0, in: state, isStale: isStale, isHidden: isHidden, locale: locale) }
        let phases = state.rows.map { isHidden ? .current : state.phase(of: $0, isStale: isStale) }
        let isOld = phases.contains { $0.hasOldReading }
        self.isOld = isOld
        let reference = state.shownAt(isStale: isStale)
        let date = state.oldestReadingAt ?? state.preparedAt
        let isToday = locale.displayCalendar().isDate(date, inSameDayAs: reference)
        readingTime = FollowText.reading(WidgetReadingDate.formatted(date, relativeTo: reference, locale: locale), isOld: isOld, locale: locale)
        shortReadingTime = isToday ? FollowText.clock(date, locale) : WidgetReadingDate.day(date, locale: locale)
        let isAlone = state.rows.count == 1
        oldReadingClock = isAlone && phases == [.old] && state.oldReadingShows == .readingTime
            ? shortReadingTime : nil
        pace = isAlone && phases == [.current] && !isHidden
            ? state.rows.first?.runsOutAt.map { Self.pace($0, changesAt: state.changesAt, locale: locale) } : nil
    }

    private static func pace(_ date: Date, changesAt: Date?, locale: Locale) -> String {
        if let changesAt, date < changesAt { return FollowText.runsOutSoon(locale) }
        return FollowText.runsOut(FollowText.clock(date, locale), locale)
    }
}

private extension FollowState {
    func shownAt(isStale: Bool) -> Date {
        isStale ? changesAt ?? preparedAt : preparedAt
    }
}

private extension FollowRow.Phase {
    var hasOldReading: Bool { self == .old || self == .resetPassed }
}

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
