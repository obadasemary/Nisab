extension Theme {
    static let paper: Theme? = Theme(
        id: .paper,
        light: .paperLight,
        dark: .paperDark,
        letters: ThemeLetters(design: .serif),
        bar: ThemeBarStyle(shape: .ruled(endLine: 2), heights: .init(app: 11, widgetRectangle: 4, activity: 8, activityWeek: 6)),
        card: ThemeCardStyle(radius: 3),
        chart: ThemeChartStyle(columnWidth: 0.72, segmentGap: 1.5, baseline: 1.5)
    )
}

private extension ThemePalette {
    static let paperLight = ThemePalette(
        page: [0xF8F4EA], card: 0xFFFDF7, border: 0xCFC6B2, text: 0x2B2620, secondary: 0x665C4E, track: 0xFFFDF7, trackBorder: 0x8C806C,
        tint: 0x8A2F2B, good: 0x3F6424, warning: 0x944708, critical: 0xB3261E,
        providers: ProviderColors(codex: 0x5965BC, claude: 0x8F3D1E, cursor: 0x12816E, antigravity: 0x9C7C0B, other: 0x665C4E)
    )

    static let paperDark = ThemePalette(
        page: [0x171614], card: 0x21201D, border: 0x45423B, text: 0xF0EBDF, secondary: 0xB3AB9B, track: 0x21201D, trackBorder: 0x807969,
        tint: 0xEE9C95, good: 0xA9C77B, warning: 0xF0B062, critical: 0xFF8A80,
        providers: ProviderColors(codex: 0x7F9EF8, claude: 0xC97152, cursor: 0x28BE93, antigravity: 0xD3AC39, other: 0xB3AB9B)
    )
}
