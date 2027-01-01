import SwiftUI
import WidgetKit

extension View {
    func themeText() -> some View { modifier(ThemeText()) }

    func widgetTheme(_ theme: Theme, isAccessory: Bool) -> some View {
        modifier(WidgetTheme(isAccessory: isAccessory)).modifier(ChosenTheme(theme: theme))
    }

    func lockScreenTheme(_ theme: Theme) -> some View {
        modifier(LockScreenSurface()).modifier(LockScreenTheme()).environment(\.themeSurface, .lockScreen).modifier(ChosenTheme(theme: theme))
    }

    func islandText() -> some View {
        modifier(SystemText()).environment(\.themeSurface, .island)
    }

    func lockScreenText() -> some View {
        modifier(LockScreenTheme()).environment(\.themeSurface, .lockScreen)
    }

    func lockScreenCard() -> some View { modifier(LockScreenCard()) }

    func islandTheme(_ theme: Theme) -> some View {
        environment(\.themeSurface, .island).environment(\.theme, theme)
    }

    func themeCard(isPadded: Bool = true) -> some View { modifier(ThemeCard(isPadded: isPadded)) }
}

private struct ChosenTheme: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    let theme: Theme

    func body(content: Content) -> some View {
        content.environment(\.theme, theme).environment(\.colorScheme, theme.scheme(for: colorScheme))
    }
}

private struct ThemeText: ViewModifier {
    @Environment(\.themeStyle) private var style
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        content
            .fontDesign(style.design(for: locale))
            .transformEnvironment(\.self) { values in
                let untouched = values.untouched
                values.untouched = nil
                if let untouched, values.themeStyle.hasSystemMarks { values = untouched.values }
            }
            .foregroundStyle(style.primary, style.secondary, style.tertiary)
            .symbolRenderingMode(.monochrome)
            .labeledContentStyle(ThemeValues())
            .tint(style.tint)
            .transformEnvironment(\.self) { $0.untouched = Untouched(values: $0) }
    }
}

private struct ThemeValues: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        LabeledContent {
            configuration.content.foregroundStyle(.themeSecondary)
        } label: {
            configuration.label
        }
    }
}

private struct SystemText: ViewModifier {
    @Environment(\.theme) private var theme
    @Environment(\.themeContrast) private var contrast
    @Environment(\.colorSchemeContrast) private var systemContrast

    func body(content: Content) -> some View {
        if theme.usesSystemColors, (contrast ?? systemContrast) != .increased {
            content
        } else {
            content.foregroundStyle(Color.primary, Color.secondary, Color(uiColor: .tertiaryLabel)).fontDesign(nil)
        }
    }
}

private final class Untouched {
    let values: EnvironmentValues

    init(values: EnvironmentValues) { self.values = values }
}

private extension EnvironmentValues {
    @Entry var untouched: Untouched?
}

private struct WidgetTheme: ViewModifier {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.theme) private var theme
    let isAccessory: Bool

    func body(content: Content) -> some View {
        content
            .themeText()
            .environment(\.themeSurface, renderingMode == .fullColor && !(isAccessory && !theme.usesSystemColors) ? .screen : .singleColor)
    }
}

private struct LockScreenTheme: ViewModifier {
    @Environment(\.themeStyle) private var style

    func body(content: Content) -> some View {
        content
            .themeText()
            .activityBackgroundTint(style.activityTint)
            .activitySystemActionForegroundColor(style.activityText)
    }
}

private struct LockScreenSurface: ViewModifier {
    @Environment(\.themeStyle) private var style

    func body(content: Content) -> some View {
        if style.hasSystemSurfaces {
            content
        } else {
            content
                .background { ContainerRelativeShape().fill(style.palette.solidCard.color) }
                .overlay {
                    if let border = style.activityBorder { ContainerRelativeShape().strokeBorder(border, lineWidth: 1).allowsHitTesting(false) }
                }
        }
    }
}

private struct LockScreenCard: ViewModifier {
    @Environment(\.themeStyle) private var style

    func body(content: Content) -> some View {
        content.background(
            style.hasSystemSurfaces ? Color(uiColor: .secondarySystemGroupedBackground) : style.palette.solidCard.color, in: .rect(cornerRadius: 24)
        )
        .overlay {
            if let border = style.activityBorder { RoundedRectangle(cornerRadius: 24).strokeBorder(border, lineWidth: 1).allowsHitTesting(false) }
        }
    }
}

private struct ThemeCard: ViewModifier {
    @Environment(\.themeStyle) private var style
    let isPadded: Bool

    func body(content: Content) -> some View {
        let card = style.theme.card
        let shape = RoundedRectangle(cornerRadius: card.radius, style: .continuous)
        content
            .padding(isPadded ? card.padding : EdgeInsets())
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(card.isFilled ? style.cardFill() : AnyShapeStyle(.clear), in: shape)
            .overlay {
                if let border = style.border {
                    if card.isFilled {
                        shape.strokeBorder(border, lineWidth: 1).allowsHitTesting(false)
                    } else {
                        Rectangle().fill(border).frame(height: 1).frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false)
                    }
                }
            }
    }
}

struct ThemePage: View {
    private static let gradientAngle = Angle.degrees(160)

    @Environment(\.themeStyle) private var style
    @Environment(\.themePageFrame) private var whole

    var body: some View { page.environment(\.layoutDirection, .leftToRight) }

    @ViewBuilder
    private var page: some View {
        let colors = style.palette.page.map(\.color)
        if colors.count > 1, let whole {
            GeometryReader { geometry in
                let part = geometry.frame(in: .global)
                LinearGradient(colors: colors, startPoint: Self.start.moved(from: whole, to: part), endPoint: Self.end.moved(from: whole, to: part))
            }
        } else if colors.count > 1 {
            LinearGradient(colors: colors, startPoint: Self.start, endPoint: Self.end)
        } else if let color = colors.first {
            color
        }
    }

    private static let start = UnitPoint(x: 0.5 - sin(gradientAngle.radians) / 2, y: 0.5 + cos(gradientAngle.radians) / 2)
    private static let end = UnitPoint(x: 0.5 + sin(gradientAngle.radians) / 2, y: 0.5 - cos(gradientAngle.radians) / 2)
}

private extension UnitPoint {
    func moved(from whole: CGRect, to part: CGRect) -> UnitPoint {
        guard part.width > 0, part.height > 0 else { return self }
        return UnitPoint(x: (whole.minX + x * whole.width - part.minX) / part.width, y: (whole.minY + y * whole.height - part.minY) / part.height)
    }
}

struct WidgetPage: View {
    @Environment(\.themeStyle) private var style

    var body: some View {
        if style.hasSystemSurfaces {
            Color(uiColor: .secondarySystemBackground)
        } else if style.palette.page.count > 1 {
            ThemePage().overlay((style.palette.widgetCover ?? style.palette.card).color)
        } else if style.theme.card.isFilled {
            style.palette.card.color
        } else {
            ThemePage()
        }
    }
}
