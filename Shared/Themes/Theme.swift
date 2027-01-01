import SwiftUI

struct Theme: Equatable, Identifiable, Sendable {
    let id: ThemeID
    var usesSystemColors = false
    var light: ThemePalette?
    var dark: ThemePalette
    var lightIncreasedContrast: ThemePalette?
    var darkIncreasedContrast: ThemePalette?
    var letters = ThemeLetters()
    var bar: ThemeBarStyle
    var card: ThemeCardStyle
    var chart = ThemeChartStyle()

    static let registered = ThemeID.allCases.compactMap(\.theme)

    static func saved(_ name: String?) -> Theme {
        name.flatMap(ThemeID.init)?.theme ?? .classic
    }

    var isDarkOnly: Bool { light == nil }

    var savedName: String? { id == .classic ? nil : id.rawValue }

    func scheme(for system: ColorScheme) -> ColorScheme { isDarkOnly ? .dark : system }

    func palette(_ scheme: ColorScheme, isIncreasedContrast: Bool = false) -> ThemePalette {
        guard scheme == .light, let light else { return isIncreasedContrast ? darkIncreasedContrast ?? dark : dark }
        return isIncreasedContrast ? lightIncreasedContrast ?? light : light
    }
}

struct ThemeLetters: Equatable, Sendable {
    var design: Font.Design?
    var hasLargeThinNumbers = false

    func design(for locale: Locale) -> Font.Design? {
        design == .monospaced && locale.language.languageCode == .arabic ? nil : design
    }
}

struct ThemeBarStyle: Equatable, Sendable {
    enum Shape: Equatable, Sendable {
        case capsule
        case rounded(CGFloat)
        case endDot(line: CGFloat)
        case outline(inset: CGFloat)
        case ruled(endLine: CGFloat)
        case cells(count: Int, gap: CGFloat)
    }

    enum Track: Equatable, Sendable {
        case color
        case provider(opacity: Double, onIsland: Double)
    }

    enum Place: CaseIterable, Sendable { case limit, share, widget, widgetRectangle, activity, activityWeek }

    struct Heights: Equatable, Sendable {
        var app: CGFloat = 8
        var widget: CGFloat = 7
        var widgetRectangle: CGFloat = 3
        var activity: CGFloat = 6
        var activityWeek: CGFloat = 4
    }

    var shape: Shape
    var track = Track.color
    var hasTicks = false
    var heights = Heights()

    func height(_ place: Place) -> CGFloat {
        switch place {
        case .limit, .share: heights.app
        case .widget: heights.widget
        case .widgetRectangle: heights.widgetRectangle
        case .activity: heights.activity
        case .activityWeek: heights.activityWeek
        }
    }
}

struct ThemeCardStyle: Equatable, Sendable {
    var radius: CGFloat
    var isFilled = true

    var padding: EdgeInsets {
        isFilled ? EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16) : EdgeInsets(top: 14, leading: 4, bottom: 14, trailing: 4)
    }

    var selectionRadius: CGFloat { isFilled ? radius : 12 }

    var selectionInsets: EdgeInsets {
        isFilled ? EdgeInsets() : EdgeInsets(top: 4, leading: -8, bottom: 4, trailing: -8)
    }
}

struct ThemeChartStyle: Equatable, Sendable {
    struct Cells: Equatable, Sendable {
        var height: CGFloat
        var gap: CGFloat
    }

    var columnWidth: CGFloat?
    var segmentGap: CGFloat = 0
    var topRadius: CGFloat = 0
    var bottomRadius: CGFloat = 0
    var cells: Cells?
    var baseline: CGFloat = 0
}
