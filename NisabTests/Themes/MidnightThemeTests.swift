import NisabCore
import SwiftUI
import Testing
import UIKit
import WidgetKit
@testable import Nisab

@Suite(.serialized) @MainActor
struct MidnightThemeTests {
    private let theme: Theme

    init() throws {
        theme = try #require(Theme.midnight)
    }

    @Test func everySurfaceIsPureBlack() {
        #expect(theme.isDarkOnly)
        #expect(theme.dark.page == [.black])
        #expect(theme.dark.solidCard == .black && theme.dark.track == .black)
        #expect(!theme.card.isFilled)
    }

    @Test(arguments: [false, true])
    func lightModeUsesTheSamePalette(_ isIncreasedContrast: Bool) {
        #expect(theme.palette(.light, isIncreasedContrast: isIncreasedContrast) == theme.palette(.dark, isIncreasedContrast: isIncreasedContrast))
    }

    @Test(arguments: [WidgetFamily.systemSmall, .systemMedium, .systemLarge])
    func aWidgetLooksTheSameInLightMode(_ family: WidgetFamily) throws {
        let content = try content(family)
        func picture(_ scheme: ColorScheme) throws -> CGImage {
            let view = WidgetFace(entry: WidgetReadingEntry(date: WidgetTestData.now, content: content), family: family)
                .frame(width: 338, height: 354)
                .background { WidgetPage() }
                .widgetTheme(theme, isAccessory: false)
            return try image(view, scheme)
        }
        try expectTheSame(picture(.light), picture(.dark))
    }

    @Test func theLockScreenActivityLooksTheSameInLightMode() throws {
        let state = FollowSamples.state([.current, .runOut, .shouldBeBack], week: .current)
        func picture(_ scheme: ColorScheme) throws -> CGImage {
            let view = FollowLockScreenView(state: state, isStale: false, isSample: false, place: .lockScreen)
                .frame(width: 371)
                .lockScreenCard()
                .lockScreenTheme(theme)
            return try image(view, scheme)
        }
        try expectTheSame(picture(.light), picture(.dark))
    }

    @Test(arguments: [WidgetFamily.systemMedium, .systemLarge, .accessoryRectangular])
    func aWidgetKeepsEveryTextOfClassic(_ family: WidgetFamily) throws {
        let content = try content(family)
        let size = switch family {
        case .systemMedium: CGSize(width: 329, height: 155)
        case .systemLarge: CGSize(width: 329, height: 345)
        default: CGSize(width: 172, height: 76)
        }
        func texts(_ theme: Theme) -> Int {
            let view = WidgetFace(entry: WidgetReadingEntry(date: WidgetTestData.now, content: content), family: family)
                .frame(width: size.width, height: size.height)
                .widgetTheme(theme, isAccessory: family == .accessoryRectangular)
            return FollowRendering.measure(view, width: size.width, locale: DisplayLocale.current, size: .large).texts
        }
        #expect(texts(theme) == texts(.classic))
    }

    @Test func aSheetIsDarkInLightMode() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let store = ThemeStore(defaults: nil, themes: [.classic, theme])
        let window = UIWindow(windowScene: scene)
        defer {
            window.isHidden = true
            window.windowScene = nil
        }
        window.overrideUserInterfaceStyle = .light
        store.apply(theme)
        let screen = UIHostingController(rootView: ScreenWithSheet().appTheme(store))
        window.rootViewController = screen
        window.makeKeyAndVisible()
        try await wait { screen.presentedViewController?.traitCollection.userInterfaceStyle == .dark }
        #expect(screen.presentedViewController?.traitCollection.userInterfaceStyle == .dark)
        #expect(screen.traitCollection.userInterfaceStyle == .dark)
    }

    private func content(_ family: WidgetFamily) throws -> WidgetContent {
        let snapshot = try #require(WidgetSamples.snapshot(at: WidgetTestData.now))
        return WidgetContent(snapshot: snapshot, maximumProviderCount: family.providerCount(for: []), now: WidgetTestData.now)
    }

    private func image(_ view: some View, _ scheme: ColorScheme) throws -> CGImage {
        try #require(ImageRenderer(content: view.displayEnvironment().environment(\.colorScheme, scheme)).cgImage)
    }

    private func expectTheSame(_ light: CGImage, _ dark: CGImage) throws {
        #expect(UIImage(cgImage: light).pngData() == UIImage(cgImage: dark).pngData())
        let black = try FollowRendering.count(light) { _, _, pixel in pixel[0] < 4 && pixel[1] < 4 && pixel[2] < 4 && pixel[3] == 255 }
        #expect(black > light.width * light.height / 2)
    }

    private func wait(until condition: () -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(8)
        while !condition(), ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(50)) }
    }
}

private struct ScreenWithSheet: View {
    var body: some View {
        Text(verbatim: "Screen").sheet(isPresented: .constant(true)) { Text(verbatim: "Sheet").sheetTheme() }
    }
}
