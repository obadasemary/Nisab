extension Theme {
    static let classic = Theme(
        id: .classic,
        usesSystemColors: true,
        light: .classicLight,
        dark: .classicDark,
        lightIncreasedContrast: .classicLightIncreasedContrast,
        darkIncreasedContrast: .classicDarkIncreasedContrast,
        bar: ThemeBarStyle(shape: .capsule, hasTicks: true, heights: .init(widget: 5)),
        card: ThemeCardStyle(radius: 20)
    )
}

private extension ThemePalette {
    static let classicLight = ThemePalette(
        page: [0xFFFFFF], card: 0xF2F2F7, text: 0x000000, secondary: 0x89898E, track: 0xD1D1D6, tint: 0x0088FF,
        good: 0x34C759, warning: 0xFF8D28, critical: 0xFF383C,
        providers: ProviderColors(codex: 0x7A8CF0, claude: 0xCC7C5E, cursor: 0x5BC8B0, antigravity: 0xE0AC3F, other: 0x89898E)
    )

    static let classicDark = ThemePalette(
        page: [0x000000], card: 0x1C1C1E, text: 0xFFFFFF, secondary: 0x98989F, track: 0x3A3A3C, tint: 0x0091FF,
        good: 0x30D158, warning: 0xFF9230, critical: 0xFF4245,
        providers: ProviderColors(codex: 0x7A8CF0, claude: 0xCC7C5E, cursor: 0x5BC8B0, antigravity: 0xE0AC3F, other: 0x98989F)
    )

    static let classicLightIncreasedContrast = ThemePalette(
        page: [0xFFFFFF], card: 0xF2F2F7, text: 0x000000, secondary: 0x5E5E63, track: 0xDDDDE3, tint: 0x0063C7,
        good: 0x1B6B33, warning: 0x9A4A00, critical: 0xB3261E,
        providers: ProviderColors(codex: 0x4564D0, claude: 0x903309, cursor: 0x157F76, antigravity: 0x9E7401, other: 0x5E5E63)
    )

    static let classicDarkIncreasedContrast = ThemePalette(
        page: [0x000000], card: 0x1C1C1E, text: 0xFFFFFF, secondary: 0xB4B4BB, track: 0x3A3A3C, tint: 0x4DA9FF,
        good: 0x30D158, warning: 0xFF9230, critical: 0xFF8A80,
        providers: ProviderColors(codex: 0x9595FE, claude: 0xCF6C49, cursor: 0x2ABD93, antigravity: 0xD1A70E, other: 0xB4B4BB)
    )
}
