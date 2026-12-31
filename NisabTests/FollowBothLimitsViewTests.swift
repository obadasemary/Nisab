import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct FollowBothLimitsViewTests {
    typealias Kind = FollowSamples.Kind
    typealias Week = FollowSamples.Week

    struct Case: Sendable, CustomTestStringConvertible {
        let kinds: [Kind]
        let week: Week
        var testDescription: String { kinds.map(\.rawValue).joined(separator: " ") + ", week \(week.rawValue)" }
        var state: FollowState { FollowSamples.state(kinds, week: week) }

        static let all: [Self] = (1...5).flatMap { count in
            [Kind.current, .old, .runOut, .shouldBeBack, .resetPassed, .weeklyUsedUp].map { Self(kinds: Array(repeating: $0, count: count), week: .current) }
                + [
                    Self(kinds: Array(repeating: .current, count: count), week: .full),
                    Self(kinds: Array([.runOut, .weeklyUsedUp, .days, .old, .current].prefix(count)), week: .current),
                    Self(kinds: Array([.shouldBeBack, .resetPassed, .runOutForDays, .weeklyUsedUp, .current].prefix(count)), week: .withheld)
                ]
        }
    }

    private static let sizes: [DynamicTypeSize] = [.large, .xLarge, .xxLarge, .xxxLarge]
    private static let widths = [(FollowPlace.lockScreen, 371.0), (.expanded, 335)]

    private func rows(_ state: FollowState, isStale: Bool = false, place: FollowPlace = .lockScreen) -> some View {
        FollowLockScreenView(state: state, isStale: isStale, isSample: false, place: place)
    }

    @Test(arguments: FollowSamples.languages, Case.all)
    func fits(_ language: String, _ item: Case) {
        let state = item.state
        var problems: [String] = []
        for size in Self.sizes where size <= FollowLockScreenView.maximumTextSize(providers: item.kinds.count) {
            for (place, width) in Self.widths {
                let result = FollowRendering.measure(rows(state, place: place), width: width, locale: FollowSamples.locale(language), size: size)
                let height = place == .lockScreen ? 160.0 : FollowLockScreenView.hasTopLine(state) ? 100 : 116
                if result.size.height > height || result.size.width > width || result.cut > 0 || result.texts == 0 {
                    problems.append("\(size), \(place), \(width) wide: \(result)")
                }
            }
        }
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test(arguments: FollowSamples.languages, [
        [Kind.current], [.weeklyUsedUp], [.current, .current], [.runOut, .weeklyUsedUp], [.current, .current, .current],
        [.current, .runOut, .current], [.runOut, .weeklyUsedUp, .days], [.old, .old, .old]
    ])
    func upToThreeProvidersHaveTwoBars(_ language: String, _ kinds: [Kind]) throws {
        let state = FollowSamples.state(kinds, week: .current)
        let all = kinds.count + kinds.count { $0 != .days }
        let blocked = kinds.count { $0 == .weeklyUsedUp }
        for (place, width) in Self.widths {
            func bars(_ size: DynamicTypeSize) throws -> Int {
                try FollowRendering.bars(rows(state, place: place), width: width, locale: FollowSamples.locale(language), size: size)
            }
            #expect(try bars(.large) == all, "\(place)")
            #expect(try (all - blocked...all).contains(bars(.xLarge)), "\(place)")
        }
    }

    @Test func threeUsedUpWeeksKeepTheirWeeklyBars() throws {
        let state = FollowSamples.state([.weeklyUsedUp, .weeklyUsedUp, .weeklyUsedUp], week: .current)
        for (place, width) in Self.widths {
            #expect(try FollowRendering.bars(rows(state, place: place), width: width, locale: FollowSamples.english, size: .large) == 3)
        }
    }

    @Test(arguments: [FollowPlace.lockScreen, .expanded])
    func threeProvidersLoseTheirBarsBeforeTheirTextGetsSmall(_ place: FollowPlace) throws {
        let state = FollowSamples.state([.current, .current, .current], week: .current)
        #expect(try FollowRendering.bars(rows(state, place: place), width: 371, locale: FollowSamples.english, size: .xxxLarge) == 0)
    }

    @Test(arguments: FollowSamples.languages, Case.all)
    func compactFits(_ language: String, _ item: Case) {
        let state = item.state
        var problems: [String] = []
        for isStale in [false, true] {
            for side in [FollowCompactView.Side.leading, .trailing, .minimal] {
                for isNarrow in [false, true] {
                    let view = FollowCompactView(state: state, isStale: isStale, side: side, isNarrow: isNarrow)
                    let result = FollowRendering.measure(view, width: 200, locale: FollowSamples.locale(language), size: .xxxLarge)
                    let limit = isNarrow ? CGSize(width: 28, height: 28) : CGSize(width: side == .minimal ? 45 : 52.33, height: 36.67)
                    if result.size.width > limit.width || result.size.height > limit.height || result.cut > 0 {
                        problems.append("\(side), narrow \(isNarrow), stale \(isStale): \(result)")
                    }
                }
            }
        }
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test(arguments: [(1, 4), (2, 4), (3, 4)])
    func theFirstProviderHasBothNumbersAndTheirNames(_ count: Int, _ texts: Int) {
        let state = FollowSamples.state(Array(repeating: .current, count: count), week: .current)
        let view = FollowCompactView(state: state, isStale: false, side: .leading)
        #expect(FollowRendering.measure(view, width: 200, locale: FollowSamples.english, size: .large).texts == texts)
    }

    @Test(arguments: [FollowCompactView.Side.leading, .trailing, .minimal], [1, 2, 3])
    func theWeekChangesTheIsland(_ side: FollowCompactView.Side, _ count: Int) throws {
        guard side != .trailing || count > 1 else { return }
        let pictures = try [10.0, 80].map { used in
            let rows = FollowSamples.providers.prefix(count).map { FollowSamples.row(provider: $0, week: .current, weekUsed: used) }
            let state = FollowState(rows: rows, preparedAt: FollowSamples.evening)
            return try FollowRendering.picture(FollowCompactView(state: state, isStale: false, side: side), width: 60)
        }
        #expect(pictures[0] != pictures[1])
    }

    @Test func privacyHidesBothPercentages() throws {
        func pictures(_ state: FollowState) throws -> [Data] {
            let views: [AnyView] = [AnyView(rows(state)), AnyView(rows(state, place: .expanded))]
                + [FollowCompactView.Side.leading, .trailing, .minimal].map { AnyView(FollowCompactView(state: state, isStale: false, side: $0)) }
            return try views.map { try FollowRendering.picture($0.redacted(reason: .privacy), width: 371) }
        }
        for count in [1, 2, 3, 5] {
            func state(_ kind: Kind, _ used: Double, _ weekUsed: Double) -> FollowState {
                let rows = FollowSamples.providers.prefix(count).map {
                    let row = FollowSamples.row(provider: $0, used: used, week: .current, weekUsed: weekUsed)
                    guard kind == .weeklyUsedUp else { return row }
                    return FollowRow(
                        provider: $0, usedPercent: used, resetsAt: row.resetsAt, isSession: true, observedAt: row.observedAt,
                        weeklyReturnsAt: FollowSamples.evening.addingTimeInterval(76 * 3_600), isWeeklyUsedUp: true, windowMinutes: 300,
                        week: .init(usedPercent: 100, resetsAt: FollowSamples.evening.addingTimeInterval(76 * 3_600), windowMinutes: 10_080)
                    )
                }
                return FollowState(rows: rows, preparedAt: FollowSamples.evening)
            }
            let hidden = try pictures(state(.current, 62, 41))
            #expect(try hidden == pictures(state(.current, 7, 95)))
            #expect(try hidden == pictures(state(.weeklyUsedUp, 62, 100)))
        }
    }

    @Test(arguments: [[Kind.current], [.current, .runOut], [.runOut, .weeklyUsedUp, .days], [.current, .old, .runOut, .weeklyUsedUp, .days]])
    func theIslandCornersStayFree(_ kinds: [Kind]) throws {
        let view = rows(FollowSamples.state(kinds, week: .current), place: .expanded).frame(width: 338)
        #expect(try FollowRendering.pixelsInBottomCorners(view, width: 338, size: 12) == 0)
    }
}

extension FollowRendering {
    static func bars(_ view: some View, width: CGFloat, locale: Locale, size: DynamicTypeSize) throws -> Int {
        let content = view.background(.black).environment(\.colorScheme, .dark).displayEnvironment(locale: locale).dynamicTypeSize(size)
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        return try barRuns(image)
    }

    private static func barRuns(_ image: CGImage) throws -> Int {
        var longest = [Int](repeating: 0, count: image.height), run = 0, row = -1
        _ = try count(image) { _, y, pixel in
            if y != row { (row, run) = (y, 0) }
            run = (0..<3).contains { pixel[$0] > 14 } ? run + 1 : 0
            longest[y] = max(longest[y], run)
            return false
        }
        return longest.split { $0 <= 110 }.count { $0.count < 24 }
    }
}
