import NisabCore
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite(.serialized) @MainActor
struct ThemeControlsTests {
    private static let palettes = ThemeFixtures.shown.filter { !$0.usesSystemColors }

    @Test func theChosenSegmentFollowsTheThemeAndClassicGetsTheSystemControlBack() async throws {
        let defaults = try #require(UserDefaults(suiteName: "ThemeControlsTests"))
        defer { defaults.removePersistentDomain(forName: "ThemeControlsTests") }
        let screen = try ControlHost(CostPickers(preferences: CostPreferences(defaults: defaults)))
        defer { screen.close() }
        try await screen.wait { screen.segments.count == 2 }
        let before = screen.segments.map(Look.init)
        #expect(before.count == 2)
        for theme in Self.palettes {
            for scheme in theme.isDarkOnly ? [ColorScheme.dark] : [.light, .dark] {
                try await screen.show(theme, scheme)
                let palette = theme.palette(scheme)
                let expected = Look(selected: UIColor(palette.selectedSegment(scheme).color), text: UIColor(palette.text.color))
                try await screen.wait { screen.segments.map(Look.init) == [expected, expected] }
                #expect(screen.segments.map(Look.init) == [expected, expected], "\(theme.id.rawValue), \(scheme)")
            }
        }
        try await screen.show(.classic, .light)
        try await screen.wait { screen.segments.map(Look.init) == before }
        #expect(screen.segments.map(Look.init) == before)
    }

    @Test(arguments: ["en", "ar", "ja"], [DynamicTypeSize.large, .accessibility5])
    func aTimeIsShownInTheThemeColorOverTheSystemControl(_ language: String, _ size: DynamicTypeSize) async throws {
        let time = Date(timeIntervalSince1970: 1_798_790_400)
        let screen = try ControlHost(ThemeTimePicker(title: Text(verbatim: "From"), time: .constant(time)).padding(), language: language, size: size)
        defer { screen.close() }
        try await screen.show(ThemeFixtures.loud, .light)
        try await screen.wait { screen.timeControls.first?.frame.isEmpty == false }
        let control = try #require(screen.timeControls.first)
        #expect(screen.timeControls.count == 1 && control.isEnabled)
        let frame = control.convert(control.bounds, to: nil)
        #expect(screen.window.bounds.contains(frame))
        func themed() throws -> Int { try screen.count(in: frame) { $0 > 150 && $1 < 60 && $2 > 150 } }
        try await screen.wait { try themed() > 20 }
        let shown = try themed()
        #expect(shown > 20, "\(shown) pixels")
        let middle = CGPoint(x: frame.midX, y: frame.midY)
        let hit = try #require(screen.window.hitTest(middle, with: nil))
        #expect(sequence(first: hit, next: \.superview).contains { $0 === control } || hit.isDescendant(of: control))
    }

    @Test func aTintedButtonHasTheFillItsLabelIsCheckedOn() async throws {
        let button = Button {} label: { Color.clear.frame(width: 120, height: 40) }.buttonStyle(.bordered).themeButtonLabel()
        let screen = try ControlHost(button.frame(maxWidth: .infinity, maxHeight: .infinity).themeScreen())
        defer { screen.close() }
        for theme in Self.palettes where theme.palette(.dark).page.count == 1 {
            for scheme in theme.isDarkOnly ? [ColorScheme.dark] : [.light, .dark] {
                try await screen.show(theme, scheme)
                let fill = theme.palette(scheme).buttonFills(scheme)[0]
                let expected = [fill.red, fill.green, fill.blue].map { Int(($0 * 255).rounded()) }
                func color() throws -> [Int] { try screen.row(at: screen.window.bounds.midY + 10)[Int(screen.window.bounds.midX)] }
                func isExpected(_ shown: [Int]) -> Bool { zip(shown, expected).allSatisfy { abs($0 - $1) <= 4 } }
                try await screen.wait { isExpected(try color()) }
                let shown = try color()
                #expect(isExpected(shown), "\(theme.id.rawValue), \(scheme): \(shown), \(expected)")
            }
        }
    }

    @Test func classicKeepsTheSystemTime() async throws {
        let screen = try ControlHost(ThemeTimePicker(title: Text(verbatim: "From"), time: .constant(.now)))
        defer { screen.close() }
        try await screen.wait { !screen.timeControls.isEmpty }
        let control = try #require(screen.timeControls.first)
        #expect(sequence(first: control as UIView, next: \.superview).allSatisfy { $0.alpha == 1 })
    }

    @Test(arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func bothPanesShowOneGradient(_ direction: LayoutDirection) async throws {
        let size = CGSize(width: 1_024, height: 1_366)
        func pane() -> some View { ScrollView { Color.clear.frame(height: 20) }.themeScreen() }
        let follow = FollowController(client: FakeActivityClient(), store: FollowStore(defaults: nil), isSample: false) { "A" }
        let mode = DemoMode(live: try AppSession.demo(now: SurfaceScreen.now, follow: follow), router: AppRouter())
        let split = ProviderSplitView(title: "Limits", listWidth: 380, fold: nil, path: .constant([]), list: { pane() }, detail: { pane() })
            .environment(mode)
            .environment(\.layoutDirection, direction)
        let page = Color.clear.themeScreen().environment(\.layoutDirection, direction)
        let screen = try ControlHost(split, frame: size), whole = try ControlHost(page, frame: size)
        defer { screen.close(); whole.close() }
        let insets = UIEdgeInsets(top: 40, left: 60, bottom: 40, right: 80)
        for host in [screen, whole] { host.window.rootViewController?.additionalSafeAreaInsets = insets }
        func difference() throws -> Int {
            let safe = try #require(screen.window.rootViewController?.view.safeAreaInsets)
            let divider = Int(direction == .leftToRight ? safe.left + 380 : size.width - safe.right - 380)
            return zip(try screen.row(at: 900), try whole.row(at: 900)).enumerated().filter { abs($0.offset - divider) > 3 }
                .map { zip($0.element.0, $0.element.1).map { abs($0 - $1) }.max() ?? 0 }.max() ?? 255
        }
        for scheme in [ColorScheme.light, .dark, .light] {
            try await whole.show(ThemeFixtures.gradient, scheme)
            try await screen.show(ThemeFixtures.gradient, scheme)
            try await screen.wait { try difference() <= 3 }
            let row = try whole.row(at: 900)
            #expect(row.first != row.last)
            let shown = try difference()
            #expect(shown <= 3, "\(scheme)")
        }
    }
}

private struct Look: Equatable {
    let selected: UIColor?
    let text: UIColor?

    init(selected: UIColor?, text: UIColor?) { (self.selected, self.text) = (selected, text) }

    @MainActor init(_ control: UISegmentedControl) {
        self.init(selected: control.selectedSegmentTintColor, text: control.titleTextAttributes(for: .normal)?[.foregroundColor] as? UIColor)
    }
}

private struct Themed<Content: View>: View {
    let themes: ThemeStore
    let content: Content

    var body: some View { content.appTheme(themes) }
}

@MainActor
private final class ControlHost {
    private let themes = ThemeStore(defaults: nil, themes: ThemeFixtures.shown + [ThemeFixtures.loud])
    let window: UIWindow

    init(_ view: some View, language: String = "en", size: DynamicTypeSize = .large, frame: CGSize = CGSize(width: 402, height: 400)) throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        window = UIWindow(windowScene: scene)
        window.frame = CGRect(origin: .zero, size: frame)
        window.rootViewController = UIHostingController(
            rootView: Themed(themes: themes, content: view.dynamicTypeSize(size)).displayEnvironment(locale: FollowSamples.locale(language))
        )
        window.makeKeyAndVisible()
    }

    var segments: [UISegmentedControl] { controls(in: window) }
    var timeControls: [UIDatePicker] { controls(in: window) }

    private func controls<Control: UIView>(in view: UIView) -> [Control] {
        (view as? Control).map { [$0] } ?? view.subviews.flatMap { controls(in: $0) }
    }

    func show(_ theme: Theme, _ scheme: ColorScheme) async throws {
        themes.apply(theme)
        window.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
    }

    func wait(until condition: () throws -> Bool) async throws {
        let end = ContinuousClock.now + .seconds(5)
        while try !condition(), ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(50)) }
    }

    func count(in frame: CGRect, where matches: (Int, Int, Int) -> Bool) throws -> Int {
        try FollowRendering.count(try #require(picture().cropping(to: frame))) { _, _, pixel in matches(Int(pixel[0]), Int(pixel[1]), Int(pixel[2])) }
    }

    func row(at y: CGFloat) throws -> [[Int]] {
        let strip = try #require(picture().cropping(to: CGRect(x: 0, y: y, width: window.bounds.width, height: 1)))
        var colors: [[Int]] = []
        _ = try FollowRendering.count(strip) { _, _, pixel in
            colors.append((0..<3).map { Int(pixel[$0]) })
            return false
        }
        return colors
    }

    private func picture() throws -> CGImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.preferredRange = .standard
        return try #require(UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }.cgImage)
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
        window.windowScene = nil
    }
}
