import NisabCore
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite(.serialized, .endsAHang) @MainActor
struct ThemePageTests {
    @Test(arguments: ["en", "ar", "de"], [DynamicTypeSize.large, .accessibility5])
    func everyThemeIsOfferedInFull(_ language: String, _ size: DynamicTypeSize) async throws {
        let screen = try ThemeScreenHost(language: language, size: size)
        defer { screen.close() }
        let names = ["themePreview", "themeIsland"] + ThemeFixtures.shown.map { "theme-\($0.id.rawValue)" }
        let found = try await screen.framesWhileScrolling(names)
        for name in names {
            let frame = try #require(found[name], "\(name) is missing")
            #expect(frame.minX >= 0 && frame.maxX <= screen.window.bounds.width, "\(name) is cut")
        }
        let heights = names.filter { $0.hasPrefix("theme-") }.compactMap { found[$0]?.height }
        let difference = try #require(heights.max()) - #require(heights.min())
        #expect(difference < 1, "choices are \(heights) high")
    }

    @Test func onlyThemesOfThisBuildAreOffered() async throws {
        let screen = try ThemeScreenHost(themes: [.classic, ThemeFixtures.ruled])
        defer { screen.close() }
        #expect(await screen.element("theme-paper") != nil)
        #expect(await screen.element("theme-classic") != nil)
        #expect(ScreenElements.first("theme-ink", in: screen.window) == nil)
    }

    @Test func voiceOverReadsEachThemeAndTheChosenOne() async throws {
        let screen = try ThemeScreenHost()
        defer { screen.close() }
        let classic = try #require(await screen.element("theme-classic"))
        let lines = try #require(await screen.element("theme-ink"))
        #expect(classic.accessibilityLabel == "Classic" && lines.accessibilityLabel == "Ink")
        #expect(classic.accessibilityTraits.contains([.button, .selected]))
        #expect(lines.accessibilityTraits.contains(.button) && !lines.accessibilityTraits.contains(.selected))
        #expect(lines.accessibilityHint?.isEmpty == false)
        #expect(await screen.element("themePreview")?.accessibilityLabel == "Preview of the theme")
    }

    @Test func tappingAppliesTheThemeAndStaysOnThePage() async throws {
        let screen = try ThemeScreenHost()
        defer { screen.close() }
        for name in ["ink", "midnight", "classic"] {
            let theme = try #require(ThemeFixtures.named(name))
            let choice = try #require(await screen.element("theme-\(name)"))
            #expect(choice.accessibilityActivate())
            try await screen.wait { screen.themes.theme == theme }
            #expect(screen.themes.theme == theme)
            try await screen.wait { ScreenElements.first("theme-\(name)", in: screen.window)?.accessibilityTraits.contains(.selected) == true }
            #expect(ScreenElements.first("theme-\(name)", in: screen.window)?.accessibilityTraits.contains(.selected) == true)
            try await screen.wait { (screen.window.rootViewController?.overrideUserInterfaceStyle == .dark) == theme.isDarkOnly }
            #expect(screen.pages == 2, "applying \(name) left the page")
        }
    }

    @Test(arguments: [true, false])
    func thePageSaysWhenAThemeIsDarkOnly(_ hasIsland: Bool) async throws {
        for theme in ThemeFixtures.shown {
            let screen = try ThemeScreenHost(hasIsland: hasIsland)
            defer { screen.close() }
            screen.themes.apply(theme)
            #expect(try await screen.framesWhileScrolling(["themeUse"]).count == 1)
            let text = try #require(ScreenElements.first("themeUse", in: screen.window)?.accessibilityLabel)
            let places = hasIsland ? "the widgets, the Lock Screen and the Dynamic Island" : "the widgets and the Lock Screen"
            let light = theme.isDarkOnly ? "Dark only." : "Light or Dark follows your \(hasIsland ? "iPhone" : "device")."
            let english = "Used in the app, \(places). \(light)"
            let expected = String(localized: String.LocalizationValue(english), locale: DisplayLocale.current)
            #expect(text.hasPrefix(expected), "\(theme.id.rawValue): \(text)")
        }
    }
}

@MainActor
final class ThemeScreenHost {
    let themes: ThemeStore
    let window: UIWindow

    init(themes: [Theme] = ThemeFixtures.shown, language: String = "en", size: DynamicTypeSize = .large, hasIsland: Bool = true) throws {
        try #require(ScreenElements.prepare())
        let store = ThemeStore(defaults: nil, themes: themes)
        self.themes = store
        let follow = FollowController(client: FakeActivityClient(), store: FollowStore(defaults: nil), isSample: false) { "A" }
        let page = NavigationStack(path: .constant(["theme"])) {
            Form { Text(verbatim: "Settings").themeRows() }
                .themeScreen()
                .navigationDestination(for: String.self) { _ in ThemeView(follow: follow, hasIsland: hasIsland) }
        }
        .dynamicTypeSize(size)
        .appTheme(store)
        .displayEnvironment(locale: FollowSamples.locale(language))
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: page)
        window.makeKeyAndVisible()
    }

    var pages: Int { navigation(in: window.rootViewController)?.viewControllers.count ?? 0 }

    private func navigation(in controller: UIViewController?) -> UINavigationController? {
        guard let controller else { return nil }
        return controller as? UINavigationController ?? controller.children.lazy.compactMap { self.navigation(in: $0) }.first
    }

    func wait(until condition: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(4)
        while !condition(), ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(50)) }
    }

    func element(_ identifier: String) async -> NSObject? {
        try? await wait { ScreenElements.first(identifier, in: window)?.accessibilityFrame.isEmpty == false }
        return ScreenElements.first(identifier, in: window)
    }

    func framesWhileScrolling(_ names: [String]) async throws -> [String: CGRect] {
        _ = await element("themePreview")
        let list = try #require(ScreenElements.all(in: window).compactMap { $0 as? UICollectionView }.last)
        var found: [String: CGRect] = [:]
        for pause in [120, 300, 800] where found.count < names.count {
            list.setContentOffset(CGPoint(x: 0, y: -list.adjustedContentInset.top), animated: false)
            for _ in 0..<60 {
                try await Task.sleep(for: .milliseconds(pause))
                for name in names where found[name] == nil {
                    if let element = ScreenElements.first(name, in: window), !element.accessibilityFrame.isEmpty { found[name] = element.accessibilityFrame }
                }
                let end = list.contentSize.height + list.adjustedContentInset.bottom - list.bounds.height
                guard found.count < names.count, list.contentOffset.y < end - 1 else { break }
                list.setContentOffset(CGPoint(x: 0, y: min(list.contentOffset.y + 400, end)), animated: false)
            }
        }
        return found
    }

    func close() {
        window.isHidden = true
        window.windowScene = nil
    }
}
