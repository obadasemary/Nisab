import CoreGraphics
import Testing
@testable import Nisab

@Suite struct CardColumnsLayoutTests {
    private func frames(_ columns: [CardColumn], width: CGFloat, stacks: Bool = false, fold: ClosedRange<CGFloat>? = nil) -> [CGRect] {
        CardColumnsLayout.frames(columns: columns, width: width, stacks: stacks, fold: fold) { index, _ in CGFloat(index + 1) * 10 }
    }

    @Test func narrowKeepsSourceOrder() {
        #expect(frames([.full, .leading, .trailing], width: 639) == [
            CGRect(x: 0, y: 0, width: 639, height: 10),
            CGRect(x: 0, y: 26, width: 639, height: 20),
            CGRect(x: 0, y: 62, width: 639, height: 30),
        ])
    }

    @Test func wideUsesTwoColumnsAndFullCardsGoBelowBoth() {
        #expect(frames([.full, .leading, .trailing, .leading, .full], width: 816) == [
            CGRect(x: 0, y: 0, width: 816, height: 10),
            CGRect(x: 0, y: 26, width: 400, height: 20),
            CGRect(x: 416, y: 26, width: 400, height: 30),
            CGRect(x: 0, y: 62, width: 400, height: 40),
            CGRect(x: 0, y: 118, width: 816, height: 50),
        ])
    }

    @Test(arguments: [CardColumn.leading, .trailing])
    func loneColumnUsesFullWidth(column: CardColumn) {
        #expect(frames([column], width: 816) == [CGRect(x: 0, y: 0, width: 816, height: 10)])
    }

    @Test func loneColumnBetweenFullCardsUsesFullWidth() {
        #expect(frames([.full, .leading, .leading, .full], width: 816) == [
            CGRect(x: 0, y: 0, width: 816, height: 10),
            CGRect(x: 0, y: 26, width: 816, height: 20),
            CGRect(x: 0, y: 62, width: 816, height: 30),
            CGRect(x: 0, y: 108, width: 816, height: 40),
        ])
    }

    @Test func columnsStartAtTheMinimumWidth() {
        #expect(frames([.leading, .trailing], width: 640).map(\.width) == [312, 312])
    }

    @Test func duoPortraitKeepsOneColumn() {
        #expect(frames([.leading, .trailing], width: 637).map(\.width) == [637, 637])
    }

    @Test func duoLandscapeUsesTwoColumns() {
        #expect(frames([.leading, .trailing], width: 835).map(\.width) == [409.5, 409.5])
    }

    @Test func columnsMeetAtTheFold() {
        #expect(frames([.full, .leading, .trailing], width: 835, fold: 449...469) == [
            CGRect(x: 0, y: 0, width: 835, height: 10),
            CGRect(x: 0, y: 26, width: 449, height: 20),
            CGRect(x: 469, y: 26, width: 366, height: 30),
        ])
    }

    @Test func foldIsIgnoredInOneColumn() {
        #expect(frames([.leading, .trailing], width: 639, fold: 310...330).map(\.width) == [639, 639])
        #expect(frames([.leading, .trailing], width: 835, stacks: true, fold: 449...469).map(\.width) == [835, 835])
    }

    @Test func accessibilityTextStacks() {
        #expect(frames([.leading, .trailing], width: 816, stacks: true).map(\.width) == [816, 816])
    }

    @Test func noCards() {
        #expect(frames([], width: 816).isEmpty)
    }
}
