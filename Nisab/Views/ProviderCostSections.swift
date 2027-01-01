import Charts
import NisabCore
import SwiftUI

struct ProviderCostSections: View {
    let cost: ProviderCostDetailModel
    let provider: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            CostStatsSection(stats: cost.stats, notes: cost.notes).scrollSection("costStats")
            CostDailyChartSection(daily: cost.daily, provider: provider).scrollSection("costChart")
            if !cost.windows.isEmpty {
                CostWindowsSection(windows: cost.windows).scrollSection("costWindows")
            }
            if let topModel = cost.topModel {
                CostTopModelSection(text: topModel).scrollSection("costModel")
            }
        }
    }
}

struct CostStatsSection: View {
    let stats: [ProviderCostDetailModel.Stat]
    let notes: [String]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: typeSize.isAccessibilitySize ? 1 : 2), alignment: .leading, spacing: 14) {
                ForEach(Array(stats.enumerated()), id: \.offset) { _, stat in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stat.label)
                            .font(.caption)
                            .foregroundStyle(.themeSecondary)
                        Text(stat.value)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                        if let detail = stat.detail {
                            Text(detail)
                                .font(.caption)
                                .foregroundStyle(.themeSecondary)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(notes, id: \.self) { note in
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.themeSecondary)
            }
        }
        .detailCard()
    }
}

struct CostDailyChartSection: View {
    let daily: [DailySpend]
    let provider: String

    @Environment(\.themeStyle) private var style
    @Environment(\.dynamicTypeSize) private var typeSize

    static func axisLabel(_ value: Double, index: Int, locale: Locale = DisplayLocale.current) -> String {
        let step = index > 0 ? value / Double(index) : value
        let decimals = (0...6).first { places in
            let scaled = step * pow(10, Double(places))
            return abs(scaled - scaled.rounded()) < 0.000_1
        }
        return value.formatted(.number.precision(.fractionLength(decimals ?? 6)).locale(DisplayLocale.numbers(for: locale)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: typeSize.isAccessibilitySize ? 20 : 10) {
            Text("Last 30 days")
                .font(.subheadline.weight(.medium))
            Chart(daily, id: \.dayKey) { day in
                BarMark(x: .value("Day", day.dayKey), y: .value("Cost", day.cost), width: style.columnWidth)
                    .foregroundStyle(style.column(provider))
                    .themeColumn(style.theme.chart)
            }
            .themeCells(style.theme.chart)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: typeSize.isAccessibilitySize ? 2 : nil)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let cost = value.as(Double.self) {
                            style.axis(Text(verbatim: Self.axisLabel(cost, index: value.index)))
                        }
                    }
                }
            }
            .frame(height: 140)
            .accessibilityLabel("Daily spend over the last \(daily.count) days, \(CostFormatter.currency(daily.reduce(0) { $0 + $1.cost })) in total")
        }
        .detailCard()
    }
}

struct CostWindowsSection: View {
    let windows: [ProviderCostDetailModel.WindowLine]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        VStack(alignment: .leading, spacing: 12) {
            Text("Recent windows (est.)")
                .font(.subheadline.weight(.medium))
            ForEach(Array(windows.enumerated()), id: \.offset) { _, window in
                layout {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(window.label).font(.subheadline)
                        Text(window.range)
                            .font(.caption)
                            .foregroundStyle(.themeSecondary)
                    }
                    if !typeSize.isAccessibilitySize { Spacer() }
                    Text(window.value)
                        .font(.subheadline)
                        .monospacedDigit()
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .detailCard()
    }
}

struct CostTopModelSection: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Top model")
                .font(.caption)
                .foregroundStyle(.themeSecondary)
            Text(text)
                .font(.subheadline)
        }
        .detailCard()
    }
}
