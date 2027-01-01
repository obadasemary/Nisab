import NisabCore
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor struct ThemeChartTests {
    private static let column = CGRect(x: 10, y: 20, width: 8, height: 40)

    @Test func theGapIsTakenFromTheTopOfASegment() {
        let shown = ColumnSegment(gap: 1.5, top: 0, bottom: 0).path(in: Self.column).boundingRect
        #expect(shown == CGRect(x: 10, y: 21.5, width: 8, height: 38.5))
    }

    @Test func theTopSegmentKeepsItsFullHeight() {
        #expect(ColumnSegment(gap: 0, top: 3, bottom: 0).path(in: Self.column).boundingRect == Self.column)
    }

    @Test func aTinySegmentStaysVisible() {
        let shown = ColumnSegment(gap: 1.5, top: 0, bottom: 0).path(in: CGRect(x: 0, y: 0, width: 8, height: 1)).boundingRect
        #expect(shown.height == 0.5)
    }

    @Test func cornersAreCutOnlyWhereTheyAreRounded() {
        let segment = ColumnSegment(gap: 0, top: 3, bottom: 0).path(in: Self.column)
        #expect(!segment.contains(CGPoint(x: 10.2, y: 20.2)))
        #expect(segment.contains(CGPoint(x: 10.2, y: 59.8)))
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft], ["first", "middle", "last"])
    func theChosenDayIsOneUnbrokenLineInAChartOfBlocks(_ direction: LayoutDirection, _ place: String) throws {
        let now = Date(timeIntervalSince1970: 1_798_747_200)
        let model = CostTabModel(overview: CostOverview(histories: DemoData(now: now).costs, now: now), staleMessage: nil, errorMessage: nil)
        let days = model.chartDays
        let day = try #require(place == "first" ? days.first : place == "last" ? days.last : days[days.count / 2])
        func columns(_ theme: Theme, _ day: String?) throws -> [Int: Int] {
            var theme = theme
            theme.dark.secondary = 0xFF00FF
            let chart = CostHeadlineChart(model: model, selectedDay: .constant(day)).frame(width: 330).background(.black)
                .environment(\.theme, theme).environment(\.colorScheme, .dark).environment(\.layoutDirection, direction)
            let renderer = ImageRenderer(content: chart)
            renderer.scale = 2
            let image = try #require(renderer.cgImage)
            var found: [Int: Int] = [:]
            _ = try FollowRendering.count(image) { x, _, pixel in
                if pixel[0] > 200, pixel[1] < 90, pixel[2] > 200 { found[x, default: 0] += 1 }
                return false
            }
            return found
        }
        var plain = ThemeFixtures.cells
        plain.chart.cells = nil
        let blocks = try columns(ThemeFixtures.cells, day), line = try columns(plain, day)
        #expect(try columns(ThemeFixtures.cells, nil).isEmpty)
        #expect((blocks.values.max() ?? 0) >= 318)
        let middle = try #require(blocks.keys.min()) + #require(blocks.keys.max()), expected = try #require(line.keys.min()) + #require(line.keys.max())
        #expect(abs(middle - expected) <= 2)
    }
}
