import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct FollowLookImageTests {
    private nonisolated static let directory = ProcessInfo.processInfo.environment["NISAB_FOLLOW_LOOK_DIR"]

    private struct Example: Identifiable {
        let id: String
        var settings = FollowSettings()
        var count = 1
        var isOld = false
        var kinds: [FollowSamples.Kind]?
    }

    @Test(.enabled(if: directory != nil), arguments: ["en", "ar"], [ColorScheme.light, .dark])
    func writesWhatEachChoiceDoesWhenAsked(_ language: String, _ colorScheme: ColorScheme) throws {
        let isArabic = language == "ar"
        func text(_ english: String, _ arabic: String) -> String { isArabic ? arabic : english }
        let week = FollowSettings(look: FollowLook(shows: .week)), session = FollowSettings(look: FollowLook(shows: .session))
        let rings = FollowSettings(look: FollowLook(compact: .rings)), nothing = FollowSettings(look: FollowLook(besideOne: .nothing))
        let columns = FollowSettings(look: FollowLook(layout: .columns))
        let both = text("5-hour and weekly (default)", "5 ساعات والأسبوع (الافتراضي)")
        let fiveHours = text("5-hour only", "5 ساعات فقط"), weekly = text("Weekly only", "الأسبوع فقط")
        try write("limits", language, colorScheme, [
            [Example(id: both, count: 3), Example(id: fiveHours, settings: session, count: 3), Example(id: weekly, settings: week, count: 3)],
            [Example(id: both + " · 1"), Example(id: fiveHours + " · 1", settings: session), Example(id: weekly + " · 1", settings: week)]
        ], isLarge: true)
        let numbers = text("Numbers (default)", "أرقام (الافتراضي)"), ring = text("Rings", "حلقات")
        try write("small-view", language, colorScheme, [
            (1...3).map { Example(id: "\(numbers) · \($0)", count: $0) },
            (1...3).map { Example(id: "\(ring) · \($0)", settings: rings, count: $0) },
            [Example(id: text("Beside: reset timer (default)", "بجانبه: العد التنازلي (الافتراضي)")), Example(id: text("Beside: nothing", "بجانبه: لا شيء"), settings: nothing),
             Example(id: text("Beside: nothing, but used up", "بجانبه: لا شيء، لكن الحد نفد"), settings: nothing, kinds: [.runOut])],
            [Example(id: text("Old reading: timer (default)", "قراءة قديمة: العد التنازلي (الافتراضي)"), isOld: true),
             Example(id: text("Old reading: its time", "قراءة قديمة: وقتها"), settings: FollowSettings(oldReadingShows: .readingTime), isOld: true)]
        ], isLarge: false)
        try write("layout", language, colorScheme, [
            [1, 3].map { Example(id: text("Automatic (default)", "تلقائي (الافتراضي)") + " · \($0)", count: $0) }
                + [Example(id: text("Automatic and columns", "تلقائي وأعمدة") + " · 5", count: 5)],
            [1, 2, 3].map { Example(id: text("Columns", "أعمدة") + " · \($0)", settings: columns, count: $0) }
        ], isLarge: true)
        try write("never-hidden", language, colorScheme, [
            [Example(id: text("5-hour only, week used up", "5 ساعات فقط، ونفد الأسبوع"), settings: session, kinds: [.weeklyUsedUp, .current]),
             Example(id: text("Weekly only, 5 hours used up", "الأسبوع فقط، ونفدت الـ5 ساعات"), settings: week, kinds: [.runOut, .current])],
            [Example(id: text("Weekly only, should be back", "الأسبوع فقط، يُفترض أنها عادت"), settings: week, kinds: [.shouldBeBack, .current]),
             Example(id: text("Weekly only, old reading", "الأسبوع فقط، قراءة قديمة"), settings: week, kinds: [.old])]
        ], isLarge: true)
    }

    private func preview(_ example: Example) -> FollowPreview {
        let now = Date.now
        guard let kinds = example.kinds else {
            return FollowPreview(state: FollowPreview.state(FollowChoice([]), count: example.count, isOld: example.isOld, settings: example.settings, now: now))
        }
        let rows = zip(kinds, ["claude", "codex"]).map { FollowSamples.row($0, provider: $1, now: now, week: .current) }
        return FollowPreview(state: FollowState(rows: rows, preparedAt: now, look: example.settings.look))
    }

    private func write(_ name: String, _ language: String, _ colorScheme: ColorScheme, _ examples: [[Example]], isLarge: Bool) throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let page = VStack(alignment: .leading, spacing: 26) {
            ForEach(examples, id: \.first?.id) { row in
                HStack(alignment: .top, spacing: 24) {
                    ForEach(row) { example in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(verbatim: example.id).font(.system(size: 14, weight: .semibold))
                            let preview = preview(example)
                            preview.island()
                            if isLarge {
                                preview.expanded.frame(width: FollowPreview.width)
                                preview.lockScreen.frame(width: FollowPreview.width)
                                    .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 24))
                            }
                        }
                        .frame(width: isLarge ? FollowPreview.width : 280, alignment: .leading)
                    }
                }
            }
        }
        .padding(24)
        .background(Color(uiColor: .systemGray4))
        .displayEnvironment(locale: FollowSamples.locale(language))
        .environment(\.colorScheme, colorScheme)
        let renderer = ImageRenderer(content: page)
        renderer.scale = 2
        try #require(renderer.uiImage?.pngData())
            .write(to: directory.appending(path: "options-\(name)-\(language)-\(colorScheme == .dark ? "dark" : "light").png"))
    }
}
