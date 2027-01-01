import CoreGraphics

extension Theme {
    static let midnight: Theme? = Theme(
        id: .midnight,
        light: nil,
        dark: ThemePalette(
            page: [0x000000], card: 0x000000, border: 0x2C2C30, text: 0xF5F5F7, secondary: 0xA1A1A8, track: 0x000000, trackBorder: 0x5C5C63,
            tint: 0x8FA2FF, good: 0x4BE38A, warning: 0xFFB454, critical: 0xFF8A80,
            providers: ProviderColors(codex: 0x9595FE, claude: 0xCF6C49, cursor: 0x2ABD93, antigravity: 0xD1A70E, other: 0xB4B4BC)
        ),
        letters: ThemeLetters(hasLargeThinNumbers: true),
        bar: ThemeBarStyle(shape: .outline(inset: 2), heights: .init(app: 10, widgetRectangle: 4, activity: 8, activityWeek: 7)),
        card: ThemeCardStyle(radius: 0, isFilled: false),
        chart: ThemeChartStyle(columnWidth: 0.58, segmentGap: 1.5)
    )
}
