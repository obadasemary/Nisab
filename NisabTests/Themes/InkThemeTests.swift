import SwiftUI
import Testing
@testable import Nisab

@Suite(.serialized) @MainActor
struct InkThemeTests {
    private nonisolated static let schemes = [ColorScheme.light, .dark]
    private nonisolated static let directions = [LayoutDirection.leftToRight, .rightToLeft]

    private func ink() throws -> Theme { try #require(Theme.ink) }

    private func bar(
        _ fraction: Double, _ place: ThemeBarStyle.Place = .limit, _ scheme: ColorScheme, _ direction: LayoutDirection, surface: ThemeSurface = .screen
    ) throws -> CGImage {
        let view = ThemeBar(fraction: fraction, fill: .provider("claude"), place: place)
            .environment(\.theme, try ink()).environment(\.themeSurface, surface)
            .environment(\.colorScheme, scheme).environment(\.layoutDirection, direction)
        let renderer = ImageRenderer(content: view)
        renderer.proposedSize = ProposedViewSize(width: 200, height: nil)
        return try #require(renderer.cgImage)
    }

    private func columns(_ color: ThemeColor, in image: CGImage) throws -> Set<Int> {
        let wanted = [color.red, color.green, color.blue].map { Int(($0 * 255).rounded()) }
        var found: Set<Int> = []
        _ = try FollowRendering.count(image) { x, _, pixel in
            if (0..<3).allSatisfy({ abs(Int(pixel[$0]) - wanted[$0]) <= 3 }) { found.insert(x) }
            return false
        }
        return found
    }

    @Test(arguments: schemes, directions)
    func onlyTheEndOfABarHasTheProvidersColor(_ scheme: ColorScheme, _ direction: LayoutDirection) throws {
        let palette = try ink().palette(scheme)
        for place in ThemeBarStyle.Place.allCases {
            let image = try bar(0.5, place, scheme, direction)
            let dot = try columns(palette.providers.claude, in: image), line = try columns(palette.text, in: image)
            let first = try #require(dot.min()), last = try #require(dot.max()), height = Int(try ink().bar.height(place))
            #expect(dot.count <= height, "\(place): \(dot.count)")
            #expect(line.count > 80, "\(place): \(line.count)")
            #expect(first > 85 && last < 115, "\(place)")
        }
    }

    @Test(arguments: schemes, directions)
    func theDotIsWholeWhenNothingOrEverythingIsUsed(_ scheme: ColorScheme, _ direction: LayoutDirection) throws {
        let claude = try ink().palette(scheme).providers.claude
        let middle = try columns(claude, in: bar(0.5, .limit, scheme, direction)).count
        for fraction in [0.0, 1] {
            let dot = try columns(claude, in: bar(fraction, .limit, scheme, direction))
            let isAtTheLeft = (fraction == 0) == (direction == .leftToRight)
            #expect(abs(dot.count - middle) <= 1, "\(fraction): \(dot.count), \(middle) in the middle")
            let first = try #require(dot.min()), last = try #require(dot.max())
            #expect(isAtTheLeft ? last < 10 : first > 189, "\(fraction)")
        }
    }

    @Test func theIslandHasAWhiteLineAndAColoredDot() throws {
        let image = try bar(0.5, .activity, .dark, .leftToRight, surface: .island)
        let line = try columns(.white, in: image), dot = try columns(ink().dark.providers.claude, in: image)
        #expect(line.count > 80)
        #expect(!dot.isEmpty)
    }

    @Test(arguments: schemes)
    func nothingButTheProvidersAndStatesHasAColor(_ scheme: ColorScheme) throws {
        let palette = try ink().palette(scheme)
        for color in palette.page + [palette.card, palette.text, palette.secondary, palette.track, palette.tint, try #require(palette.border)] {
            let parts = [color.red, color.green, color.blue]
            let highest = try #require(parts.max()), lowest = try #require(parts.min())
            #expect(highest - lowest < 0.04)
        }
        #expect(palette.tint == palette.text)
        #expect(palette.page == [palette.card])
    }

    @Test func sectionsAreSeparatedByLinesInsteadOfCards() throws {
        let card = try ink().card
        #expect(!card.isFilled && card.radius == 0)
        #expect(card.padding.leading < ThemeCardStyle(radius: 0).padding.leading)
    }

    @Test func itHasLightAndDarkAndTheSystemsLetters() throws {
        let ink = try ink()
        #expect(!ink.isDarkOnly && !ink.usesSystemColors)
        #expect(ink.letters == ThemeLetters())
        #expect(Theme.saved("ink") == ink)
    }
}
