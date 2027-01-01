extension Theme {
    static let violet: Theme? = Theme(
        id: .violet,
        light: ThemePalette(
            page: [0xF6F6F9], card: 0xFFFFFF, border: 0xDDDCE6, text: 0x1B1A22, secondary: 0x5F5D6B, track: 0xEEEDF4, tint: 0x5A2FC2,
            good: 0x2E7D4F, warning: 0x8A6500, critical: 0xB3261E,
            providers: ProviderColors(codex: 0x4766CB, claude: 0x8D3512, cursor: 0x02816E, antigravity: 0x9C7415, other: 0x5F5D6B)
        ),
        dark: ThemePalette(
            page: [0x14131A], card: 0x1C1B24, border: 0x2D2B38, text: 0xE7E6EE, secondary: 0xA09EAE, track: 0x2D2B38, tint: 0xA98BF2,
            good: 0x6CC08F, warning: 0xD9A934, critical: 0xFF8A80,
            providers: ProviderColors(codex: 0x7D9EFC, claude: 0xE1815F, cursor: 0x1CBDA1, antigravity: 0xE8B914, other: 0xA09EAE)
        ),
        bar: ThemeBarStyle(shape: .capsule, heights: .init(app: 6, widget: 5)),
        card: ThemeCardStyle(radius: 12),
        chart: ThemeChartStyle(columnWidth: 0.76, segmentGap: 1.5)
    )
}
