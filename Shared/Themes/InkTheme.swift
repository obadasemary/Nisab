extension Theme {
    static let ink: Theme? = Theme(
        id: .ink,
        light: .inkLight,
        dark: .inkDark,
        bar: ThemeBarStyle(shape: .endDot(line: 2), heights: .init(app: 9, widget: 9, widgetRectangle: 5, activity: 9, activityWeek: 9)),
        card: ThemeCardStyle(radius: 0, isFilled: false),
        chart: ThemeChartStyle(columnWidth: 0.36, segmentGap: 1.5)
    )
}

private extension ThemePalette {
    static let inkLight = ThemePalette(
        page: [0xFFFFFF], card: 0xFFFFFF, border: 0xD4D4D8, text: 0x111113, secondary: 0x5F5F66, track: 0xD9D9DD, tint: 0x111113,
        good: 0x2C6B45, warning: 0x8A4B08, critical: 0xB3261E,
        providers: ProviderColors(codex: 0x4766CB, claude: 0x8D3512, cursor: 0x02816E, antigravity: 0x9C7415, other: 0x6B6B72)
    )

    static let inkDark = ThemePalette(
        page: [0x101012], card: 0x101012, border: 0x333338, text: 0xF4F4F5, secondary: 0xA6A6AD, track: 0x37373C, tint: 0xF4F4F5,
        good: 0x8CCBA3, warning: 0xE8B27A, critical: 0xFF8A80,
        providers: ProviderColors(codex: 0x7E9EF9, claude: 0xD57958, cursor: 0x29BCA2, antigravity: 0xDCB00D, other: 0xA6A6AD)
    )
}
