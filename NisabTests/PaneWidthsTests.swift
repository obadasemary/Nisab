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
}
