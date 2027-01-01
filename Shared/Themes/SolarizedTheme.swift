extension Theme {
    static let solarized: Theme? = Theme(
        id: .solarized,
        light: .solarizedLight,
        dark: .solarizedDark,
        darkIncreasedContrast: .solarizedDarkIncreasedContrast,
        bar: ThemeBarStyle(shape: .rounded(2), heights: .init(app: 9)),
        card: ThemeCardStyle(radius: 8),
        chart: ThemeChartStyle(columnWidth: 0.76, segmentGap: 1.5)
    )
}

private extension ThemePalette {
    static let solarizedLight = ThemePalette(
        page: [0xEEE8D5], card: 0xFDF6E3, border: 0xD6CFB8, text: 0x073642, secondary: 0x556A71, track: 0xE7E0C9, tint: 0x1A69A4,
        good: 0x5C6F00, warning: 0x8A6A00, critical: 0xB3261E,
        providers: ProviderColors(codex: 0x4564D0, claude: 0x903309, cursor: 0x157F76, antigravity: 0x9E7401, other: 0x586E75)
    )

    static let solarizedDark = ThemePalette(
        page: [0x002B36], card: 0x073642, border: 0x12505F, text: 0xEEE8D5, secondary: 0x93A1A1, track: 0x12505F, tint: 0x4AA8E6,
        good: 0xA8BD2A, warning: 0xD6A82A, critical: 0xFF8A80,
        providers: ProviderColors(codex: 0x9595FE, claude: 0xE58850, cursor: 0x2ABD93, antigravity: 0xF4C205, other: 0x93A1A1)
    )

    static let solarizedDarkIncreasedContrast = {
        var palette = solarizedDark
        palette.tint = 0x8AC7F0
        return palette
    }()
}
