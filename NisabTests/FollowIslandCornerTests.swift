import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct FollowIslandCornerTests {
    typealias Kind = FollowSamples.Kind

    private nonisolated static let kinds: [[Kind]] = (3...5).flatMap { count in
        [Kind.current, .old, .runOut, .shouldBeBack, .resetPassed, .weeklyUsedUp].map { Array(repeating: $0, count: count) }
            + [Array([.runOut, .weeklyUsedUp, .days, .old, .current].prefix(count))]
    }

    @Test(arguments: FollowSamples.languages, kinds)
    func nothingIsCutByTheIsland(_ language: String, _ kinds: [Kind]) throws {
        try expectNothingCut(FollowSamples.state(kinds, week: .current), language)
    }

    @Test(arguments: FollowSamples.languages, kinds.filter { $0.count > 3 })
    func nothingIsCutWithoutWeeklyLimits(_ language: String, _ kinds: [Kind]) throws {
        try expectNothingCut(FollowSamples.state(kinds), language)
    }

    private func expectNothingCut(_ state: FollowState, _ language: String) throws {
        #expect(FollowLockScreenView.hasTopLine(state))
        for size in [DynamicTypeSize.large, .xLarge, FollowLockScreenView.maximumTextSize(providers: state.rows.count)] {
            let view = FollowLockScreenView(state: state, isStale: false, isSample: false, place: .expanded)
            #expect(try FollowRendering.pixelsCutByTheIsland(view, locale: FollowSamples.locale(language), size: size) == 0, "\(size)")
        }
    }
}

extension FollowRendering {
    private static let islandWidth: CGFloat = 338
    private static let islandHeight: CGFloat = 100.67
    private static let islandCorner: [(height: CGFloat, inset: CGFloat)] = [
        (0, 32), (2.3, 18.3), (4.3, 13.3), (6.3, 10), (8.3, 7.3), (10.3, 5), (12.3, 3.3), (14.3, 1.7), (16.3, 0.3), (18, 0)
    ]

    static func pixelsCutByTheIsland(_ view: some View, locale: Locale, size: DynamicTypeSize) throws -> Int {
        let content = view.environment(\.colorScheme, .dark).displayEnvironment(locale: locale).dynamicTypeSize(size)
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(width: islandWidth, height: nil)
        renderer.scale = 3
        let image = try #require(renderer.cgImage)
        let bottom = min(CGFloat(image.height) / 3, islandHeight)
        let top = Int((bottom - 18) * 3)
        let lastRows = try #require(image.cropping(to: CGRect(x: 0, y: top, width: image.width, height: image.height - top)))
        return try count(lastRows) { x, y, pixel in
            guard pixel[3] > 8 else { return false }
            let height = bottom - CGFloat(top + y + 1) / 3
            return height < 0 || CGFloat(min(x, image.width - 1 - x)) / 3 < inset(at: height)
        }
    }

    private static func inset(at height: CGFloat) -> CGFloat {
        guard let upper = islandCorner.firstIndex(where: { $0.height >= height }), upper > 0 else { return height > 0 ? 0 : islandCorner[0].inset }
        let (low, high) = (islandCorner[upper - 1], islandCorner[upper])
        return low.inset + (high.inset - low.inset) * (height - low.height) / (high.height - low.height)
    }
}
