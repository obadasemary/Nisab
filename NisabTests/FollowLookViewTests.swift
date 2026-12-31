import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct FollowLookViewTests {
    typealias Kind = FollowSamples.Kind

    private nonisolated static let kinds: [[Kind]] = (1...5).flatMap { count in
        [Kind.current, .old, .runOut, .shouldBeBack, .resetPassed, .weeklyUsedUp].map { Array(repeating: $0, count: count) }
            + [Array([.runOut, .weeklyUsedUp, .days, .old, .current].prefix(count))]
    }
    private static let widths = [(FollowPlace.lockScreen, 371.0), (.expanded, 335)]
    private static let rowLooks = FollowLook.Shows.allCases.flatMap { shows in FollowLook.Layout.allCases.map { FollowLook(shows: shows, layout: $0) } }
        .filter { $0 != FollowLook() }
    private static let compactLooks = FollowLook.Shows.allCases.flatMap { shows in FollowLook.Compact.allCases.map { FollowLook(shows: shows, compact: $0) } }
        .filter { $0 != FollowLook() } + [FollowLook(besideOne: .nothing)]

    private func state(_ kinds: [Kind], _ look: FollowLook) -> FollowState {
        FollowSamples.state(kinds, week: .current).looking(look)
    }

    @Test(arguments: FollowSamples.languages, kinds)
    func everyChoiceFits(_ language: String, _ kinds: [Kind]) {
        var problems: [String] = []
        for look in Self.rowLooks {
            let state = state(kinds, look)
            for size in [DynamicTypeSize.large, .xLarge, FollowLockScreenView.maximumTextSize(providers: kinds.count)] {
                for (place, width) in Self.widths {
                    let view = FollowLockScreenView(state: state, isStale: false, isSample: false, place: place)
                    let result = FollowRendering.measure(view, width: width, locale: FollowSamples.locale(language), size: size)
                    let height = place == .lockScreen ? 160.0 : FollowLockScreenView.hasTopLine(state) ? 100 : 116
                    if result.size.height > height || result.size.width > width || result.cut > 0 || result.texts == 0 {
                        problems.append("\(look.shows) \(look.layout), \(size), \(place): \(result)")
                    }
                }
            }
        }
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test(arguments: FollowSamples.languages, kinds.filter { $0.count >= 3 })
    func noChoiceIsCutByTheIsland(_ language: String, _ kinds: [Kind]) throws {
        for look in Self.rowLooks {
            let state = state(kinds, look)
            guard FollowLockScreenView.hasTopLine(state) else { continue }
            for size in [DynamicTypeSize.large, .xLarge, FollowLockScreenView.maximumTextSize(providers: kinds.count)] {
                let view = FollowLockScreenView(state: state, isStale: false, isSample: false, place: .expanded)
                #expect(try FollowRendering.pixelsCutByTheIsland(view, locale: FollowSamples.locale(language), size: size) == 0, "\(look), \(size)")
            }
        }
    }

    @Test(arguments: FollowSamples.languages, kinds.filter { $0.count <= 3 })
    func everySmallViewFits(_ language: String, _ kinds: [Kind]) {
        var problems: [String] = []
        for look in Self.compactLooks {
            let state = state(kinds, look)
            for isStale in [false, true] {
                for side in [FollowCompactView.Side.leading, .trailing, .minimal] {
                    for isNarrow in [false, true] {
                        let view = FollowCompactView(state: state, isStale: isStale, side: side, isNarrow: isNarrow)
                        let result = FollowRendering.measure(view, width: 200, locale: FollowSamples.locale(language), size: .xxxLarge)
                        let limit = isNarrow ? CGSize(width: 28, height: 28) : CGSize(width: side == .minimal ? 45 : 52.33, height: 36.67)
                        if result.size.width > limit.width || result.size.height > limit.height || result.cut > 0 {
                            problems.append("\(look), \(side), narrow \(isNarrow), stale \(isStale): \(result)")
                        }
                    }
                }
            }
        }
        #expect(problems.isEmpty, "\(problems)")
    }

    private func texts(_ side: FollowCompactView.Side, _ kinds: [Kind], _ look: FollowLook, isStale: Bool = false, shows: OldReadingShows = .resetTimer) -> Int {
        let state = FollowSamples.state(kinds, shows: shows, week: .current).looking(look)
        return FollowRendering.measure(
            FollowCompactView(state: state, isStale: isStale, side: side), width: 200, locale: FollowSamples.english, size: .large
        ).texts
    }

    @Test func ringsReplaceTheNumbers() {
        for count in 1...3 {
            let kinds = Array(repeating: Kind.current, count: count)
            #expect(texts(.leading, kinds, FollowLook()) == 4)
            #expect(texts(.leading, kinds, FollowLook(compact: .rings)) == 0)
        }
        #expect(texts(.trailing, [.current, .current], FollowLook(compact: .rings)) == 0)
    }

    @Test func nothingBesideOneProviderHidesOnlyThePlainTimer() {
        let look = FollowLook(besideOne: .nothing)
        #expect(texts(.trailing, [.current], FollowLook()) > 0)
        #expect(texts(.trailing, [.current], look) == 0)
        #expect(texts(.trailing, [.runOut], look) > 0)
        #expect(texts(.trailing, [.old], look, shows: .readingTime) > 0)
        #expect(texts(.trailing, [.current, .current], look) > 0)
    }

    @Test(arguments: [1, 2, 3])
    func columnsRemoveTheBars(_ count: Int) throws {
        for shows in FollowLook.Shows.allCases {
            for (place, width) in Self.widths {
                func bars(_ layout: FollowLook.Layout) throws -> Int {
                    let state = state(Array(repeating: .current, count: count), FollowLook(shows: shows, layout: layout))
                    return try FollowRendering.bars(
                        FollowLockScreenView(state: state, isStale: false, isSample: false, place: place), width: width, locale: FollowSamples.english, size: .large
                    )
                }
                #expect(try bars(.automatic) == (shows == .both ? 2 : 1) * count, "\(shows) \(place)")
                #expect(try bars(.columns) == 0, "\(shows) \(place)")
            }
        }
    }

    @Test func oneLimitLeavesRoomForTheHeader() {
        let kinds = Array(repeating: Kind.current, count: 3)
        #expect(FollowLockScreenView.hasTopLine(state(kinds, FollowLook())))
        #expect(!FollowLockScreenView.hasTopLine(state(kinds, FollowLook(shows: .session))))
        #expect(!FollowLockScreenView.hasTopLine(state(kinds, FollowLook(shows: .week))))
        #expect(FollowLockScreenView.hasTopLine(state([.current, .runOut, .current], FollowLook(shows: .week))))
    }

    @Test func theIslandCornersStayFree() throws {
        for look in Self.rowLooks {
            for count in [1, 3, 5] {
                let view = FollowLockScreenView(state: state(Array(repeating: .current, count: count), look), isStale: false, isSample: false, place: .expanded)
                #expect(try FollowRendering.pixelsInBottomCorners(view.frame(width: 338), width: 338, size: 12) == 0, "\(look), \(count)")
            }
        }
    }
}
