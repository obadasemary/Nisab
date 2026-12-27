import CoreGraphics
import Testing
@testable import Nisab

@Suite struct PaneWidthsTests {
    @Test(arguments: [(640, 319), (669, 334), (681, 340), (720, 340), (744, 340), (867, 340), (1366, 340)] as [(CGFloat, CGFloat)])
    func listTakesHalfUpToItsMaximum(available: CGFloat, expected: CGFloat) {
        #expect(PaneWidths.list(available: available, isAccessibilitySize: false) == expected)
    }

    @Test(arguments: [0, 475, 639] as [CGFloat])
    func narrowRegularWidthShowsOneColumn(available: CGFloat) {
        #expect(PaneWidths.list(available: available, isAccessibilitySize: false) == nil)
    }

    @Test func accessibilityTextNeedsMoreRoom() {
        #expect(PaneWidths.list(available: 669, isAccessibilitySize: true) == nil)
        #expect(PaneWidths.list(available: 719, isAccessibilitySize: true) == nil)
        #expect(PaneWidths.list(available: 720, isAccessibilitySize: true) == 380)
        #expect(PaneWidths.list(available: 867, isAccessibilitySize: true) == 380)
    }

    @Test(arguments: [false, true])
    func paneEndsAtAnActiveFold(isAccessibilitySize: Bool) {
        #expect(PaneWidths.list(available: 867, isAccessibilitySize: isAccessibilitySize, fold: 465...485) == 465)
        #expect(PaneWidths.list(available: 867, isAccessibilitySize: isAccessibilitySize, fold: 382...402) == 382)
    }

    @Test func foldIsIgnoredInOneColumn() {
        #expect(PaneWidths.list(available: 475, isAccessibilitySize: false, fold: 228...248) == nil)
        #expect(PaneWidths.list(available: 669, isAccessibilitySize: true, fold: 325...345) == nil)
    }
}

@Suite struct FoldTests {
    @Test func aFoldThatRunsDownTheScreenSplitsItsWidth() {
        #expect(Fold.range(of: [CGRect(x: 465, y: -24, width: 20, height: 669)], width: 867) == 465...485)
    }

    @Test func aFoldThatRunsAcrossTheScreenDoesNot() {
        #expect(Fold.range(of: [CGRect(x: 0, y: 465, width: 669, height: 20)], width: 669) == nil)
    }

    @Test(arguments: [CGRect(x: -10, y: 0, width: 20, height: 669), CGRect(x: 460, y: 0, width: 20, height: 669)])
    func aFoldAtTheEdgeOfTheWindowLeavesOnePart(frame: CGRect) {
        #expect(Fold.range(of: [frame], width: 475) == nil)
    }

    @Test func noFold() {
        #expect(Fold.range(of: [], width: 867) == nil)
    }
}
