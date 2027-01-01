import Foundation
import NisabCore

struct FollowRowModel: Equatable, Identifiable {
    enum Mark: Equatable { case none, old, waiting, back }
    enum Time: Equatable {
        case timer(ClosedRange<Date>)
        case days(Int)
    }

    private static let day: TimeInterval = 86_400
    static let unknownPercent = "–"

    var id: String { provider }
    let provider: String
    let title: String
    private(set) var mark: Mark
    private(set) var isDimmed: Bool
    let fraction: Double
    let percent: String?
    let number: String?
    let status: String?
    let time: Time?
    let label: FollowLimitName?
    private(set) var week: FollowWeekModel?
    let spoken: String

    var isBlocked: Bool { week?.isUsedUp == true }

    func time(isWeek: Bool) -> Time? { isWeek ? week?.time : time }
}

extension FollowRowModel {
    init(_ row: FollowRow, in state: FollowState, isStale: Bool, isHidden: Bool = false, locale: Locale) {
        let phase = isHidden ? .current : state.phase(of: row, isStale: isStale)
        let shows = isHidden ? state.look.shows : state.shows(of: row, isStale: isStale)
        if shows == .week, let limit = state.week(of: row, isStale: isStale) {
            self.init(limit, of: row, in: state, isStale: isStale, phase: phase, isHidden: isHidden, locale: locale)
        } else {
            self.init(row, showsWeek: shows == .both, in: state, isStale: isStale, phase: phase, isHidden: isHidden, locale: locale)
        }
    }

    private init(
        _ row: FollowRow, showsWeek: Bool, in state: FollowState, isStale: Bool, phase: FollowRow.Phase, isHidden: Bool, locale: Locale
    ) {
        let used = Self.clamped(row.usedPercent)
        let percent = DisplayText.percent(used, locale: locale)
        let time = Self.time(until: row.resetsAt, from: state.preparedAt)
        let week = showsWeek ? FollowWeekModel(row, in: state, isStale: isStale, phase: phase, isHidden: isHidden, locale: locale) : nil
        let speech = FollowSpeech(row, in: state, isStale: isStale, phase: phase, hasWeek: week != nil, locale: locale)
        let label = FollowLimitName(minutes: row.windowMinutes, hasWeek: state.week(of: row, isStale: isStale) != nil)
        provider = row.provider
        title = speech.name
        isDimmed = phase == .old
        self.week = week
        self.label = label
        switch phase {
        case .current, .old:
            mark = phase == .old ? .old : .none
            fraction = isHidden ? 0 : used / 100
            self.percent = isHidden ? Self.unknownPercent : percent
            number = isHidden ? Self.unknownPercent : used.formatted(.number.precision(.fractionLength(0)).locale(locale))
            status = nil
            self.time = time
            spoken = isHidden
                ? speech.joined([speech.name, FollowText.usageHidden(locale)])
                : speech.joined(speech.used(percent, of: label) + [speech.resets(row.resetsAt)] + speech.week)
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
            spoken = speech.joined(speech.used(percent, of: label) + [status ?? speech.resets(row.resetsAt)] + speech.week)
        case .weeklyUsedUp where week != nil:
            let left = state.sessionPercent(of: row, isStale: isStale).map(Self.clamped)
            let text = left.map { DisplayText.percent($0, locale: locale) }
            mark = .waiting
            fraction = (left ?? 0) / 100
            self.percent = text ?? Self.unknownPercent
            number = nil
            self.time = nil
            status = FollowText.status(phase, isSession: row.isSession, locale)
            spoken = speech.joined([speech.name, status, speech.resets(row.weeklyReturnsAt)] + (text.map { speech.used($0, of: label).suffix(1) } ?? []))
        case .shouldBeBack, .resetPassed, .weeklyUsedUp:
            mark = phase == .shouldBeBack ? .back : phase == .weeklyUsedUp ? .waiting : .none
            fraction = phase == .weeklyUsedUp ? 1 : 0
            self.percent = phase == .resetPassed ? Self.unknownPercent : nil
            number = self.percent
            self.time = nil
            status = FollowText.status(phase, isSession: row.isSession, locale)
            spoken = speech.joined([speech.name, status] + speech.week)
        }
    }

    private init(
        _ limit: FollowRow.Week, of row: FollowRow, in state: FollowState, isStale: Bool, phase: FollowRow.Phase, isHidden: Bool, locale: Locale
    ) {
        let isUsedUp = phase == .weeklyUsedUp
        let used = isHidden ? nil : isUsedUp ? 100 : limit.usedPercent.map(Self.clamped)
        let speech = FollowSpeech(row, in: state, isStale: isStale, phase: phase, hasWeek: true, locale: locale)
        let status = isUsedUp ? FollowText.status(phase, isSession: row.isSession, locale) : nil
        provider = row.provider
        title = speech.name
        mark = isUsedUp ? .waiting : phase.hasOldReading ? .old : .none
        isDimmed = phase.hasOldReading
        fraction = (used ?? 0) / 100
        percent = used.map { DisplayText.percent($0, locale: locale) } ?? Self.unknownPercent
        number = isUsedUp ? nil : used?.formatted(.number.precision(.fractionLength(0)).locale(locale)) ?? Self.unknownPercent
        self.status = status
        time = Self.time(until: limit.resetsAt, from: state.preparedAt)
        label = .week
        week = nil
        spoken = if isHidden {
            speech.joined([speech.name, FollowText.usageHidden(locale)])
        } else if isUsedUp {
            speech.joined([speech.name, status, speech.resets(row.weeklyReturnsAt)])
        } else {
            speech.joined([speech.name] + speech.week)
        }
    }

    func shortStatus(locale: Locale) -> String? {
        status.map { $0.prefix(1).uppercased(with: locale) + $0.dropFirst() }
    }

    var unmarked: Self {
        var copy = self
        copy.mark = .none
        copy.isDimmed = false
        copy.week = nil
        return copy
    }

    static func days(_ count: Int, locale: Locale) -> String {
        Duration.seconds(Double(count) * day).formatted(.units(allowed: [.days], width: .wide).locale(locale))
    }

    static func clamped(_ percent: Double) -> Double {
        min(max(percent.isFinite ? percent : 0, 0), 100)
    }

    static func time(until date: Date?, from start: Date) -> Time? {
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
        pace = isAlone && phases == [.current] && !isHidden && rows.first?.label != .week
            ? state.rows.first?.runsOutAt.map { Self.pace($0, changesAt: state.changesAt, locale: locale) } : nil
    }

    private static func pace(_ date: Date, changesAt: Date?, locale: Locale) -> String {
        if let changesAt, date < changesAt { return FollowText.runsOutSoon(locale) }
        return FollowText.runsOut(FollowText.clock(date, locale), locale)
    }
}

extension FollowState {
    func shownAt(isStale: Bool) -> Date {
        isStale ? changesAt ?? preparedAt : preparedAt
    }
}

extension FollowRow.Phase {
    var hasOldReading: Bool { self == .old || self == .resetPassed }
}
