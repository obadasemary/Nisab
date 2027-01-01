import SwiftUI
import Testing
@testable import Nisab

@Suite @MainActor
struct SandThemeTests {
    struct Place: Sendable, CustomTestStringConvertible {
        let scheme: ColorScheme
        let surface: ThemeSurface
        let isIncreasedContrast: Bool

        var testDescription: String { "\(scheme), \(surface)\(isIncreasedContrast ? ", increased contrast" : "")" }

        static let all: [Self] = [false, true].flatMap { isIncreasedContrast in
            [(ColorScheme.light, ThemeSurface.screen), (.dark, .screen), (.light, .lockScreen), (.dark, .lockScreen), (.dark, .island)].map {
                Self(scheme: $0, surface: $1, isIncreasedContrast: isIncreasedContrast)
            }
        }
    }

    private nonisolated static let providers = ProviderColors.known + ["gemini"]

    private func sand() throws -> Theme { try #require(Theme.sand) }

    private func halfFilled(_ fill: ThemeBar.Fill, _ bar: ThemeBarStyle.Place, in place: Place) throws -> (filled: ThemeColor, track: ThemeColor) {
        let theme = try sand()
        let card = place.surface == .island ? ThemeColor.black : theme.palette(place.scheme).solidCard
        let view = ThemeBar(fraction: 0.5, fill: fill, place: bar)
            .environment(\.theme, theme)
            .environment(\.themeSurface, place.surface)
            .environment(\.themeContrast, place.isIncreasedContrast ? .increased : .standard)
            .environment(\.colorScheme, place.scheme)
            .frame(width: 200)
            .background(card.color)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let image = try #require(renderer.cgImage)
        let row = image.height / 2
        var colors: [Int: ThemeColor] = [:]
        _ = try FollowRendering.count(image) { x, y, pixel in
            if y == row, x == image.width / 4 || x == image.width * 3 / 4 {
                colors[x] = ThemeColor(UInt32(pixel[0]) << 16 | UInt32(pixel[1]) << 8 | UInt32(pixel[2]))
            }
            return false
        }
        return (try #require(colors[image.width / 4]), try #require(colors[image.width * 3 / 4]))
    }

    @Test(arguments: providers, Place.all)
    func theFilledPartStandsOutFromItsTrack(_ provider: String, _ place: Place) throws {
        for bar in ThemeBarStyle.Place.allCases {
            let drawn = try halfFilled(.provider(provider), bar, in: place)
            let contrast = drawn.filled.contrast(with: drawn.track)
            #expect(contrast >= 3, "\(bar): \(contrast)")
        }
    }

    @Test(arguments: Place.all)
    func everyProviderHasATrackInItsOwnColor(_ place: Place) throws {
        let tracks = try Self.providers.map { try halfFilled(.provider($0), .limit, in: place).track }
        for (index, track) in tracks.enumerated() {
            #expect(!tracks.dropFirst(index + 1).contains(track), "\(Self.providers[index])")
        }
    }

    @Test(arguments: Place.all)
    func anOldReadingStandsOutFromItsTrack(_ place: Place) throws {
        for bar in ThemeBarStyle.Place.allCases {
            let drawn = try halfFilled(.old, bar, in: place)
            let contrast = drawn.filled.contrast(with: drawn.track)
            #expect(contrast >= 3, "\(bar): \(contrast)")
        }
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func theBudgetBarStandsOutFromItsTrack(_ scheme: ColorScheme) throws {
        let palette = try sand().palette(scheme)
        for (name, color) in [("good", palette.good), ("warning", palette.warning), ("critical", palette.critical), ("tint", palette.tint)] {
            #expect(color.contrast(with: palette.track) >= 3, "\(name)")
        }
    }

    @Test func lettersAreRoundInArabicToo() throws {
        let theme = try sand()
        for language in ["en", "ar"] {
            #expect(theme.letters.design(for: FollowSamples.locale(language)) == .rounded)
        }
    }

    @Test func itHasALightAndADarkLook() throws {
        let theme = try sand()
        #expect(!theme.isDarkOnly)
        #expect(theme.palette(.light) != theme.palette(.dark))
    }
}
