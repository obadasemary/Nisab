import Charts
import SwiftUI

extension ThemeStyle {
    func axis(_ label: Text) -> Text { hasSystemMarks ? label : label.foregroundStyle(secondary) }

    var columnWidth: MarkDimension { theme.chart.columnWidth.map { .ratio($0) } ?? .automatic }
}

extension ChartContent {
    @ChartContentBuilder
    func themeColumn(_ theme: Theme, isTop: Bool = true, isBottom: Bool = true) -> some ChartContent {
        if theme.usesSystemColors {
            self
        } else {
            cornerRadius(0).clipShape(ColumnSegment(
                gap: isTop ? 0 : theme.chart.segmentGap, top: isTop ? theme.chart.topRadius : 0, bottom: isBottom ? theme.chart.bottomRadius : 0
            ))
        }
    }
}

struct ColumnSegment: Shape {
    let gap: CGFloat
    let top: CGFloat
    let bottom: CGFloat

    func path(in rect: CGRect) -> Path {
        let space = min(gap, rect.height / 2)
        let shown = CGRect(x: rect.minX, y: rect.minY + space, width: rect.width, height: rect.height - space)
        return UnevenRoundedRectangle(
            topLeadingRadius: top, bottomLeadingRadius: bottom, bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous
        ).path(in: shown)
    }
}

struct ThemeBaseline: ChartContent {
    let style: ThemeStyle

    var body: some ChartContent {
        if style.theme.chart.baseline > 0 {
            RuleMark(y: .value("Usage", 0.0))
                .foregroundStyle(style.primary)
                .lineStyle(StrokeStyle(lineWidth: style.theme.chart.baseline))
                .accessibilityHidden(true)
        }
    }
}

extension View {
    func themeDayLine(_ day: String?) -> some View { modifier(ThemeDayLine(day: day)) }

    @ViewBuilder
    func themeCells(_ chart: ThemeChartStyle) -> some View {
        if let cells = chart.cells {
            chartPlotStyle { $0.mask { CellRows(cells: cells) } }
        } else {
            self
        }
    }
}

private struct ThemeDayLine: ViewModifier {
    @Environment(\.themeStyle) private var style
    @Environment(\.layoutDirection) private var layoutDirection
    let day: String?

    func body(content: Content) -> some View {
        if style.theme.chart.cells == nil {
            content
        } else {
            content.chartOverlay { chart in
                GeometryReader { geometry in
                    if let day, let x = chart.position(forX: day), let plot = chart.plotFrame.map({ geometry[$0] }) {
                        DayLine(x: layoutDirection == .leftToRight ? plot.minX + x : plot.maxX - x, plot: plot).stroke(style.secondary, lineWidth: 1)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

private struct DayLine: Shape {
    let x: CGFloat
    let plot: CGRect

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: x, y: plot.minY))
            path.addLine(to: CGPoint(x: x, y: plot.maxY))
        }
    }
}

private struct CellRows: Shape {
    let cells: ThemeChartStyle.Cells

    func path(in rect: CGRect) -> Path {
        Path { path in
            for bottom in stride(from: rect.maxY, to: rect.minY, by: -(cells.height + cells.gap)) {
                path.addRect(CGRect(x: rect.minX, y: bottom - cells.height, width: rect.width, height: cells.height))
            }
        }
    }
}
