import NisabCore
import SwiftUI
import Testing
import UIKit
import WidgetKit
@testable import Nisab

@Suite @MainActor
struct PaperThemeTests {
    private nonisolated static let schemes = [ColorScheme.light, .dark]

    private static func style(_ surface: ThemeSurface) throws -> ThemeStyle {
        ThemeStyle(theme: try #require(Theme.paper), scheme: .light, isIncreasedContrast: false, surface: surface)
    }

    private static func pixels(
        _ fraction: Double, _ place: ThemeBarStyle.Place, _ scheme: ColorScheme, _ direction: LayoutDirection
    ) throws -> [[ThemeColor]] {
        let bar = ThemeBar(fraction: fraction, fill: .provider("claude"), place: place)
            .environment(\.theme, try #require(Theme.paper)).environment(\.colorScheme, scheme).environment(\.layoutDirection, direction)
        let renderer = ImageRenderer(content: bar)
        renderer.proposedSize = ProposedViewSize(width: 200, height: nil)
        let image = try #require(renderer.cgImage)
        var rows = Array(repeating: Array(repeating: ThemeColor.black, count: image.width), count: image.height)
        _ = try FollowRendering.count(image) { x, y, pixel in
            rows[y][x] = ThemeColor(UInt32(pixel[0]) << 16 | UInt32(pixel[1]) << 8 | UInt32(pixel[2]))
            return false
        }
        return rows
    }

    private static func isClose(_ first: ThemeColor, _ second: ThemeColor) -> Bool {
        max(abs(first.red - second.red), abs(first.green - second.green), abs(first.blue - second.blue)) < 0.03
    }

    @Test(arguments: ["en", "ar", "ja", "zh-Hans"])
    func lettersAreSerifOnlyWhereNisabDrawsThem(_ language: String) throws {
        let locale = Locale(identifier: language)
        #expect(try Self.style(.screen).design(for: locale) == .serif)
        #expect(try Self.style(.singleColor).design(for: locale) == .serif)
        #expect(try Self.style(.lockScreen).design(for: locale) == nil)
        #expect(try Self.style(.island).design(for: locale) == nil)
    }

    @Test(arguments: schemes, [LayoutDirection.leftToRight, .rightToLeft])
    func aBarEndsInAnInkEdge(_ scheme: ColorScheme, _ direction: LayoutDirection) throws {
        let palette = try #require(Theme.paper).palette(scheme)
        for place in ThemeBarStyle.Place.allCases {
            let rows = try Self.pixels(0.5, place, scheme, direction)
            let middle = direction == .leftToRight ? rows[rows.count / 2] : rows[rows.count / 2].reversed()
            #expect(Self.isClose(middle[50], palette.providers.claude), "\(place)")
            #expect(Self.isClose(middle[98], palette.text) && Self.isClose(middle[99], palette.text), "\(place)")
            #expect(Self.isClose(middle[150], palette.track), "\(place)")
        }
    }

    @Test(arguments: schemes)
    func anEmptyBarKeepsItsBox(_ scheme: ColorScheme) throws {
        let palette = try #require(Theme.paper).palette(scheme)
        let border = try #require(palette.trackBorder)
        #expect(border.contrast(with: palette.card) >= 3)
        for place in ThemeBarStyle.Place.allCases {
            let rows = try Self.pixels(0, place, scheme, .leftToRight)
            let middle = rows[rows.count / 2]
            #expect(Self.isClose(rows[0][100], border) && Self.isClose(rows[rows.count - 1][100], border), "\(place)")
            #expect(Self.isClose(middle[0], border) && Self.isClose(middle[199], border), "\(place)")
            #expect(Self.isClose(middle[100], palette.track), "\(place)")
        }
    }

    @Test(arguments: FollowSamples.languages, [WidgetFamily.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular])
    func aWidgetKeepsEveryTextOfClassic(_ language: String, _ family: WidgetFamily) throws {
        let snapshot = try #require(WidgetSamples.snapshot(at: WidgetTestData.now, usedPercent: 100))
        let size = switch family {
        case .systemSmall: CGSize(width: 155, height: 155)
        case .systemMedium: CGSize(width: 329, height: 155)
        case .systemLarge: CGSize(width: 329, height: 345)
        default: CGSize(width: 172, height: 76)
        }
        func drawn(_ theme: Theme) -> FollowRendering.Result {
            let content = WidgetContent(snapshot: snapshot, maximumProviderCount: family.providerCount(for: []), now: WidgetTestData.now)
            let view = WidgetFace(entry: WidgetReadingEntry(date: WidgetTestData.now, content: content), family: family)
                .frame(width: size.width, height: size.height)
                .widgetTheme(theme, isAccessory: family == .accessoryRectangular)
            return FollowRendering.measure(view, width: size.width, locale: FollowSamples.locale(language), size: .large)
        }
        let paper = drawn(try #require(Theme.paper)), classic = drawn(.classic)
        #expect(paper.texts >= classic.texts && paper.cut <= classic.cut, "\(paper), \(classic) in Classic")
    }

    @Test func theLockScreenWidgetBarLeavesRoomForArabicLetters() throws {
        #expect(try #require(Theme.paper).bar.height(.widgetRectangle) <= 4)
    }

    @Test func thePageAndTheCardsAreWarm() throws {
        let light = try #require(Theme.paper?.light)
        for color in [light.middleOfThePage, light.card] { #expect(color.red > color.blue) }
        #expect(light.card != light.middleOfThePage && light.border != nil)
    }
}
