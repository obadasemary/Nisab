import Foundation
import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct SolarizedThemeTests {
    private nonisolated static let schemes = [ColorScheme.light, .dark]

    private func solarized() throws -> Theme { try #require(Theme.solarized) }

    private func colors(_ bar: ThemeBar, _ direction: LayoutDirection) throws -> [[ThemeColor]] {
        let view = bar.environment(\.theme, try solarized()).environment(\.colorScheme, .light).environment(\.layoutDirection, direction)
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(width: 200, height: nil)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        var rows = Array(repeating: Array(repeating: ThemeColor.black, count: image.width), count: image.height)
        _ = try FollowRendering.count(image) { x, y, pixel in
            rows[y][x] = ThemeColor(UInt32(pixel[0]) << 16 | UInt32(pixel[1]) << 8 | UInt32(pixel[2]))
            return false
        }
        return direction == .leftToRight ? rows : rows.map { $0.reversed() }
    }

    private func isClose(_ first: ThemeColor, _ second: ThemeColor) -> Bool {
        max(abs(first.red - second.red), abs(first.green - second.green), abs(first.blue - second.blue)) < 0.04
    }

    @Test func itKeepsTheBaseColorsOfSolarized() throws {
        let theme = try solarized()
        let (light, dark) = (theme.palette(.light), theme.palette(.dark))
        #expect(light.page == [0xEEE8D5] && light.card == 0xFDF6E3 && light.text == 0x073642)
        #expect(dark.page == [0x002B36] && dark.card == 0x073642 && dark.text == 0xEEE8D5 && dark.secondary == 0x93A1A1)
    }

    @Test(arguments: ThemeBarStyle.Place.allCases, [LayoutDirection.leftToRight, .rightToLeft])
    func barsAreFlatAndNearlySquare(_ place: ThemeBarStyle.Place, _ direction: LayoutDirection) throws {
        let palette = try solarized().palette(.light)
        let rows = try colors(ThemeBar(fraction: 0.5, fill: .provider("claude"), place: place), direction)
        for row in [try #require(rows.first), try #require(rows.last)] {
            #expect(row[6..<194].allSatisfy { isClose($0, palette.providers.claude) })
            #expect(row[202..<394].allSatisfy { isClose($0, palette.track) })
        }
    }

    @Test(arguments: schemes)
    func everyBarStandsOutFromItsTrack(_ scheme: ColorScheme) throws {
        let palette = try solarized().palette(scheme)
        let fills = [
            ("old", palette.secondary), ("good", palette.good), ("warning", palette.warning), ("critical", palette.critical), ("tint", palette.tint)
        ]
        for (name, color) in fills {
            #expect(color.contrast(with: palette.track) >= 3, "\(name)")
        }
    }

    @Test(arguments: [(ColorScheme.light, false), (.light, true), (.dark, true)])
    func aTintedButtonCanBeRead(_ scheme: ColorScheme, _ isIncreasedContrast: Bool) throws {
        let palette = try solarized().palette(scheme, isIncreasedContrast: isIncreasedContrast)
        let fill = palette.tint.opacity(scheme == .dark ? 0.26 : 0.18).over(palette.page[0])
        #expect(palette.tint.contrast(with: fill) >= 4.5)
    }

    @Test func theLicenseOfSolarizedIsInTheApp() throws {
        let url = try #require(Bundle.main.url(forResource: "SolarizedLicense", withExtension: "txt"))
        let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
        #expect(lines.first?.contains("Solarized") == true)
        #expect(lines.contains("Copyright (c) 2011 Ethan Schoonover"))
        #expect(lines.contains { $0.hasPrefix("The above copyright notice and this permission notice shall be included") })
        #expect(lines.contains { $0.hasPrefix("THE SOFTWARE IS PROVIDED \"AS IS\"") })
    }
}
