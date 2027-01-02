import NisabCore
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite(.serialized, .endsAHang) @MainActor
struct FollowLookPageTests {
    private static let islandOnly = ["lookCompact", "lookBesideOne", "followOldReading", "previewPlace"]
    private static let everywhere = ["lookPreview", "previewCount", "lookShows", "lookLayout", "resetLook"]

    @Test(arguments: [
        (UIUserInterfaceIdiom.phone, 62.0, true), (.phone, 59, true), (.phone, 50, false), (.phone, 47, false), (.phone, 20, false), (.pad, 62, false), (.pad, 24, false)
    ])
    func theIslandIsFoundByItsInset(_ idiom: UIUserInterfaceIdiom, _ inset: Double, _ hasIsland: Bool) {
        #expect(DeviceIsland.isPresent(on: idiom, largestInset: inset) == hasIsland)
    }

    @Test func thePreviewStartsWithTheFollowedProviders() {
        #expect(FollowPreview.providers(for: FollowChoice(["codex", "copilot"])) == ["codex", "copilot", "claude", "cursor", "gemini"])
        #expect(FollowPreview.providers(for: FollowChoice([])).count == 5)
        #expect(FollowLookSample(following: FollowChoice(["codex", "copilot"])).count == 2)
        #expect(FollowLookSample(following: FollowChoice([])).count == 1)
    }

    @Test func thePreviewTurnsToWhatTheChoiceChanges() {
        var sample = FollowLookSample(following: FollowChoice(["a", "b", "c", "d", "e"]))
        sample.show(.everything)
        #expect(sample.count == 5)
        sample.show(.rows)
        #expect(sample.count == 3)
        sample.show(.oldReading)
        #expect(sample.count == 1)
        #expect(sample.isOld)
        sample.show(.oneProvider)
        #expect(!sample.isOld)
        sample.show(.oldReading)
        sample.choose(2)
        #expect(sample.count == 2)
        #expect(!sample.isOld)
    }

    @Test func thePreviewShowsBothLimitsForEveryProvider() {
        let state = FollowPreview.state(FollowChoice([]), count: 5, settings: FollowSettings(), now: FollowSamples.evening)
        #expect(state.rows.count == 5)
        #expect(state.rows.allSatisfy { state.shows(of: $0, isStale: false) == .both })
    }

    @Test func thePreviewCarriesTheSettings() {
        let settings = FollowSettings(oldReadingShows: .readingTime, look: FollowLook(shows: .week, compact: .rings))
        func state(_ count: Int, isOld: Bool = false) -> FollowState {
            FollowPreview.state(FollowChoice([]), count: count, isOld: isOld, settings: settings, now: FollowSamples.evening)
        }
        #expect(state(2).look == settings.look)
        #expect(state(1).oldReadingShows == .readingTime)
        #expect(state(2).oldReadingShows == .resetTimer)
        #expect(FollowModel(state(1, isOld: true), isStale: false, locale: FollowSamples.english).isOld)
        #expect(!FollowModel(state(5), isStale: false, locale: FollowSamples.english).isOld)
        #expect(state(5).rows.count == 5)
    }

    @Test(arguments: [(true, DynamicTypeSize.large), (true, .accessibility5), (false, .large), (false, .accessibility5)], ["en", "ar", "de"])
    func thePageShowsOnlyWhatTheDeviceHas(_ device: (Bool, DynamicTypeSize), _ language: String) async throws {
        let (hasIsland, size) = device
        let screen = try FollowLookScreen(hasIsland: hasIsland, language: language, size: size)
        defer { screen.close() }
        let found = try await screen.identifiersWhileScrolling(
            lookingFor: Self.everywhere + Self.islandOnly, expecting: Self.everywhere + (hasIsland ? Self.islandOnly : [])
        )
        for identifier in Self.everywhere { #expect(found.contains(identifier), "\(identifier) is missing") }
        for identifier in Self.islandOnly { #expect(found.contains(identifier) == hasIsland, "\(identifier)") }
    }

    @Test(arguments: [DynamicTypeSize.large, .accessibility5])
    func eachSettingIsOneRowWithItsChoice(_ size: DynamicTypeSize) async throws {
        let screen = try FollowLookScreen(settings: FollowSettings(look: FollowLook(shows: .week)), size: size)
        defer { screen.close() }
        try await screen.scroll(to: "lookShows")
        let row = try #require(await screen.element("lookShows"))
        let spoken = [row.accessibilityLabel, row.accessibilityValue].compactMap(\.self).joined(separator: ", ")
        #expect(spoken == "Limits, Weekly only")
    }

    @Test func voiceOverReadsThePreviewAsOneElement() async throws {
        let screen = try FollowLookScreen(providers: ["claude", "codex"])
        defer { screen.close() }
        let preview = try #require(await screen.element("lookPreview"))
        #expect(preview.accessibilityLabel == "Preview")
        #expect(preview.accessibilityValue?.contains("Claude, Session 62% used") == true)
        #expect(preview.accessibilityValue?.contains("Codex") == true)
        await screen.follow.change(FollowSettings(look: FollowLook(shows: .week))).value
        try await screen.wait { ScreenElements.first("lookPreview", in: screen.window)?.accessibilityValue?.contains("62%") == false }
        #expect(await screen.element("lookPreview")?.accessibilityValue?.contains("Weekly 41% used") == true)
    }

    @Test func resetBringsTheDefaultsBack() async throws {
        let changed = FollowSettings(announce: .notification, oldReadingShows: .readingTime, look: FollowLook(shows: .week, layout: .columns))
        let screen = try FollowLookScreen(settings: changed)
        defer { screen.close() }
        try await screen.scrollToTheEnd()
        let button = try #require(await screen.element("resetLook"))
        #expect(!button.accessibilityTraits.contains(.notEnabled))
        #expect(button.accessibilityActivate())
        try await screen.wait { screen.follow.settings == FollowSettings(announce: .notification) }
        #expect(screen.follow.settings == FollowSettings(announce: .notification))
        try await screen.wait { ScreenElements.first("resetLook", in: screen.window)?.accessibilityTraits.contains(.notEnabled) == true }
        #expect(await screen.element("resetLook")?.accessibilityTraits.contains(.notEnabled) == true)
    }

    @Test(arguments: ["en", "ar", "de"], [1, 3, 5])
    func thePreviewFitsNarrowPhones(_ language: String, _ count: Int) {
        for shows in FollowLook.Shows.allCases {
            let settings = FollowSettings(look: FollowLook(shows: shows))
            let preview = FollowPreview(state: FollowPreview.state(FollowChoice([]), count: count, settings: settings, now: FollowSamples.evening))
            for width in [343.0, 361] {
                for view in [AnyView(preview.expanded), AnyView(preview.lockScreen)] {
                    let result = FollowRendering.measure(view, width: width, locale: FollowSamples.locale(language), size: .large)
                    #expect(result.size.width <= width && result.cut == 0, "\(shows), \(width): \(result)")
                }
            }
        }
    }

    private nonisolated static let directory = ProcessInfo.processInfo.environment["NISAB_FOLLOW_LOOK_DIR"]

    struct Picture: Sendable, CustomTestStringConvertible {
        let name: String
        var hasIsland = true
        var settings = FollowSettings()
        var size = DynamicTypeSize.large
        var isScrolled = false
        var testDescription: String { name }

        static let all = [
            Self(name: "1-default"),
            Self(name: "2-default-end", isScrolled: true),
            Self(name: "3-changed", settings: FollowSettings(look: FollowLook(shows: .week, compact: .rings, layout: .columns))),
            Self(name: "4-changed-end", settings: FollowSettings(oldReadingShows: .readingTime, look: FollowLook(besideOne: .nothing)), isScrolled: true),
            Self(name: "5-no-island", hasIsland: false),
            Self(name: "6-largest-text", size: .accessibility5),
            Self(name: "7-largest-text-end", size: .accessibility5, isScrolled: true)
        ]
    }

    @Test(.enabled(if: directory != nil), arguments: ["en", "ar"], Picture.all)
    func writesThePageWhenAsked(_ language: String, _ picture: Picture) async throws {
        let directory = URL(fileURLWithPath: try #require(Self.directory), isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let screen = try FollowLookScreen(
            providers: ["claude", "codex", "cursor"], hasIsland: picture.hasIsland, settings: picture.settings, language: language, size: picture.size
        )
        defer { screen.close() }
        _ = await screen.element("lookPreview")
        if picture.isScrolled { try await screen.scrollToTheEnd() }
        for style in [UIUserInterfaceStyle.light, .dark] {
            try #require(try await screen.picture(style))
                .write(to: directory.appending(path: "page-\(picture.name)-\(language)-\(style == .dark ? "dark" : "light").png"))
        }
    }
}

@MainActor
final class FollowLookScreen {
    let follow: FollowController
    let window: UIWindow

    init(
        providers: [String] = ["claude"], hasIsland: Bool = true, settings: FollowSettings = FollowSettings(), language: String = "en",
        size: DynamicTypeSize = .large
    ) throws {
        try #require(ScreenElements.prepare())
        let store = FollowStore(defaults: UserDefaults(suiteName: "FollowLookScreen-\(UUID())"))
        store.follow(FollowChoice(providers), account: "A")
        store.stop()
        store.settings = settings
        let follow = FollowController(client: FakeActivityClient(), store: store, isSample: false) { "A" }
        self.follow = follow
        let page = NavigationStack { FollowLookView(follow: follow, hasIsland: hasIsland) }
            .dynamicTypeSize(size)
            .displayEnvironment(locale: FollowSamples.locale(language))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: page)
        window.makeKeyAndVisible()
    }

    private var list: UICollectionView? {
        ScreenElements.all(in: window).compactMap { $0 as? UICollectionView }.first
    }

    func wait(until condition: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(4)
        while !condition(), ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(50)) }
    }

    func element(_ identifier: String) async -> NSObject? {
        try? await wait { ScreenElements.first(identifier, in: window)?.accessibilityFrame.isEmpty == false }
        return ScreenElements.first(identifier, in: window)
    }

    func identifiersWhileScrolling(lookingFor names: [String], expecting expected: [String]) async throws -> Set<String> {
        _ = await element("lookPreview")
        let list = try #require(list)
        var found: Set<String> = []
        for _ in 0..<4 {
            list.setContentOffset(CGPoint(x: 0, y: -list.adjustedContentInset.top), animated: false)
            for _ in 0..<40 {
                try await Task.sleep(for: .milliseconds(200))
                found.formUnion(names.filter { ScreenElements.first($0, in: window) != nil })
                let end = list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height
                guard list.contentOffset.y < end - 1 else { break }
                list.setContentOffset(CGPoint(x: 0, y: min(list.contentOffset.y + 300, end)), animated: false)
            }
            if found.isSuperset(of: expected) { break }
        }
        return found
    }

    func scroll(to identifier: String) async throws {
        _ = await element("lookPreview")
        let list = try #require(list)
        for _ in 0..<20 where ScreenElements.first(identifier, in: window) == nil {
            list.contentOffset.y += 200
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    func scrollToTheEnd() async throws {
        _ = await element("lookPreview")
        let list = try #require(list)
        for _ in 0..<6 {
            let end = list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height
            list.setContentOffset(CGPoint(x: 0, y: max(end, -list.adjustedContentInset.top)), animated: false)
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    func picture(_ style: UIUserInterfaceStyle) async throws -> Data? {
        window.overrideUserInterfaceStyle = style
        try await Task.sleep(for: .milliseconds(700))
        return UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }.pngData()
    }

    func close() {
        window.isHidden = true
        window.windowScene = nil
    }
}
