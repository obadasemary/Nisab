import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct VioletThemeTests {
    private nonisolated static let schemes = [ColorScheme.light, .dark]

    private static func violet() throws -> Theme { try #require(Theme.violet) }

    private static func pixels(_ view: some View, scheme: ColorScheme, width: CGFloat, scale: CGFloat) throws -> [[ThemeColor]] {
        let renderer = ImageRenderer(content: view.environment(\.theme, try violet()).environment(\.colorScheme, scheme))
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        var rows = Array(repeating: Array(repeating: ThemeColor.black, count: image.width), count: image.height)
        _ = try FollowRendering.count(image) { x, y, pixel in
            rows[y][x] = ThemeColor(UInt32(pixel[0]) << 16 | UInt32(pixel[1]) << 8 | UInt32(pixel[2]))
            return false
        }
        return rows
    }

    private static func isClose(_ first: ThemeColor, _ second: ThemeColor) -> Bool {
        max(abs(first.red - second.red), abs(first.green - second.green), abs(first.blue - second.blue)) < 0.015
    }

    @Test(arguments: schemes)
    func aCardHasAFineLineAndSmallCorners(_ scheme: ColorScheme) throws {
        let palette = try Self.violet().palette(scheme)
        let border = try #require(palette.border)
        let card = Color.clear.frame(height: 60).themeCard().background(palette.middleOfThePage.color)
        let rows = try Self.pixels(card, scheme: scheme, width: 200, scale: 2)
        let middle = rows[rows.count / 2]
        #expect(Self.isClose(middle[0], border) && Self.isClose(middle[1], border))
        #expect(Self.isClose(middle[3], palette.card))
        #expect(Self.isClose(rows[0][200], border) && Self.isClose(rows[3][200], palette.card))
        #expect(Self.isClose(rows[0][0], palette.middleOfThePage))
        #expect(Self.isClose(rows[0][40], border))
    }

    @Test(arguments: schemes, [LayoutDirection.leftToRight, .rightToLeft])
    func aBarIsASlimCapsuleOnAPlainTrack(_ scheme: ColorScheme, _ direction: LayoutDirection) throws {
        let palette = try Self.violet().palette(scheme)
        for place in ThemeBarStyle.Place.allCases {
            let bar = ThemeBar(fraction: 0.5, fill: .provider("claude"), place: place)
                .environment(\.layoutDirection, direction).background(palette.card.color)
            let rows = try Self.pixels(bar, scheme: scheme, width: 200, scale: 4).map { direction == .leftToRight ? $0 : $0.reversed() }
            let middle = rows[rows.count / 2]
            #expect(Self.isClose(middle[200], palette.providers.claude), "\(place)")
            #expect(Self.isClose(middle[600], palette.track), "\(place)")
            #expect(Self.isClose(rows[0][0], palette.card) && Self.isClose(rows[0][799], palette.card), "\(place)")
            #expect(Self.isClose(rows[0][399], palette.track), "\(place)")
        }
    }

    @Test func barsInTheAppAreSlimmerThanInClassic() throws {
        let bar = try Self.violet().bar
        for place in [ThemeBarStyle.Place.limit, .share] { #expect(bar.height(place) < Theme.classic.bar.height(place)) }
        for place in ThemeBarStyle.Place.allCases { #expect(bar.height(place) <= Theme.classic.bar.height(place), "\(place)") }
        #expect(!bar.hasTicks)
    }

    @Test(arguments: schemes)
    func theBudgetBarStandsOutFromItsTrack(_ scheme: ColorScheme) throws {
        let palette = try Self.violet().palette(scheme)
        for (name, color) in [("good", palette.good), ("warning", palette.warning), ("critical", palette.critical), ("old", palette.secondary)] {
            #expect(color.contrast(with: palette.track) >= 3, "\(name)")
        }
    }

    @Test(arguments: schemes)
    func violetIsTheAccentAndNoProviderHasIt(_ scheme: ColorScheme) throws {
        let palette = try Self.violet().palette(scheme)
        #expect(palette.tint.blue > palette.tint.red && palette.tint.red > palette.tint.green)
        for name in ProviderColors.known {
            let color = palette.providers[name]
            #expect(!(color.blue > color.red && color.red > color.green), "\(name)")
        }
    }

    @Test(arguments: FollowSamples.languages)
    func lettersAreTheSystemsInEveryLanguage(_ language: String) throws {
        let letters = try Self.violet().letters
        #expect(letters.design(for: FollowSamples.locale(language)) == nil && !letters.hasLargeThinNumbers)
    }

    @Test func itHasALightAndADarkLook() throws {
        let theme = try Self.violet()
        #expect(!theme.isDarkOnly)
        #expect(theme.palette(.light) != theme.palette(.dark))
    }
}
