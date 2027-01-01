extension Theme {
    static let terminal: Theme? = Theme(
        id: .terminal,
        light: ThemePalette(
            page: [0xE9EDE7], card: 0xF8FAF7, border: 0xB9C4B8, text: 0x132018, secondary: 0x4B5B50, track: 0xD9E0D8, tint: 0x0B6B3A,
            good: 0x0B6B3A, warning: 0x8A4A00, critical: 0xB3261E,
            providers: ProviderColors(codex: 0x4564D0, claude: 0x903309, cursor: 0x157F76, antigravity: 0x9E7401, other: 0x4B5B50)
        ),
        dark: ThemePalette(
            page: [0x0A0F0C], card: 0x101813, border: 0x2B3B30, text: 0xD5EBDB, secondary: 0x8FA898, track: 0x223027, tint: 0x5BE08C,
            good: 0x5BE08C, warning: 0xFFBE5C, critical: 0xFF8A80,
            providers: ProviderColors(codex: 0x9595FE, claude: 0xCF6C49, cursor: 0x2ABD93, antigravity: 0xD1A70E, other: 0x8FA898)
        ),
        letters: ThemeLetters(design: .monospaced),
        bar: ThemeBarStyle(shape: .cells(count: 24, gap: 2), heights: .init(app: 11, widgetRectangle: 4, activity: 8, activityWeek: 6)),
        card: ThemeCardStyle(radius: 6),
        chart: ThemeChartStyle(cells: .init(height: 5, gap: 2))
    )
}
