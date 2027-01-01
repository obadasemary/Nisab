import SwiftUI
import UIKit

extension View {
    func appTheme(_ store: ThemeStore) -> some View {
        modifier(ThemeTint())
            .environment(\.theme, store.theme)
            .environment(store)
            .preferredColorScheme(store.theme.isDarkOnly ? .dark : nil)
    }

    func sheetTheme() -> some View { modifier(SheetTheme()) }

    func themeScreen() -> some View { modifier(ThemeScreen()) }

    func themeRows() -> some View { modifier(ThemeRows()) }

    func themeToggle() -> some View { modifier(ThemeToggle()) }

    func themeNote() -> some View { modifier(ThemeNote()) }

    func themeLink() -> some View { modifier(ThemeLink(color: \.tintColor)) }

    func themeButtonLabel() -> some View { modifier(ThemeLink(color: \.buttonLabel)) }

    func themeStepper() -> some View { modifier(ThemeStepper()) }

    func themeDestructive() -> some View { modifier(ThemeDestructive()) }

    func themeNumber(_ place: ThemeNumber.Place) -> some View { modifier(ThemeNumber(place: place)) }
}

extension Text {
    init(note: String) { self.init(verbatim: note + "\u{200B}") }
}

private struct ThemeTint: ViewModifier {
    @Environment(\.themeStyle) private var style

    func body(content: Content) -> some View {
        content.tint(style.tint)
    }
}

private struct SheetTheme: ViewModifier {
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.themeText().preferredColorScheme(theme.isDarkOnly ? .dark : nil).environment(\.themePageFrame, nil)
    }
}

private struct ThemeScreen: ViewModifier {
    @Environment(\.themeStyle) private var style

    func body(content: Content) -> some View {
        content
            .themeText()
            .scrollContentBackground(style.hasSystemSurfaces ? .automatic : .hidden)
            .background {
                if !style.hasSystemSurfaces { ThemePage().ignoresSafeArea() }
            }
            .background { ThemeTitles().accessibilityHidden(true) }
    }
}

private struct ThemeRows: ViewModifier {
    @Environment(\.themeStyle) private var style

    func body(content: Content) -> some View {
        content.listRowBackground(style.hasSystemSurfaces ? nil : style.palette.card.color)
    }
}

private struct ThemeToggle: ViewModifier {
    @Environment(\.themeStyle) private var style

    func body(content: Content) -> some View {
        content.tint(style.toggleTint)
    }
}

private struct ThemeDestructive: ViewModifier {
    @Environment(\.themeStyle) private var style
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        if style.hasSystemMarks {
            content
        } else {
            content.foregroundStyle(style.critical.opacity(isEnabled ? 1 : 0.5))
        }
    }
}

private struct ThemeNote: ViewModifier {
    @Environment(\.themeStyle) private var style

    func body(content: Content) -> some View {
        if style.hasSystemMarks { content } else { content.foregroundStyle(style.secondary) }
    }
}

private struct ThemeLink: ViewModifier {
    @Environment(\.themeStyle) private var style
    @Environment(\.isEnabled) private var isEnabled
    let color: KeyPath<ThemeStyle, Color>

    func body(content: Content) -> some View {
        if style.hasSystemMarks { content } else { content.foregroundStyle(style[keyPath: color].opacity(isEnabled ? 1 : 0.5)) }
    }
}

private struct ThemeStepper: ViewModifier {
    @Environment(\.themeStyle) private var style

    func body(content: Content) -> some View {
        if style.hasSystemMarks { content } else { content.foregroundStyle(style.primary) }
    }
}

struct ThemeNumber: ViewModifier {
    enum Place { case limit, total }

    @Environment(\.themeStyle) private var style
    @ScaledMetric(relativeTo: .title) private var limitSize = 30
    @ScaledMetric(relativeTo: .largeTitle) private var totalSize = 46
    let place: Place

    func body(content: Content) -> some View {
        content.font(font)
    }

    private var font: Font {
        switch (place, style.theme.letters.hasLargeThinNumbers) {
        case (.limit, false): .subheadline.monospacedDigit()
        case (.limit, true): .system(size: limitSize, weight: .light).monospacedDigit()
        case (.total, false): .largeTitle.bold()
        case (.total, true): .system(size: totalSize, weight: .light)
        }
    }
}

private struct ThemeTitles: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ThemeTitlesController { ThemeTitlesController() }

    func updateUIViewController(_ controller: ThemeTitlesController, context: Context) {
        let style = context.environment.themeStyle
        guard !style.hasSystemSurfaces else { return controller.show(nil, nil) }
        let color = UIColor(style.palette.text.color)
        let design = style.design(for: context.environment.locale)
        let size = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(context.environment.dynamicTypeSize))
        controller.show(
            [.foregroundColor: color, .font: Self.font(.headline, design, size)], [.foregroundColor: color, .font: Self.font(.largeTitle, design, size)]
        )
    }

    private static func font(_ style: UIFont.TextStyle, _ design: Font.Design?, _ size: UITraitCollection) -> UIFont {
        let system = UIFontDescriptor.preferredFontDescriptor(withTextStyle: style, compatibleWith: size)
        let designed = system.withDesign(design.systemDesign) ?? system
        return UIFont(descriptor: designed.withSymbolicTraits(.traitBold) ?? designed, size: 0)
    }
}

private final class ThemeTitlesController: UIViewController {
    typealias Attributes = [NSAttributedString.Key: Any]

    private var barTitle: Attributes?
    private var largeTitle: Attributes?

    func show(_ title: Attributes?, _ largeTitle: Attributes?) {
        (barTitle, self.largeTitle) = (title, largeTitle)
        apply()
    }

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        apply()
    }

    private func apply() {
        guard let bar = navigationController?.navigationBar, barTitle != nil || bar.titleTextAttributes != nil else { return }
        bar.titleTextAttributes = barTitle
        bar.largeTitleTextAttributes = largeTitle
    }
}

private extension Font.Design? {
    var systemDesign: UIFontDescriptor.SystemDesign {
        switch self {
        case .serif: .serif
        case .monospaced: .monospaced
        case .rounded: .rounded
        default: .default
        }
    }
}
