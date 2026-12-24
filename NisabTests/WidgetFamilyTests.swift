import NisabCore
import Testing
import WidgetKit
@testable import Nisab

@Suite struct WidgetFamilyTests {
    @Test(arguments: [
        (WidgetFamily.systemSmall, 1),
        (.systemMedium, 3),
        (.systemLarge, 6),
        (.systemExtraLarge, 6),
        (.accessoryCircular, 1),
        (.accessoryRectangular, 1)
    ])
    func familyLimits(family: WidgetFamily, expected: Int) {
        #expect(family.maximumProviderCount == expected)
    }

    @Test(arguments: [
        (WidgetFamily.systemSmall, false),
        (.systemMedium, false),
        (.systemLarge, false),
        (.systemExtraLarge, true),
        (.accessoryCircular, false),
        (.accessoryRectangular, false)
    ])
    func onlyExtraLargeShowsDetails(family: WidgetFamily, expected: Bool) {
        #expect(family.showsDetails == expected)
    }

    @Test func largeKeepsSixChosenProvidersInOrder() throws {
        let snapshot = try #require(WidgetSamples.snapshot(at: WidgetTestData.now))
        let selected = ["kiro", "cursor", "codex", "copilot", "claude", "gemini", "seventh"]
        let large = WidgetContent(
            snapshot: snapshot, providerIdentifiers: selected,
            maximumProviderCount: WidgetFamily.systemLarge.maximumProviderCount, now: WidgetTestData.now
        )
        #expect(large.providers.map(\.identifier) == Array(selected.prefix(6)))
        let medium = WidgetContent(
            snapshot: snapshot, providerIdentifiers: selected,
            maximumProviderCount: WidgetFamily.systemMedium.maximumProviderCount, now: WidgetTestData.now
        )
        #expect(medium.providers.map(\.identifier) == Array(selected.prefix(3)))
    }
}
