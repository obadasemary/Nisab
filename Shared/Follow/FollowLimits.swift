import Foundation
import NisabCore

enum FollowLimitName: Hashable {
    case hours(Int), week, month, session

    private static let day = 1_440

    init?(minutes: Int?, hasWeek: Bool) {
        switch minutes {
        case let minutes? where (60...Self.day).contains(minutes) && minutes.isMultiple(of: 60): self = .hours(minutes / 60)
        case let minutes? where (6 * Self.day...8 * Self.day).contains(minutes): self = .week
        case let minutes? where (28 * Self.day...31 * Self.day).contains(minutes): self = .month
        default:
            guard hasWeek else { return nil }
            self = .session
        }
    }

    func text(_ locale: Locale) -> String {
        switch self {
        case let .hours(count): FollowText.hours(count, locale)
        case .week: FollowText.week(locale)
        case .month: FollowText.month(locale)
        case .session: WindowLabel.text("Session", locale: locale)
        }
    }

    func shortText(_ locale: Locale) -> String? {
        switch self {
        case .hours, .month: text(locale)
        case .week: FollowText.shortWeek(locale)
        case .session: nil
        }
    }

    func spoken(_ locale: Locale) -> String {
        switch self {
        case .hours, .session: WindowLabel.text("Session", locale: locale)
        case .week: WindowLabel.text("Weekly", locale: locale)
        case .month: text(locale)
        }
    }
}

struct FollowWeekModel: Equatable {
    let fraction: Double
    let percent: String
    let time: FollowRowModel.Time?
    let isDimmed: Bool
    let isUsedUp: Bool

    init?(_ row: FollowRow, in state: FollowState, isStale: Bool, phase: FollowRow.Phase, isHidden: Bool, locale: Locale) {
        guard let week = state.week(of: row, isStale: isStale) else { return nil }
        isUsedUp = phase == .weeklyUsedUp
        let used = isHidden ? nil : isUsedUp ? 100 : week.usedPercent.map(FollowRowModel.clamped)
        fraction = (used ?? 0) / 100
        percent = used.map { DisplayText.percent($0, locale: locale) } ?? FollowRowModel.unknownPercent
        time = FollowRowModel.time(until: week.resetsAt, from: state.preparedAt)
        isDimmed = [.old, .shouldBeBack, .resetPassed].contains(phase)
    }
}

struct FollowSpeech {
    let name: String
    let week: [String?]
    private let reading: String
    private let preparedAt: Date
    private let locale: Locale

    init(_ row: FollowRow, in state: FollowState, isStale: Bool, phase: FollowRow.Phase, hasWeek: Bool, locale: Locale) {
        name = row.provider.prefix(1).uppercased() + row.provider.dropFirst()
        self.locale = locale
        preparedAt = state.preparedAt
        reading = FollowText.reading(
            WidgetReadingDate.formatted(row.observedAt, relativeTo: state.shownAt(isStale: isStale), locale: locale), isOld: phase.hasOldReading, locale: locale
        )
        week = (hasWeek ? state.week(of: row, isStale: isStale) : nil).map { week in
            let name = FollowLimitName.week.spoken(locale)
            let resets = Self.resets(week.resetsAt, from: state.preparedAt, locale)
            guard let used = week.usedPercent else { return [name, resets ?? FollowText.resetWithoutReading(locale)] }
            return [FollowText.used(name, of: DisplayText.percent(FollowRowModel.clamped(used), locale: locale), locale), resets]
        } ?? []
    }

    func used(_ percent: String, of label: FollowLimitName?) -> [String?] {
        guard let label else { return [FollowText.used(name, percent, locale)] }
        return [name, FollowText.used(label.spoken(locale), of: percent, locale)]
    }

    func resets(_ date: Date?) -> String? {
        Self.resets(date, from: preparedAt, locale)
    }

    func joined(_ parts: [String?]) -> String {
        DisplayText.joined((parts + [reading]).compactMap(\.self), .comma, locale: locale)
    }

    private static func resets(_ date: Date?, from start: Date, _ locale: Locale) -> String? {
        date.map { FollowText.resets(WidgetReadingDate.formatted($0, relativeTo: start, locale: locale), locale) }
    }
}
