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

    var middleOfThePage: ThemeColor { page[page.count / 2] }
    var widgetCover: ThemeColor?

    var solidCard: ThemeColor { card.over(middleOfThePage) }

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
