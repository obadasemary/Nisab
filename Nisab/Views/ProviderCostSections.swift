import Charts
import NisabCore
import SwiftUI

struct ProviderCostSections: View {
    let cost: ProviderCostDetailModel
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            CostStatsSection(stats: cost.stats, notes: cost.notes)
            CostDailyChartSection(daily: cost.daily, accent: accent)
            if !cost.windows.isEmpty {
                CostWindowsSection(windows: cost.windows)
            }
            if let topModel = cost.topModel {
                CostTopModelSection(text: topModel)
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
                            .foregroundStyle(.secondary)
                        Text(stat.value)
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                        if let detail = stat.detail {
                            Text(detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            ForEach(notes, id: \.self) { note in
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .detailCard()
    }
}

struct CostDailyChartSection: View {
    let daily: [DailySpend]
    let accent: Color

    @Environment(\.locale) private var locale

    static func axisLabel(_ value: Double, index: Int, locale: Locale) -> String {
        let step = index > 0 ? value / Double(index) : value
        let decimals = (0...6).first { places in
            let scaled = step * pow(10, Double(places))
            return abs(scaled - scaled.rounded()) < 0.000_1
        }
        return value.formatted(.number.precision(.fractionLength(decimals ?? 6)).locale(locale))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Last 30 days")
                .font(.subheadline.weight(.medium))
            Chart(daily, id: \.dayKey) { day in
                BarMark(x: .value("Day", day.dayKey), y: .value("Cost", day.cost))
                    .foregroundStyle(accent)
            }
            .chartXAxis(.hidden)
            .arabicCostAxis(locale)
            .frame(height: 140)
            .accessibilityLabel("Daily spend over the last \(daily.count) days, \(CostFormatter.currency(daily.reduce(0) { $0 + $1.cost })) in total")
        }
        .detailCard()
    }
}

struct CostWindowsSection: View {
    let windows: [ProviderCostDetailModel.WindowLine]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Recent windows (est.)")
                .font(.subheadline.weight(.medium))
            ForEach(Array(windows.enumerated()), id: \.offset) { _, window in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(window.label).font(.subheadline)
                        Text(window.range)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(window.value)
                        .font(.subheadline)
                        .monospacedDigit()
                }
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
                .foregroundStyle(.secondary)
            Text(text)
                .font(.subheadline)
        }
        .detailCard()
    }
}

private extension View {
    @ViewBuilder
    func arabicCostAxis(_ locale: Locale) -> some View {
        if locale.isArabic {
            chartYAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let cost = value.as(Double.self) {
                            Text(verbatim: CostDailyChartSection.axisLabel(cost, index: value.index, locale: locale))
                        }
                    }
                }
            }
        } else {
            self
        }
    }
}
