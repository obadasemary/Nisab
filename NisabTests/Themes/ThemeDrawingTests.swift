import NisabCore
import SwiftUI
import Testing
import UIKit
import WidgetKit
@testable import Nisab

@Suite(.serialized) @MainActor
struct ThemeDrawingTests {
    private nonisolated static let themes = ThemeFixtures.shown
    private nonisolated static let languages = ["en", "ar", "de"]

    private static func card(_ provider: String = "claude") -> some View {
        let rows = [
            WindowRow(label: "Session", usedPercent: 100, countdown: "resets in 23h 59m"), WindowRow(label: "Weekly", usedPercent: 41, countdown: nil)
        ]
        return ProviderCardSummary(model: ProviderCardModel(title: "Antigravity", plan: "Sample plan", rows: rows), provider: provider)
            .themeCard(isPadded: false)
    }

    private static func cells(_ state: FollowState, _ place: FollowPlace) -> FollowLockScreenView {
        FollowLockScreenView(state: state, isStale: false, isSample: false, place: place)
    }

    @Test(arguments: themes, languages)
    func aLimitsCardFitsEveryWidthAndTextSize(_ theme: Theme, _ language: String) {
        for size in [DynamicTypeSize.large, .xxxLarge, .accessibility5] {
            for width in [288.0, 361, 526] {
                let view = Self.card().themeText().environment(\.theme, theme)
                let result = FollowRendering.measure(view, width: width, locale: FollowSamples.locale(language), size: size)
                #expect(result.size.width <= width && result.cut == 0, "\(size), \(width) wide: \(result)")
            }
        }
    }

    @Test(arguments: themes, languages)
    func theLockScreenActivityFits(_ theme: Theme, _ language: String) {
        for count in 1...5 {
            let state = FollowSamples.state(Array([FollowSamples.Kind.runOut, .weeklyUsedUp, .old, .current, .days].prefix(count)), week: .current)
            for size in [DynamicTypeSize.large, FollowLockScreenView.maximumTextSize(providers: count)] {
                let view = Self.cells(state, .lockScreen).lockScreenText().environment(\.theme, theme)
                let plain = Self.cells(state, .lockScreen)
                let result = FollowRendering.measure(view, width: 371, locale: FollowSamples.locale(language), size: size)
                let classic = FollowRendering.measure(plain, width: 371, locale: FollowSamples.locale(language), size: size)
                #expect(result.size.height <= 160 && result.size.width <= 371, "\(count) at \(size): \(result)")
                #expect(result.cut <= classic.cut, "\(count) at \(size): \(result.cut) cut, \(classic.cut) in Classic")
            }
        }
    }

    @Test(arguments: themes, FollowSamples.languages)
    func nothingIsCutByTheIsland(_ theme: Theme, _ language: String) throws {
        for kinds in [[FollowSamples.Kind.current, .current, .current], [.runOut, .weeklyUsedUp, .days, .old, .current]] {
            let state = FollowSamples.state(kinds, week: .current)
            for size in [DynamicTypeSize.large, FollowLockScreenView.maximumTextSize(providers: kinds.count)] {
                let view = Self.cells(state, .expanded).islandTheme(theme)
                #expect(try FollowRendering.pixelsCutByTheIsland(view, locale: FollowSamples.locale(language), size: size) == 0, "\(kinds.count) at \(size)")
            }
        }
    }

    @Test(arguments: themes, [WidgetFamily.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    func aWidgetShowsAsMuchAsInClassic(_ theme: Theme, _ family: WidgetFamily) throws {
        let snapshot = try #require(WidgetSamples.snapshot(at: WidgetTestData.now, usedPercent: 100))
        let (width, height): (CGFloat, CGFloat) = switch family {
        case .systemSmall: (155, 155)
        case .systemMedium: (329, 155)
        case .systemLarge: (329, 345)
        default: (172, 76)
        }
        func texts(_ theme: Theme) -> FollowRendering.Result {
            let content = WidgetContent(snapshot: snapshot, maximumProviderCount: family.maximumProviderCount, now: WidgetTestData.now)
            let view = WidgetFace(entry: WidgetReadingEntry(date: WidgetTestData.now, content: content), family: family)
                .frame(width: width, height: height)
                .widgetTheme(theme, isAccessory: family == .accessoryRectangular)
            return FollowRendering.measure(view, width: width, locale: FollowSamples.english, size: .large)
        }
        let themed = texts(theme), classic = texts(.classic)
        #expect(themed.texts > 0)
        #expect(themed.cut <= classic.cut, "\(themed.cut) cut, \(classic.cut) in Classic")
    }

    @Test(arguments: themes, [0.0, 0.01, 0.5, 1])
    func aBarIsFilledFromTheStart(_ theme: Theme, _ fraction: Double) throws {
        let style = ThemeStyle(theme: theme, scheme: .dark, isIncreasedContrast: false, surface: .screen)
        let fill = Color(red: 1, green: 0, blue: 1)
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            for place in ThemeBarStyle.Place.allCases {
                let bar = ThemeBar(fraction: fraction, fill: .state(fill), place: place)
                    .environment(\.theme, theme).environment(\.colorScheme, .dark).environment(\.layoutDirection, direction)
                let renderer = ImageRenderer(content: bar)
                renderer.proposedSize = ProposedViewSize(width: 200, height: nil)
                let image = try #require(renderer.cgImage)
                #expect(image.width == 200 && image.height == Int(style.theme.bar.height(place)))
                var columns: Set<Int> = []
                _ = try FollowRendering.count(image) { x, _, pixel in
                    if pixel[0] > 200, pixel[1] < 60, pixel[2] > 200 { columns.insert(x) }
                    return false
                }
                if fraction == 0, case .endDot = theme.bar.shape {} else if fraction == 0 { #expect(columns.isEmpty) }
                if fraction == 0.5 {
                    let middle = try #require(columns.max()) - 100
                    if direction == .leftToRight { #expect(abs(middle) <= 8, "\(place)") }
                    if direction == .rightToLeft { #expect(try abs(#require(columns.min()) - 100) <= 8, "\(place)") }
                }
                if fraction == 1 {
                    let end = direction == .leftToRight ? try #require(columns.max()) - 100 : try 100 - #require(columns.min())
                    #expect(end > 90, "\(place)")
                }
            }
        }
    }
}
