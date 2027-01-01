import SwiftUI

struct ThemePalette: Equatable, Sendable {
    var page: [ThemeColor]
    var card: ThemeColor
    var border: ThemeColor?
    var text: ThemeColor
    var secondary: ThemeColor
    var track: ThemeColor
    var trackBorder: ThemeColor?
    var tint: ThemeColor
    var good: ThemeColor
    var warning: ThemeColor
    var critical: ThemeColor
    var providers: ProviderColors
    var providerEnds: ProviderColors?
    var widgetCover: ThemeColor?

    var middleOfThePage: ThemeColor { page[page.count / 2] }

    var solidCard: ThemeColor { card.over(middleOfThePage) }

    func buttonFills(_ scheme: ColorScheme) -> [ThemeColor] {
        let fill = tint.opacity(scheme == .dark ? 0.25 : 0.18)
        return (page + page.map { card.over($0) }).map { fill.over($0) }
    }

    func buttonLabel(_ scheme: ColorScheme) -> ThemeColor {
        let fills = buttonFills(scheme)
        return stride(from: 0, to: 1, by: 0.05).lazy.map { text.opacity($0).over(tint) }
            .first { label in fills.allSatisfy { label.contrast(with: $0) >= 4.5 } } ?? text
    }

    func selectedSegment(_ scheme: ColorScheme) -> ThemeColor {
        scheme == .dark ? text.opacity(0.24).over(solidCard) : card.opacity(1)
    }

    var textOnTint: ThemeColor {
        tint.contrast(with: .white) >= tint.contrast(with: .black) ? .white : .black
    }
}

struct ProviderColors: Equatable, Sendable {
    static let known = ["codex", "claude", "cursor", "antigravity"]

    var codex: ThemeColor
    var claude: ThemeColor
    var cursor: ThemeColor
    var antigravity: ThemeColor
    var other: ThemeColor

    subscript(provider: String) -> ThemeColor {
        switch provider {
        case "codex": codex
        case "claude": claude
        case "cursor": cursor
        case "antigravity": antigravity
        default: other
        }
    }
}
