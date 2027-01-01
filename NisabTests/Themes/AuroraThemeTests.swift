import NisabCore
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite @MainActor
struct AuroraThemeTests {
    private nonisolated static let schemes = [ColorScheme.light, .dark]
    private nonisolated static let pages = [
        CGSize(width: 402, height: 874), CGSize(width: 402, height: 1_900), CGSize(width: 1_366, height: 1_024), CGSize(width: 364, height: 170)
    ]

    private static func rows(_ view: some View, _ size: ProposedViewSize, _ scheme: ColorScheme, _ direction: LayoutDirection = .leftToRight) throws -> [[ThemeColor]] {
        let renderer = ImageRenderer(
            content: view.environment(\.theme, try #require(Theme.aurora)).environment(\.colorScheme, scheme).environment(\.layoutDirection, direction)
        )
        renderer.proposedSize = size
        let image = try #require(renderer.cgImage)
        var rows = Array(repeating: Array(repeating: ThemeColor.black, count: image.width), count: image.height)
        _ = try FollowRendering.count(image) { x, y, pixel in
            rows[y][x] = ThemeColor(UInt32(pixel[0]) << 16 | UInt32(pixel[1]) << 8 | UInt32(pixel[2]))
            return false
        }
        return rows
    }

    private static func isClose(_ first: ThemeColor, _ second: ThemeColor) -> Bool {
        max(abs(first.red - second.red), abs(first.green - second.green), abs(first.blue - second.blue)) < 0.04
    }

    private static func lowest(_ color: ThemeColor, _ below: [ThemeColor]) -> Double {
        below.map { color.contrast(with: $0) }.min() ?? 0
    }

    @Test(arguments: schemes, pages)
    func textCanBeReadOnEveryPartOfThePage(_ scheme: ColorScheme, _ size: CGSize) throws {
        let palette = try #require(Theme.aurora).palette(scheme)
        let page = try Self.rows(ThemePage(), ProposedViewSize(size), scheme).enumerated().flatMap { $0.offset.isMultiple(of: 4) ? $0.element : [] }
        #expect(page.contains { Self.isClose($0, palette.page[0]) } && page.contains { Self.isClose($0, palette.page[2]) })
        let cards = page.map { palette.card.over($0) }
        let everywhere = [("text", palette.text), ("secondary", palette.secondary), ("tint", palette.tint)]
        for (name, color) in everywhere { #expect(Self.lowest(color, page) >= 4.5, "\(name) on the page") }
        for (name, color) in everywhere + [("good", palette.good), ("warning", palette.warning), ("critical", palette.critical)] {
            #expect(Self.lowest(color, cards) >= 4.5, "\(name) on a card")
        }
        for name in ProviderColors.known + ["gemini"] {
            for shade in [palette.providers[name], try #require(palette.providerEnds)[name]] {
                #expect(Self.lowest(shade, cards) >= 3, "\(name) on a card")
            }
        }
    }

    @Test(arguments: schemes, [LayoutDirection.leftToRight, .rightToLeft])
    func aBarBlendsFromTheProviderColorToItsEnd(_ scheme: ColorScheme, _ direction: LayoutDirection) throws {
        let palette = try #require(Theme.aurora).palette(scheme)
        let ends = try #require(palette.providerEnds)
        for name in ProviderColors.known {
            for place in ThemeBarStyle.Place.allCases {
                let bar = ThemeBar(fraction: 0.5, fill: .provider(name), place: place)
                let drawn = try Self.rows(bar, ProposedViewSize(width: 200, height: nil), scheme, direction)
                let middle = direction == .leftToRight ? drawn[drawn.count / 2] : drawn[drawn.count / 2].reversed()
                #expect(Self.isClose(middle[2], palette.providers[name]), "\(name), \(place)")
                #expect(Self.isClose(middle[97], ends[name]), "\(name), \(place)")
                #expect(Self.isClose(middle[150], palette.track), "\(name), \(place)")
                #expect(Self.lowest(palette.track, Array(middle[2..<97])) >= 3, "\(name), \(place)")
            }
        }
    }

    @Test(arguments: schemes, pages)
    func thePageIsTheSameFromRightToLeft(_ scheme: ColorScheme, _ size: CGSize) throws {
        let part = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        for whole in [nil, part.insetBy(dx: -size.width / 2, dy: 0)] {
            let page = ThemePage().environment(\.themePageFrame, whole)
            let fromLeft = try Self.rows(page, ProposedViewSize(size), scheme), fromRight = try Self.rows(page, ProposedViewSize(size), scheme, .rightToLeft)
            let corners = [(0, 0), (0, fromLeft[0].count - 1), (fromLeft.count - 1, 0), (fromLeft.count - 1, fromLeft[0].count - 1)]
            #expect(!Self.isClose(fromLeft[0][0], fromLeft[fromLeft.count - 1][0]))
            for (y, x) in corners + [(fromLeft.count / 2, 0), (fromLeft.count / 2, fromLeft[0].count - 1)] {
                let (left, right) = (fromLeft[y][x], fromRight[y][x])
                #expect(max(abs(left.red - right.red), abs(left.green - right.green), abs(left.blue - right.blue)) < 0.01, "\(x), \(y)")
            }
        }
    }

    @Test(arguments: ["en", "ar", "ja", "zh-Hans"])
    func lettersAreRoundOnlyWhereNisabDrawsThem(_ language: String) throws {
        let theme = try #require(Theme.aurora), locale = Locale(identifier: language)
        for (surface, design) in [(ThemeSurface.screen, Font.Design?.some(.rounded)), (.singleColor, .rounded), (.lockScreen, nil), (.island, nil)] {
            #expect(ThemeStyle(theme: theme, scheme: .light, isIncreasedContrast: false, surface: surface).design(for: locale) == design)
        }
    }

    @Test func barsAreThickInTheAppAndLeaveRoomInWidgets() throws {
        let bar = try #require(Theme.aurora).bar
        #expect(bar.height(.limit) > Theme.classic.bar.height(.limit))
        #expect(bar.height(.widget) <= 7 && bar.height(.widgetRectangle) <= 4)
    }
}
