import Charts
import NisabCore
import SwiftUI

struct CostHeadlineSection: View {
    let model: CostTabModel
    @Environment(\.themeStyle) private var style
    @State private var selectedDay: String?

    private var selection: CostTabModel.Line? { model.showsHistory ? selectedDay.flatMap { model.dayLabels[$0] } : nil }

    private var accents: [AnyShapeStyle] { model.providers.map { style.column($0.provider) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(selection?.value ?? model.headline)
                .themeNumber(.total)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(selection?.label ?? model.subtitle).font(.caption).foregroundStyle(.themeSecondary).fixedSize(horizontal: false, vertical: true)
            if let comparison = model.comparison { Text(comparison).font(.subheadline).foregroundStyle(.themeSecondary) }
            if model.showsHistory {
                chart
                HStack(alignment: .top) {
                    Text(model.firstDate)
                    Spacer()
                    Text(model.lastDate)
                }
                .font(.caption)
                .foregroundStyle(.themeSecondary)
            }
            if let caption = model.caption { Text(caption).font(.caption).foregroundStyle(.themeSecondary).fixedSize(horizontal: false, vertical: true) }
            if let caption = model.historyCaption { Text(caption).font(.caption).foregroundStyle(.themeSecondary).fixedSize(horizontal: false, vertical: true) }
        }
        .detailCard()
    }

    private var chart: some View {
        let ends = model.columnEnds
        return Chart {
            ForEach(model.chart) { entry in
                BarMark(x: .value("Day", entry.dayKey), y: .value("Usage", entry.value), width: style.columnWidth)
                    .foregroundStyle(by: .value("Provider", entry.provider))
                    .themeColumn(style.theme.chart, isTop: ends.top.contains(entry.id), isBottom: ends.bottom.contains(entry.id))
                    .accessibilityLabel(Text(verbatim: DisplayText.joined([entry.label, entry.provider], .comma)))
                    .accessibilityValue(entry.formattedValue)
            }
            if let selectedDay, selection != nil {
                RuleMark(x: .value("Selected day", selectedDay)).foregroundStyle(style.secondary)
            }
            ThemeBaseline(style: style)
        }
        .themeCells(style.theme.chart)
        .chartForegroundStyleScale(domain: model.providerNames, range: accents)
        .chartXScale(domain: model.chartDays)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartXSelection(value: $selectedDay)
        .frame(height: 160)
        .accessibilityLabel(Text(
            "Daily usage, \(model.subtitle), \(model.headline) in total",
            comment: "Read by VoiceOver: what is shown and the period, then the total"
        ))
    }
}

struct CostContent: View {
    let model: CostTabModel
    let measure: CostMeasure

    var body: some View {
        CostHeadlineSection(model: model).scrollSection("headline").cardColumn(.leading)
        CostOverviewSection(lines: model.overview).scrollSection("overview").cardColumn(.leading)
        CostShareSection(lines: model.shares, providers: model.providers, measure: measure).scrollSection("shares").cardColumn(.trailing)
        if !model.tokenTypes.isEmpty { CostTokenTypesSection(lines: model.tokenTypes).scrollSection("tokenTypes").cardColumn(.trailing) }
        CostBreakdownSection(model: model).scrollSection("breakdown").cardColumn(.trailing)
    }
}
