extension Theme {
    static let sand: Theme? = Theme(
        id: .sand,
        light: ThemePalette(
            page: [0xE3C798], card: 0xF6E6C8, text: 0x3A2410, secondary: 0x664723, track: 0xDCC7A0, tint: 0x7F3512, good: 0x3B5A16,
            warning: 0x8A3B00, critical: 0x9C1F18,
            providers: ProviderColors(codex: 0x4564D0, claude: 0x81300F, cursor: 0x0A7B72, antigravity: 0x916C19, other: 0x664723)
        ),
        dark: ThemePalette(
            page: [0x33261A], card: 0x463524, text: 0xF7E6C6, secondary: 0xD2B88E, track: 0x5A4733, tint: 0xF2BE74, good: 0xBBD488,
            warning: 0xFFB65E, critical: 0xFFA199,
            providers: ProviderColors(codex: 0x9595FE, claude: 0xE58850, cursor: 0x2ABD93, antigravity: 0xF4C205, other: 0xD2B88E)
        ),
        letters: ThemeLetters(design: .rounded),
        bar: ThemeBarStyle(
            shape: .capsule, track: .provider(opacity: 0.2, onIsland: 0.26),
            heights: .init(app: 11, widget: 7, widgetRectangle: 4, activity: 6, activityWeek: 4)
        ),
        card: ThemeCardStyle(radius: 24),
        chart: ThemeChartStyle(columnWidth: 0.73, segmentGap: 1.5, topRadius: 5)
    )
}
