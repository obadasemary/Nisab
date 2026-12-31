import Foundation
import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct FollowOverviewTests {
    enum State: String, CaseIterable {
        case normal = "Normal", sessionUsedUp = "5-hour used up", weekUsedUp = "Weekly used up", back = "Should be back"
        case waiting = "New session", old = "Old reading", withheld = "Weekly withheld", build17 = "Build 17"

        var arabic: String {
            switch self {
            case .normal: "عادي"
            case .sessionUsedUp: "نفد حد 5 ساعات"
            case .weekUsedUp: "نفد حد الأسبوع"
            case .back: "يُفترض أنه عاد"
            case .waiting: "جلسة جديدة"
            case .old: "قراءة قديمة"
            case .withheld: "نسبة الأسبوع محجوبة"
            case .build17: "نشاط من الإصدار 17"
            }
        }
    }

    private nonisolated static let directory = ProcessInfo.processInfo.environment["NISAB_FOLLOW_OVERVIEW_DIR"]
    private struct Sample {
        let provider: String
        let used: Double
        let week: Double
        let resetsIn: TimeInterval
        let days: Double
    }

    private static let samples = [
        Sample(provider: "claude", used: 62, week: 41, resetsIn: 6_062, days: 3),
        Sample(provider: "codex", used: 35, week: 72, resetsIn: 11_560, days: 5),
        Sample(provider: "cursor", used: 18, week: 0, resetsIn: 12.5 * 86_400, days: 0),
        Sample(provider: "gemini", used: 44, week: 27, resetsIn: 7_518, days: 4),
        Sample(provider: "antigravity", used: 71, week: 88, resetsIn: 2_889, days: 2)
    ]

    @Test(.enabled(if: directory != nil), arguments: FollowSamples.languages)
    func writesOverviewsWhenAsked(_ language: String) throws {
        let isMain = language == "en" || language == "ar"
        try write(overview(language), "overview-\(language)", language, .light)
        try write(longestNames(language), "longest-xxxLarge-\(language)", language, .dark, .xxxLarge)
        guard isMain else { return }
        for colorScheme in [ColorScheme.light, .dark] {
            try write(states(language), "states-\(language)-\(colorScheme == .dark ? "dark" : "light")", language, colorScheme)
        }
        for (name, size) in [("xLarge", DynamicTypeSize.xLarge), ("xxxLarge", .xxxLarge), ("accessibility5", .accessibility5)] {
            try write(overview(language), "text-\(name)-\(language)", language, .dark, size)
        }
        try write(states(language).environment(\.isLuminanceReduced, true).grayscale(1), "gray-dimmed-\(language)", language, .dark)
    }

    private func write(
        _ page: some View, _ name: String, _ language: String, _ colorScheme: ColorScheme, _ size: DynamicTypeSize = .large
    ) throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let content = page
            .padding(24)
            .background(Color(uiColor: .systemGray4))
            .displayEnvironment(locale: FollowSamples.locale(language))
            .environment(\.colorScheme, colorScheme)
            .dynamicTypeSize(size)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        try #require(renderer.uiImage?.pngData()).write(to: directory.appending(path: "\(name).png"))
    }

    private func picture(_ count: Int, first: State = .normal, order: [Int] = [0, 1, 2, 3, 4], language: String) -> FollowPicture {
        let now = Date.now
        let rows = order.prefix(count).enumerated().map { index, sample in
            row(Self.samples[sample], index == 0 || first == .build17 ? first : .normal, now: now)
        }
        return FollowPicture(title: language == "ar" ? first.arabic : first.rawValue, state: FollowState(rows: rows, preparedAt: now))
    }

    private func mixed(_ states: [State], language: String) -> FollowPicture {
        let now = Date.now
        let rows = zip(Self.samples, states).map { row($0, $1, now: now) }
        return FollowPicture(title: language == "ar" ? "حالات مختلفة" : "Mixed", state: FollowState(rows: rows, preparedAt: now))
    }

    private func row(
        _ sample: Sample, _ state: State, now: Date
    ) -> FollowRow {
        let isMonthly = sample.days == 0
        let hasReset = state == .back || state == .waiting
        let weekReset = now.addingTimeInterval(state == .withheld ? 300 : sample.days * 86_400 + 3_600)
        let isBlocked = state == .weekUsedUp && !isMonthly
        return FollowRow(
            provider: sample.provider, usedPercent: state == .sessionUsedUp || state == .back ? 100 : sample.used,
            resetsAt: now.addingTimeInterval(hasReset ? -60 : sample.resetsIn), isSession: !isMonthly,
            observedAt: now.addingTimeInterval(state == .old || hasReset ? -1_380 : -20),
            weeklyReturnsAt: isBlocked ? weekReset : nil, isWeeklyUsedUp: isBlocked,
            windowMinutes: state == .build17 ? nil : isMonthly ? 43_200 : 300,
            week: isMonthly || state == .build17 ? nil : .init(usedPercent: isBlocked ? 100 : sample.week, resetsAt: weekReset, windowMinutes: 10_080)
        )
    }

    private func overview(_ language: String) -> some View {
        let isArabic = language == "ar"
        return VStack(alignment: .leading, spacing: 18) {
            Text(verbatim: isArabic ? "شاشات SwiftUI الحقيقية بأرقام غير حقيقية" : "Real SwiftUI views with made-up numbers").font(.system(size: 20, weight: .bold))
            HStack(alignment: .top, spacing: 24) {
                ForEach([("D", 1), ("G", 2), ("J", 3)], id: \.0) { name, count in
                    titled(name) { picture(count, language: language).island(isNarrow: false) }
                }
                titled("L") { picture(1, language: language).minimal }
            }
            HStack(alignment: .top, spacing: 24) {
                ForEach([1, 2, 3], id: \.self) { count in both("N · \(count)", picture(count, language: language)) }
            }
            HStack(alignment: .top, spacing: 24) {
                both("N · 3", mixed([.sessionUsedUp, .weekUsedUp, .normal], language: language))
                both("N · 3", picture(3, order: [4, 0, 1], language: language))
                both("Q · 4", picture(4, language: language))
            }
            HStack(alignment: .top, spacing: 24) {
                both("Q · 5", picture(5, language: language))
                both("Q · 5", mixed([.sessionUsedUp, .weekUsedUp, .normal, .old, .normal], language: language))
                both("Q · 5", mixed([.back, .waiting, .normal, .withheld, .normal], language: language))
            }
        }
    }

    private func states(_ language: String) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach(State.allCases, id: \.self) { state in
                let one = picture(1, first: state, language: language)
                HStack(alignment: .top, spacing: 24) {
                    titled(one.title) {
                        VStack(alignment: .leading, spacing: 8) {
                            one.island(isNarrow: false)
                            picture(2, first: state, language: language).island(isNarrow: false)
                            picture(3, first: state, order: [0, 2, 1], language: language).island(isNarrow: false)
                            HStack(spacing: 8) {
                                one.minimal
                                one.island(isNarrow: true)
                            }
                        }
                        .frame(width: 260, alignment: .leading)
                    }
                    both("1", one)
                    both("2", picture(2, first: state, language: language))
                    both("4", picture(4, first: state, language: language))
                }
            }
            titled(language == "ar" ? "حد شهري واحد" : "One monthly limit") {
                HStack(alignment: .top, spacing: 24) {
                    let month = picture(1, order: [2], language: language)
                    VStack(alignment: .leading, spacing: 8) {
                        month.island(isNarrow: false)
                        picture(2, order: [2, 0], language: language).island(isNarrow: false)
                    }
                    month.expanded
                    month.lockScreen
                }
            }
        }
    }

    private func longestNames(_ language: String) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            ForEach([State.sessionUsedUp, .weekUsedUp, .waiting, .old], id: \.self) { state in
                HStack(alignment: .top, spacing: 24) {
                    ForEach([1, 2, 3], id: \.self) { count in
                        both("\(state.rawValue) · \(count)", picture(count, first: state, order: [4, 0, 1], language: language))
                    }
                }
            }
        }
    }

    private func both(_ title: String, _ picture: FollowPicture) -> some View {
        titled(title) {
            picture.expanded
            picture.lockScreen
        }
    }

    private func titled(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: title).font(.system(size: 13, weight: .semibold))
            content()
        }
    }
}
