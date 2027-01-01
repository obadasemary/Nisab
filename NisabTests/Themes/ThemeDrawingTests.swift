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

    @Test(arguments: themes, ["en", "ar"])
    func theActivityKeepsTheLayoutAndColumnsOfClassic(_ theme: Theme, _ language: String) {
        let locale = FollowSamples.locale(language)
        for (count, layout) in (1...5).flatMap({ count in FollowLook.Layout.allCases.map { (count, $0) } }) {
            let rows = zip(FollowSamples.providers, [FollowSamples.Kind.current, .old, .weeklyUsedUp, .runOut, .days]).prefix(count)
                .map { FollowSamples.row($1, provider: $0, week: .current) }
            let state = FollowState(rows: rows, preparedAt: FollowSamples.evening, look: FollowLook(layout: layout))
            for size in [DynamicTypeSize.large, FollowLockScreenView.maximumTextSize(providers: count)] {
                let lockScreen = Self.cells(state, .lockScreen), expanded = Self.cells(state, .expanded)
                let pairs = [
                    (FollowRendering.textFrames(lockScreen.lockScreenTheme(theme), locale: locale, size: size),
                     FollowRendering.textFrames(lockScreen.lockScreenTheme(.classic), locale: locale, size: size)),
                    (FollowRendering.textFrames(expanded.islandText().islandTheme(theme), locale: locale, size: size),
                     FollowRendering.textFrames(expanded.islandText().islandTheme(.classic), locale: locale, size: size)),
                ]
                for (themed, classic) in pairs {
                    #expect(!classic.isEmpty)
                    #expect(themed == classic, "\(count) in \(layout) at \(size)")
                }
            }
        }
    }

    @Test(arguments: themes, [ColorScheme.light, .dark])
    func theLockScreenActivityBringsTheCardItsTextIsMadeFor(_ theme: Theme, _ scheme: ColorScheme) throws {
        let view = Color.clear.frame(width: 60, height: 40).lockScreenTheme(theme).environment(\.colorScheme, scheme)
        let image = try #require(ImageRenderer(content: view).cgImage)
        let card = theme.palette(theme.scheme(for: scheme)).solidCard
        let expected = [card.red, card.green, card.blue].map { Int(($0 * 255).rounded()) }
        let filled = try FollowRendering.count(image) { _, _, pixel in
            pixel[3] == 255 && zip(0..<3, expected).allSatisfy { abs(Int(pixel[$0]) - $1) <= 2 }
        }
        #expect(theme.usesSystemColors ? filled == 0 : filled >= 2_100, "\(filled)")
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
        let sizes: [CGSize] = switch family {
        case .systemSmall: [CGSize(width: 155, height: 155), CGSize(width: 170, height: 170)]
        case .systemMedium: [CGSize(width: 329, height: 155), CGSize(width: 364, height: 170)]
        case .systemLarge: [CGSize(width: 329, height: 345), CGSize(width: 364, height: 382)]
        default: [CGSize(width: 160, height: 72), CGSize(width: 172, height: 76)]
        }
        func measured(_ theme: Theme, _ size: CGSize, _ locale: Locale, isTinted: Bool = false) -> FollowRendering.Result {
            let content = WidgetContent(snapshot: snapshot, maximumProviderCount: family.providerCount(for: []), now: WidgetTestData.now, locale: locale)
            let view = WidgetFace(entry: WidgetReadingEntry(date: WidgetTestData.now, content: content), family: family)
                .frame(width: size.width, height: size.height)
                .widgetTheme(theme, isAccessory: isTinted || family == .accessoryRectangular)
                .typesettingLanguage(locale.language)
            return FollowRendering.measure(view, width: size.width, locale: locale, size: .large)
        }
        for language in FollowSamples.languages {
            for size in sizes {
                let locale = FollowSamples.locale(language)
                let classic = measured(.classic, size, locale)
                for isTinted in [false, true] {
                    let themed = measured(theme, size, locale, isTinted: isTinted)
                    let place = "\(language), \(size.width) wide, \(isTinted ? "tinted" : "full color")"
                    #expect(themed.texts > 0)
                    #expect(themed.texts >= classic.texts, "\(place): \(themed.texts) texts, \(classic.texts) in Classic")
                    #expect(themed.cut <= classic.cut, "\(place): \(themed.cut) cut, \(classic.cut) in Classic")
                }
            }
        }
    }

    @Test(arguments: FollowSamples.languages, [1, 2, 3])
    func aMediumWidgetKeepsItsTextWithLargeNumbers(_ language: String, _ count: Int) throws {
        let locale = FollowSamples.locale(language)
        for used in [32, 100] {
            let snapshot = try #require(WidgetSamples.snapshot(at: WidgetTestData.now, usedPercent: used))
            let content = WidgetContent(
                snapshot: snapshot, providerIdentifiers: Array(["codex", "claude", "cursor"].prefix(count)), maximumProviderCount: 3, now: WidgetTestData.now,
                locale: locale
            )
            for size in [CGSize(width: 329, height: 155), CGSize(width: 338, height: 158), CGSize(width: 364, height: 170)] {
                let view = WidgetFace(entry: WidgetReadingEntry(date: WidgetTestData.now, content: content), family: .systemMedium)
                    .frame(width: size.width, height: size.height)
                    .widgetTheme(ThemeFixtures.outlines, isAccessory: false)
                let result = FollowRendering.measure(view, width: size.width, locale: locale, size: .large)
                #expect(result.texts == 7 * count, "\(used)%, \(size.width) wide: \(result)")
                #expect(result.cut == 0, "\(used)%, \(size.width) wide: \(result)")
            }
        }
    }

    private static func step(_ bar: ThemeBarStyle, _ height: CGFloat) -> CGFloat {
        guard case let .cells(count, _) = bar.shape else { return max(height, 8) }
        return max(200 / CGFloat(max(count / 2, 1)), 8)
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
                let height = theme.bar.height(place)
                #expect(image.width == 200 && abs(CGFloat(image.height) - height) < 1)
                var columns: Set<Int> = []
                _ = try FollowRendering.count(image) { x, _, pixel in
                    if pixel[0] > 200, pixel[1] < 60, pixel[2] > 200 { columns.insert(x) }
                    return false
                }
                if fraction == 0, case .endDot = theme.bar.shape {} else if fraction == 0 { #expect(columns.isEmpty) }
                if fraction == 0.5 {
                    let end = direction == .leftToRight ? try #require(columns.max()) : try #require(columns.min())
                    #expect(abs(CGFloat(end) - 100) <= Self.step(theme.bar, height), "\(place)")
                }
                if fraction == 1 {
                    let end = direction == .leftToRight ? try #require(columns.max()) - 100 : try 100 - #require(columns.min())
                    #expect(end > 90, "\(place)")
                }
            }
        }
    }
}
