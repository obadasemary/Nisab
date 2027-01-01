import Foundation
import SwiftUI
import Testing
@testable import Nisab

@Suite struct ThemeModelTests {
    private static let arabic = Locale(identifier: "ar_EG")
    private static let english = Locale(identifier: "en_US")

    private func style(
        _ theme: Theme, _ scheme: ColorScheme = .light, isIncreasedContrast: Bool = false, surface: ThemeSurface = .screen
    ) -> ThemeStyle {
        ThemeStyle(theme: theme, scheme: scheme, isIncreasedContrast: isIncreasedContrast, surface: surface)
    }

    @Test func classicComesFirstAndEveryThemeOnce() {
        #expect(Theme.registered.first == .classic)
        #expect(Set(Theme.registered.map(\.id)).count == Theme.registered.count)
        #expect(Theme.registered.allSatisfy { $0.id.theme == $0 })
    }

    @Test(arguments: [nil, "", "classic", "future-theme", "Classic"])
    func anUnknownNameIsClassic(_ name: String?) {
        #expect(Theme.saved(name) == .classic)
    }

    @Test(arguments: Theme.registered)
    func aNameReadsBack(_ theme: Theme) {
        #expect(Theme.saved(theme.savedName) == theme)
        #expect((theme.savedName == nil) == (theme.id == .classic))
    }

    @Test(arguments: ThemeFixtures.shown)
    func barsAreWholeAndFitTheirPlaces(_ theme: Theme) {
        for place in ThemeBarStyle.Place.allCases { #expect(theme.bar.height(place) >= 2) }
        #expect(theme.bar.height(.activity) >= theme.bar.height(.activityWeek))
        #expect(theme.palette(.dark).page.isEmpty == false)
        #expect(theme.palette(.dark).solidCard.opacity == 1)
    }

    @Test func aDarkOnlyThemeIsDarkInLight() {
        let theme = ThemeFixtures.outlines
        #expect(theme.isDarkOnly)
        #expect(theme.scheme(for: .light) == .dark)
        #expect(theme.palette(.light) == theme.dark)
        #expect(!Theme.classic.isDarkOnly)
    }

    @Test func classicUsesTheSystemColors() {
        let classic = style(.classic)
        #expect(classic.hasSystemSurfaces && classic.hasSystemMarks)
        #expect(classic.tint == nil && classic.border == nil && classic.toggleTint == nil)
        #expect(classic.provider("gemini") == .secondary)
        for provider in ProviderColors.known { #expect(classic.provider(provider) == ThemePalette.classic(provider)) }
        let corrected = style(.classic, isIncreasedContrast: true)
        #expect(corrected.hasSystemSurfaces && !corrected.hasSystemMarks)
    }

    @Test(arguments: ThemeFixtures.shown)
    func aSingleColorPlaceHasOneColor(_ theme: Theme) {
        let style = style(theme, .dark, surface: .singleColor)
        #expect(style.hasSystemSurfaces && style.hasSystemMarks)
        #expect(style.provider("claude") == .primary && style.provider("codex") == .primary)
        #expect(style.providerEnd("claude") == nil)
        #expect(style.good == .primary && style.warning == .primary)
    }

    @Test(arguments: ThemeFixtures.shown)
    func theIslandKeepsTheSystemLettersAndText(_ theme: Theme) {
        let style = style(theme, .dark, surface: .island)
        #expect(style.hasSystemMarks && style.design(for: Self.english) == nil)
        #expect(style.provider("claude") == theme.dark.providers.claude.color)
    }

    @Test func fixedWidthLettersAreNotUsedForArabic() {
        #expect(style(ThemeFixtures.cells).design(for: Self.english) == .monospaced)
        #expect(style(ThemeFixtures.cells).design(for: Self.arabic) == nil)
        #expect(style(ThemeFixtures.ruled).design(for: Self.arabic) == .serif)
        #expect(style(ThemeFixtures.gradient).design(for: Self.arabic) == .rounded)
    }

    @Test func aSeeThroughCardIsMixedWithThePage() {
        let half = ThemeColor(0xFFFFFF, opacity: 0.5).over(0x000000)
        #expect(abs(half.red - 0.5) < 0.001 && half.opacity == 1)
        #expect(ThemeColor.white.contrast(with: .black) == 21)
        #expect(ThemeFixtures.gradient.light?.textOnTint == .white)
        #expect(ThemeFixtures.gradient.dark.textOnTint == .black)
    }
}

private extension ThemePalette {
    static func classic(_ provider: String) -> Color { ProviderStyle.accent(provider) }
}
