import Foundation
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
        (.accessoryCircular, 3),
        (.accessoryRectangular, 3)
    ])
    func familyLimits(family: WidgetFamily, expected: Int) {
        #expect(family.maximumProviderCount == expected)
    }

    @Test(arguments: [
        (WidgetFamily.systemSmall, 1),
        (.systemMedium, 3),
        (.systemLarge, 6),
        (.systemExtraLarge, 6),
        (.accessoryCircular, 1),
        (.accessoryRectangular, 1)
    ])
    func aWidgetNobodySetUpKeepsItsProviders(family: WidgetFamily, expected: Int) throws {
        #expect(family.providerCount(for: []) == expected)
        let snapshot = try #require(WidgetSamples.snapshot(at: WidgetTestData.now))
        let content = WidgetContent(snapshot: snapshot, maximumProviderCount: family.providerCount(for: []), now: WidgetTestData.now)
        #expect(content.providers.map(\.identifier) == Array(snapshot.providers.map(\.provider).prefix(expected)))
    }

    @Test(arguments: [WidgetFamily.accessoryCircular, .accessoryRectangular])
    func theLockScreenKeepsThreeChosenProvidersInOrder(family: WidgetFamily) {
        let selected = ["kiro", "cursor", "codex", "claude"]
        let content = WidgetContent(
            snapshot: WidgetSamples.snapshot(at: WidgetTestData.now), providerIdentifiers: selected,
            maximumProviderCount: family.providerCount(for: selected), now: WidgetTestData.now
        )
        #expect(content.providers.map(\.identifier) == ["kiro", "cursor", "codex"])
    }

    @Test func theSettingsAllowAsManyProvidersAsTheWidgetShows() throws {
        let plugIns = try #require(Bundle.main.builtInPlugInsURL)
        let file = plugIns.appending(path: "NisabWidgets.appex/Metadata.appintents/extract.actionsdata")
        let sizes = try #require(try Self.sizes(in: JSONSerialization.jsonObject(with: Data(contentsOf: file))))
        for (name, family) in [
            ("systemSmall", WidgetFamily.systemSmall), ("systemMedium", .systemMedium), ("systemLarge", .systemLarge),
            ("systemExtraLarge", .systemExtraLarge), ("accessoryCircular", .accessoryCircular), ("accessoryRectangular", .accessoryRectangular)
        ] {
            let size = try #require(sizes[name] as? [String: Int])
            #expect(size["min"] == 0)
            #expect(size["max"] == family.maximumProviderCount, "\(name)")
        }
    }

    private static func sizes(in value: Any) -> [String: Any]? {
        if let values = value as? [String: Any] {
            if let sizes = (values["collectionSizes"] as? [String: Any])?["sizes"] as? [String: Any] { return sizes }
            return values.values.lazy.compactMap { sizes(in: $0) }.first
        }
        return (value as? [Any])?.lazy.compactMap { sizes(in: $0) }.first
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
