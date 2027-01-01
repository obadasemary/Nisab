import SwiftUI
import Testing
@testable import Nisab

extension Theme: @retroactive CustomTestStringConvertible {
    public var testDescription: String { id.rawValue }
}

enum ThemeFixtures {
    static let all = [lines, outlines, ruled, cells, gradient, wash]

    static let shown = Theme.registered + all.filter { fixture in !Theme.registered.contains { $0.id == fixture.id } }

    static func named(_ name: String) -> Theme? {
        name == "loud" ? loud : shown.first { $0.id.rawValue == name }
    }

    static let lines = Theme(
        id: .ink,
        light: ThemePalette(
            page: [0xFFFFFF], card: 0xFFFFFF, border: 0xD4D4D8, text: 0x111113, secondary: 0x5F5F66, track: 0xD9D9DD, tint: 0x111113,
            good: 0x2C6B45, warning: 0x8A4B08, critical: 0xB3261E,
            providers: ProviderColors(codex: 0x4766CB, claude: 0x8D3512, cursor: 0x02816E, antigravity: 0x9C7415, other: 0x6B6B72)
        ),
        dark: ThemePalette(
            page: [0x101012], card: 0x101012, border: 0x333338, text: 0xF4F4F5, secondary: 0xA6A6AD, track: 0x37373C, tint: 0xF4F4F5,
            good: 0x8CCBA3, warning: 0xE8B27A, critical: 0xFF8A80,
            providers: ProviderColors(codex: 0x7E9EF9, claude: 0xD57958, cursor: 0x29BCA2, antigravity: 0xDCB00D, other: 0xA6A6AD)
        ),
        bar: ThemeBarStyle(shape: .endDot(line: 2), heights: .init(app: 9, widget: 7, widgetRectangle: 4, activity: 9, activityWeek: 9)),
        card: ThemeCardStyle(radius: 0, isFilled: false),
        chart: ThemeChartStyle(columnWidth: 0.36, segmentGap: 1.5)
    )

    static let outlines = Theme(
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
        chart: ThemeChartStyle(columnWidth: 0.45, segmentGap: 1.5)
    )

    static let ruled = Theme(
        id: .paper,
        light: ThemePalette(
            page: [0xF8F4EA], card: 0xFFFDF7, border: 0xCFC6B2, text: 0x2B2620, secondary: 0x665C4E, track: 0xFFFDF7, trackBorder: 0x8C806C,
            tint: 0x8A2F2B, good: 0x3F6424, warning: 0x944708, critical: 0xB3261E,
            providers: ProviderColors(codex: 0x5965BC, claude: 0x8F3D1E, cursor: 0x12816E, antigravity: 0x9C7C0B, other: 0x665C4E)
        ),
        dark: ThemePalette(
            page: [0x171614], card: 0x21201D, border: 0x45423B, text: 0xF0EBDF, secondary: 0xB3AB9B, track: 0x21201D, trackBorder: 0x807969,
            tint: 0xEE9C95, good: 0xA9C77B, warning: 0xF0B062, critical: 0xFF8A80,
            providers: ProviderColors(codex: 0x7F9EF8, claude: 0xC97152, cursor: 0x28BE93, antigravity: 0xD3AC39, other: 0xB3AB9B)
        ),
        letters: ThemeLetters(design: .serif),
        bar: ThemeBarStyle(shape: .ruled(endLine: 2), heights: .init(app: 11, widgetRectangle: 4, activity: 8, activityWeek: 6)),
        card: ThemeCardStyle(radius: 3),
        chart: ThemeChartStyle(columnWidth: 0.72, segmentGap: 1.5, baseline: 1.5)
    )

    static let cells = Theme(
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

    static let gradient = Theme(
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
        chart: ThemeChartStyle(segmentGap: 1.5, topRadius: 5, bottomRadius: 5)
    )

    static let wash = Theme(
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
            heights: .init(app: 11, widgetRectangle: 4, activity: 8, activityWeek: 6)
        ),
        card: ThemeCardStyle(radius: 24),
        chart: ThemeChartStyle(segmentGap: 1.5, topRadius: 5)
    )

    static let loud: Theme = {
        let palette = ThemePalette(
            page: [0xFFFF00], card: 0x00FFFF, border: 0xFF0000, text: 0xC000C0, secondary: 0x0000FF, track: 0xFFFFFF, tint: 0x008000,
            good: 0x00A000, warning: 0xFF8000, critical: 0xA00000,
            providers: ProviderColors(codex: 0x800080, claude: 0x804000, cursor: 0x004080, antigravity: 0x408000, other: 0x404040)
        )
        return Theme(
            id: .violet, light: palette, dark: palette, letters: ThemeLetters(design: .serif), bar: ThemeBarStyle(shape: .rounded(2)),
            card: ThemeCardStyle(radius: 8)
        )
    }()
}
