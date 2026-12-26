import Charts
import NisabCore
import SwiftUI

struct QuotaPaceSection: View {
    let series: [QuotaPaceSeries]
    let accent: Color

    static func showsDates(from start: Date, to end: Date) -> Bool {
        end.timeIntervalSince(start) > 3 * 86_400
    }

    static func hasRoomForLabel(at date: Date, from start: Date, to end: Date) -> Bool {
        end.timeIntervalSince(date) >= 0.12 * end.timeIntervalSince(start)
    }

    static func dateLabel(_ date: Date, locale: Locale, timeZone: TimeZone) -> String {
        guard locale.isArabic else {
            return date.formatted(.display(locale: locale, timeZone: timeZone).month(.abbreviated).day())
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.dayAndMonth(date)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Pace", comment: "Chart of usage against the time passed in the window")
                .font(.subheadline.weight(.medium))
            ForEach(Array(series.enumerated()), id: \.offset) { _, item in
                QuotaPaceChart(series: item, accent: accent)
            }
        }
        .detailCard()
    }
}

private struct QuotaPaceChart: View {
    let series: QuotaPaceSeries
    let accent: Color

    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone

    private var caption: String {
        let latest = series.latest
        let label = WindowLabel.text(series.label)
        let used = DisplayText.percent(String(Int(latest.usedPercent.rounded())))
        let expected = DisplayText.percent(String(Int(series.expectedPercent(at: latest.date).rounded())))
        return String(localized: "\(label): \(used) used, \(expected) expected", locale: DisplayLocale.current, comment: "The limit, then two percentages")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Chart {
                ForEach(Array(series.samples.enumerated()), id: \.offset) { _, sample in
                    LineMark(
                        x: .value("Time", sample.date),
                        y: .value("Used", sample.usedPercent),
                        series: .value("Series", "Used")
                    )
                    .foregroundStyle(accent)
                    PointMark(x: .value("Time", sample.date), y: .value("Used", sample.usedPercent))
                        .foregroundStyle(accent)
                        .symbolSize(20)
                }
                LineMark(x: .value("Time", series.start), y: .value("Used", 0.0), series: .value("Series", "Pace"))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                LineMark(x: .value("Time", series.end), y: .value("Used", 100.0), series: .value("Series", "Pace"))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .chartXScale(domain: series.start...series.end)
            .chartYScale(domain: 0.0...100.0)
            .chartPlotStyle { $0.clipped() }
            .chartXAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisTick()
                    if let date = value.as(Date.self), QuotaPaceSection.hasRoomForLabel(at: date, from: series.start, to: series.end) {
                        if QuotaPaceSection.showsDates(from: series.start, to: series.end) {
                            AxisValueLabel {
                                Text(verbatim: QuotaPaceSection.dateLabel(date, locale: locale, timeZone: timeZone))
                                    .fixedSize()
                            }
                        } else {
                            AxisValueLabel()
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(values: [0.0, 50.0, 100.0]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let percent = value.as(Double.self) {
                            Text(verbatim: DisplayText.percent(String(Int(percent)), locale: locale))
                        }
                    }
                }
            }
            .frame(height: 140)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(caption)
            Text(caption)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }
}
