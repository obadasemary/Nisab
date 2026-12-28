import Foundation
import NisabCore
@testable import Nisab

enum FollowSamples {
    static let english = Locale(identifier: "en_US")
    static let languages = Bundle.main.localizations.filter { $0 != "Base" }.sorted()
    static let phases: [Kind] = [.current, .old, .runOut, .shouldBeBack, .resetPassed, .weeklyUsedUp, .days, .runOutForDays]
    static let providers = ["antigravity", "claude", "codex", "cursor", "gemini"]

    enum Kind: String, CaseIterable, Sendable {
        case current, old, runOut, shouldBeBack, resetPassed, weeklyUsedUp, days, runOutForDays
    }

    static var evening: Date {
        english.displayCalendar().startOfDay(for: Date(timeIntervalSince1970: 1_798_243_200)).addingTimeInterval(22 * 3_600 + 50 * 60)
    }

    static func locale(_ language: String) -> Locale {
        DisplayLocale.make(language: language, base: english)
    }

    static func clock(_ date: Date, _ locale: Locale = english) -> String {
        WidgetReadingDate.formatted(date, relativeTo: date, locale: locale)
    }

    static func row(
        _ kind: Kind = .current, provider: String = "claude", used: Double = 62, now: Date = evening, runsOutIn: TimeInterval? = nil
    ) -> FollowRow {
        let hour = 3_600.0
        let (used, resetsIn, age): (Double, TimeInterval, TimeInterval) = switch kind {
        case .current: (used, 1.7 * hour, 60)
        case .old: (used, 23.9 * hour, 1_200)
        case .runOut: (100, 23.9 * hour, 60)
        case .shouldBeBack: (100, -60, 1_200)
        case .resetPassed: (used, -60, 1_200)
        case .weeklyUsedUp: (used, 1.7 * hour, 60)
        case .days: (used, 29.5 * 24 * hour, 60)
        case .runOutForDays: (100, 29.5 * 24 * hour, 60)
        }
        return FollowRow(
            provider: provider, usedPercent: used, resetsAt: now.addingTimeInterval(resetsIn), isSession: kind != .days && kind != .runOutForDays,
            observedAt: now.addingTimeInterval(-age), weeklyReturnsAt: kind == .weeklyUsedUp ? now.addingTimeInterval(96 * hour) : nil,
            isWeeklyUsedUp: kind == .weeklyUsedUp, runsOutAt: runsOutIn.map(now.addingTimeInterval)
        )
    }

    static func state(_ kinds: [Kind], now: Date = evening, shows: OldReadingShows = .resetTimer) -> FollowState {
        FollowState(rows: zip(kinds, providers).map { row($0, provider: $1, now: now) }, preparedAt: now, oldReadingShows: shows)
    }

    static func state(_ row: FollowRow, now: Date = evening, shows: OldReadingShows = .resetTimer) -> FollowState {
        FollowState(rows: [row], preparedAt: now, oldReadingShows: shows)
    }
}
