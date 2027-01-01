import NisabCore
import SwiftUI

enum ThemeSurface: Sendable { case screen, lockScreen, island, singleColor }

extension EnvironmentValues {
    @Entry var theme = Theme.classic
    @Entry var themeSurface = ThemeSurface.screen
    @Entry var themeContrast: ColorSchemeContrast?
    @Entry var themePageFrame: CGRect?

    var themeStyle: ThemeStyle {
        ThemeStyle(
            theme: theme, scheme: surfaceScheme, isIncreasedContrast: (themeContrast ?? colorSchemeContrast) == .increased, surface: themeSurface
        )
    }

    private var surfaceScheme: ColorScheme { themeSurface == .island ? .dark : theme.scheme(for: colorScheme) }
}

struct ThemeSecondary: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> AnyShapeStyle { environment.themeStyle.secondary }
}

extension ShapeStyle where Self == ThemeSecondary {
    static var themeSecondary: ThemeSecondary { ThemeSecondary() }
}

struct ThemeStyle: Equatable {
    let theme: Theme
    let scheme: ColorScheme
    let isIncreasedContrast: Bool
    let surface: ThemeSurface

    var palette: ThemePalette { theme.palette(scheme, isIncreasedContrast: isIncreasedContrast) }

    private var isClassicAsToday: Bool { theme.usesSystemColors && !isIncreasedContrast }

    private var usesSystemText: Bool { surface == .island || surface == .singleColor || isClassicAsToday }

    var hasSystemSurfaces: Bool { surface == .island || surface == .singleColor || theme.usesSystemColors }

    var hasSystemMarks: Bool { usesSystemText }

    private func text(_ system: some ShapeStyle, _ color: ThemeColor) -> AnyShapeStyle {
        usesSystemText ? AnyShapeStyle(system) : AnyShapeStyle(color.color)
    }

    var primary: AnyShapeStyle { text(.primary, palette.text) }
    var secondary: AnyShapeStyle { text(.secondary, palette.secondary) }
    var tertiary: AnyShapeStyle { text(.tertiary, palette.secondary) }
    var primaryColor: Color { usesSystemText ? .primary : palette.text.color }
    var secondaryColor: Color { usesSystemText ? .secondary : palette.secondary.color }

    private func changing(_ color: KeyPath<ThemePalette, ThemeColor>) -> Color {
        let (light, dark) = (theme.palette(.light, isIncreasedContrast: isIncreasedContrast), theme.palette(.dark, isIncreasedContrast: isIncreasedContrast))
        let colors = (light: light[keyPath: color].color, dark: dark[keyPath: color].color)
        return Color(uiColor: UIColor { UIColor($0.userInterfaceStyle == .dark ? colors.dark : colors.light) })
    }

    var tint: Color? {
        guard !usesSystemText else { return nil }
        return changing(\.tint)
    }
    var tintColor: Color { usesSystemText ? .accentColor : palette.tint.color }
    var buttonLabel: Color { usesSystemText ? .accentColor : palette.buttonLabel(scheme).color }
    var toggleTint: Color? { hasSystemSurfaces ? nil : palette.good.color }
    var textOnTint: AnyShapeStyle { usesSystemText ? AnyShapeStyle(.primary) : AnyShapeStyle(palette.textOnTint.color) }

    var good: Color { state(.green, palette.good) }
    var warning: Color { state(.orange, palette.warning) }
    var critical: Color { state(.red, palette.critical) }

    private func state(_ system: Color, _ color: ThemeColor) -> Color {
        if surface == .singleColor { return .primary }
        return usesSystemText ? system : color.color
    }

    func color(_ tone: PaceText.Tone) -> Color {
        switch tone {
        case .reserve: good
        case .deficit: warning
        case .neutral: surface == .singleColor ? .primary : secondaryColor
        }
    }

    func provider(_ name: String) -> Color {
        if surface == .singleColor { return .primary }
        if isClassicAsToday, !ProviderColors.known.contains(name) { return .secondary }
        return palette.providers[name].color
    }

    func providerEnd(_ name: String) -> Color? {
        surface == .singleColor ? nil : palette.providerEnds?[name].color
    }

    func countdown(_ name: String) -> AnyShapeStyle {
        let usesProvider = surface == .island || isClassicAsToday && scheme == .dark
        return usesProvider ? AnyShapeStyle(provider(name)) : primary
    }

    var warningText: AnyShapeStyle {
        isClassicAsToday && surface != .island && scheme == .light ? AnyShapeStyle(.primary) : AnyShapeStyle(warning)
    }

    func design(for locale: Locale) -> Font.Design? {
        surface == .island || surface == .lockScreen ? nil : theme.letters.design(for: locale)
    }

    func cardFill() -> AnyShapeStyle {
        hasSystemSurfaces ? AnyShapeStyle(.background.secondary) : AnyShapeStyle(palette.card.color)
    }

    var strip: AnyShapeStyle {
        hasSystemSurfaces ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(palette.solidCard.color)
    }

    var segment: ThemeColor? { hasSystemSurfaces ? nil : palette.selectedSegment(scheme) }

    var activityTint: Color? { hasSystemSurfaces ? nil : changing(\.solidCard) }
    var activityText: Color? { hasSystemSurfaces ? nil : changing(\.text) }
    var activityBorder: Color? { theme.card.isFilled ? border : nil }

    var border: Color? { hasSystemSurfaces ? nil : palette.border?.color }
}
