extension Theme {
    static let aurora: Theme? = Theme(
        id: .aurora,
        light: ThemePalette(
            page: [0xFFC2AD, 0xD9BEFF, 0x9FE3FF], card: ThemeColor(0xFFFFFF, opacity: 0.86), text: 0x1E1238, secondary: 0x54446F, track: 0xE3DAF0,
            tint: 0x5B2BD1, good: 0x12693B, warning: 0x93400A, critical: 0xB3261E,
            providers: ProviderColors(codex: 0x4564D0, claude: 0x903309, cursor: 0x157F76, antigravity: 0x9E7401, other: 0x6A5C82),
            providerEnds: ProviderColors(codex: 0x7B3FD0, claude: 0xBE1E4A, cursor: 0x0B6E9E, antigravity: 0xAD5200, other: 0x54446F),
            widgetCover: ThemeColor(0xFFFFFF, opacity: 0.72)
        ),
        dark: ThemePalette(
            page: [0x4A1550, 0x241A66, 0x06434F], card: ThemeColor(0x0B0720, opacity: 0.62), text: 0xFBF7FF, secondary: 0xCBBFE6, track: 0x3A3160,
            tint: 0xC9A8FF, good: 0x6BE6A0, warning: 0xFFC069, critical: 0xFF9A92,
            providers: ProviderColors(codex: 0x9595FE, claude: 0xCF6C49, cursor: 0x2ABD93, antigravity: 0xD1A70E, other: 0xCBBFE6),
            providerEnds: ProviderColors(codex: 0xB88BFF, claude: 0xFF6F8E, cursor: 0x3FB6EE, antigravity: 0xFF9F3A, other: 0xE4DCF5),
            widgetCover: ThemeColor(0x0B0720, opacity: 0.55)
        ),
        letters: ThemeLetters(design: .rounded),
        bar: ThemeBarStyle(shape: .capsule, heights: .init(app: 15, widget: 7, widgetRectangle: 4, activity: 8, activityWeek: 6)),
        card: ThemeCardStyle(radius: 28),
        chart: ThemeChartStyle(columnWidth: 0.74, segmentGap: 1.5, topRadius: 5, bottomRadius: 5)
    )
}
