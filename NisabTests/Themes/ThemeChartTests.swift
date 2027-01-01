import SwiftUI
import Testing
@testable import Nisab

@Suite struct ThemeChartTests {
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
}
