import Charts
import SwiftUI
import Testing
import UIKit
@testable import Nisab

@Suite(.serialized) @MainActor
struct TerminalThemeTests {
    private nonisolated static let schemes = [ColorScheme.light, .dark]
    private nonisolated static let directions = [LayoutDirection.leftToRight, .rightToLeft]
    private nonisolated static let widgetPlaces = [ThemeBarStyle.Place.widget, .widgetRectangle]

    private func terminal() throws -> Theme { try #require(Theme.terminal) }

    private func design(_ language: String, _ surface: ThemeSurface) throws -> Font.Design? {
        ThemeStyle(theme: try terminal(), scheme: .light, isIncreasedContrast: false, surface: surface).design(for: Locale(identifier: language))
    }

    private func line(_ view: some View, size: CGSize, isVertical: Bool = false) throws -> [ThemeColor] {
        let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        var colors = Array(repeating: ThemeColor.black, count: isVertical ? image.height : image.width)
        _ = try FollowRendering.count(image) { x, y, pixel in
            guard isVertical ? x == image.width / 2 : y == image.height / 2 else { return false }
            colors[isVertical ? y : x] = ThemeColor(UInt32(pixel[0]) << 16 | UInt32(pixel[1]) << 8 | UInt32(pixel[2]))
            return false
        }
        return colors
    }

    private func bar(
        _ fraction: Double, _ place: ThemeBarStyle.Place, _ scheme: ColorScheme, _ direction: LayoutDirection = .leftToRight, width: CGFloat
    ) throws -> [ThemeColor] {
        let theme = try terminal()
        let view = ThemeBar(fraction: fraction, fill: .provider("claude"), place: place)
            .environment(\.theme, theme).environment(\.colorScheme, scheme).environment(\.layoutDirection, direction)
            .background(.white)
        return try line(view, size: CGSize(width: width, height: theme.bar.height(place)))
    }

    private func runs(_ color: ThemeColor, in line: [ThemeColor]) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        for index in line.indices where isClose(line[index], color) {
            if let last = runs.last, last.upperBound == index {
                runs[runs.count - 1] = last.lowerBound..<index + 1
            } else {
                runs.append(index..<index + 1)
            }
        }
        return runs
    }

    private func isClose(_ first: ThemeColor, _ second: ThemeColor) -> Bool {
        max(abs(first.red - second.red), abs(first.green - second.green), abs(first.blue - second.blue)) < 0.03
    }

    @Test(arguments: ["en", "de", "ja", "zh-Hans"])
    func lettersHaveAFixedWidthWhereNisabDrawsThem(_ language: String) throws {
        #expect(try design(language, .screen) == .monospaced && design(language, .singleColor) == .monospaced)
        #expect(try design(language, .lockScreen) == nil && design(language, .island) == nil)
    }

    @Test(arguments: ["ar", "ar_EG", "ar_SA"], [ThemeSurface.screen, .singleColor, .lockScreen, .island])
    func arabicKeepsTheSystemsLetters(_ language: String, _ surface: ThemeSurface) throws {
        #expect(try design(language, surface) == nil)
    }

    @Test(arguments: schemes)
    func aBarIsARowOfEqualBlocks(_ scheme: ColorScheme) throws {
        let track = try terminal().palette(scheme).track
        for place in [ThemeBarStyle.Place.limit, .share] {
            let blocks = try runs(track, in: bar(0, place, scheme, width: 238))
            #expect(blocks.count == 24 && blocks.allSatisfy { $0.count == 16 }, "\(place): \(blocks)")
        }
        for place in Self.widgetPlaces {
            let blocks = try runs(track, in: bar(0, place, scheme, width: 112.5))
            #expect(blocks.count == 12 && blocks.allSatisfy { $0.count == 16 }, "\(place): \(blocks)")
        }
    }

    @Test(arguments: schemes, directions)
    func aHalfUsedLimitFillsHalfOfTheBlocksFromTheStart(_ scheme: ColorScheme, _ direction: LayoutDirection) throws {
        let palette = try terminal().palette(scheme)
        let drawn = try bar(0.5, .limit, scheme, direction, width: 238)
        let used = runs(palette.providers.claude, in: drawn), free = runs(palette.track, in: drawn)
        #expect(used.count == 12 && free.count == 12)
        let lastUsed = try #require(used.last), lastFree = try #require(free.last)
        #expect((lastUsed.upperBound < lastFree.lowerBound) == (direction == .leftToRight))
    }

    @Test(arguments: schemes)
    func aColumnIsAStackOfRowsFromTheBottom(_ scheme: ColorScheme) throws {
        let theme = try terminal()
        let cells = try #require(theme.chart.cells)
        let color = theme.palette(scheme).providers.cursor
        let chart = Chart {
            BarMark(x: .value("Day", "1"), y: .value("Cost", 1)).foregroundStyle(color.color).themeColumn(theme)
        }
        .themeCells(theme.chart)
        .chartYScale(domain: 0...1).chartXAxis(.hidden).chartYAxis(.hidden)
        .background(.white)
        let rows = try runs(color, in: line(chart, size: CGSize(width: 60, height: 70), isVertical: true))
        #expect(rows.count == 10 && rows.allSatisfy { $0.count == Int(cells.height * 2) }, "\(rows)")
        #expect(rows.last?.upperBound == 140)
        #expect(zip(rows, rows.dropFirst()).allSatisfy { $1.lowerBound - $0.upperBound == Int(cells.gap * 2) })
    }

    @Test(arguments: schemes)
    func cardsAreOutlinedAndStandOffThePage(_ scheme: ColorScheme) throws {
        let theme = try terminal(), palette = theme.palette(scheme)
        let border = try #require(palette.border)
        #expect(theme.card == ThemeCardStyle(radius: 6))
        #expect(palette.card != palette.middleOfThePage)
        #expect(border.contrast(with: palette.card) > palette.middleOfThePage.contrast(with: palette.card))
    }

    @Test func itHasLightAndDarkAndIsSavedByName() throws {
        let theme = try terminal()
        #expect(!theme.isDarkOnly && !theme.usesSystemColors)
        #expect(Theme.saved("terminal") == theme)
    }
}
