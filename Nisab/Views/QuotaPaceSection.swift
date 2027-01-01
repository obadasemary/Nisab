import Charts
import NisabCore
import SwiftUI

struct QuotaPaceSection: View {
    let series: [QuotaPaceSeries]
    let accent: Color

    static func showsDates(from start: Date, to end: Date) -> Bool {
        end.timeIntervalSince(start) > 3 * 86_400
    }

    static func showsOnlyHours(from start: Date, to end: Date) -> Bool {
        (4 * 3_600...86_400).contains(end.timeIntervalSince(start))
    }

    static func hasRoom(for label: String, at date: Date, from start: Date, to end: Date, plotWidth: CGFloat, typeSize: DynamicTypeSize) -> Bool {
        plotWidth * end.timeIntervalSince(date) / end.timeIntervalSince(start) >= width(of: label, typeSize: typeSize)
    }

    static func labelStep(for labels: [String], count: Int, plotWidth: CGFloat, typeSize: DynamicTypeSize) -> Int {
        let widest = labels.map { width(of: $0, typeSize: typeSize) }.max() ?? 0
        return max(1, Int((widest * CGFloat(count + 1) / plotWidth).rounded(.up)))
    }

    private static func width(of label: String, typeSize: DynamicTypeSize) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))
        return label.size(withAttributes: [.font: UIFont.preferredFont(forTextStyle: .caption2, compatibleWith: traits)]).width + 4
    }

    static func hourLabel(_ date: Date, locale: Locale, timeZone: TimeZone) -> String {
        date.formatted(.display(locale: locale, timeZone: timeZone).hour())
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

    @Environment(\.themeStyle) private var style
    @Environment(\.locale) private var locale
    @Environment(\.timeZone) private var timeZone
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var plotWidth: CGFloat?

    private var showsDates: Bool { QuotaPaceSection.showsDates(from: series.start, to: series.end) }

    private var showsOnlyHours: Bool { QuotaPaceSection.showsOnlyHours(from: series.start, to: series.end) }

    private func label(_ date: Date) -> String {
        showsDates
            ? QuotaPaceSection.dateLabel(date, locale: locale, timeZone: timeZone)
            : QuotaPaceSection.hourLabel(date, locale: locale, timeZone: timeZone)
    }

    private var possibleLabels: [String] {
        stride(from: series.start, through: series.end, by: showsDates ? 86_400 : 3_600).map(label)
    }

    private func hasRoom(at date: Date, _ value: AxisValue) -> Bool {
        guard let plotWidth, plotWidth > 0 else { return true }
        if typeSize.isAccessibilitySize {
            let step = QuotaPaceSection.labelStep(for: possibleLabels, count: value.count, plotWidth: plotWidth, typeSize: typeSize)
            guard value.index.isMultiple(of: step) else { return false }
        }
        return QuotaPaceSection.hasRoom(for: label(date), at: date, from: series.start, to: series.end, plotWidth: plotWidth, typeSize: typeSize)
    }

    private var caption: String {
        let latest = series.latest
        let label = WindowLabel.text(series.label)
        let used = DisplayText.percent(String(Int(latest.usedPercent.rounded())))
        let expected = DisplayText.percent(String(Int(series.expectedPercent(at: latest.date).rounded())))
        return String(localized: "\(label): \(used) used, \(expected) expected", locale: DisplayLocale.current, comment: "The limit, then two percentages")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: typeSize.isAccessibilitySize ? 20 : 8) {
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
                    .foregroundStyle(style.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                LineMark(x: .value("Time", series.end), y: .value("Used", 100.0), series: .value("Series", "Pace"))
                    .foregroundStyle(style.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .chartXScale(domain: series.start...series.end)
            .chartYScale(domain: 0.0...100.0)
            .chartPlotStyle { $0.clipped() }
            .chartXAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisTick()
                    if let date = value.as(Date.self), hasRoom(at: date, value) {
                        if showsDates || showsOnlyHours || typeSize.isAccessibilitySize {
                            AxisValueLabel {
                                style.axis(Text(verbatim: label(date)))
                                    .fixedSize()
                                    .frame(width: typeSize.isAccessibilitySize ? 1 : nil, alignment: .leading)
                            }
                        } else {
                            if style.hasSystemMarks { AxisValueLabel() } else { AxisValueLabel().foregroundStyle(style.secondary) }
                        }
                    }
                }
            }
            .chartYAxis {
                AxisMarks(values: [0.0, 50.0, 100.0]) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let percent = value.as(Double.self) {
                            style.axis(Text(verbatim: DisplayText.percent(String(Int(percent)), locale: locale)))
                        }
                    }
                }
            }
            .chartBackground { proxy in
                Color.clear.onChange(of: proxy.plotSize.width, initial: true) { _, width in plotWidth = width }
            }
            .frame(height: 140)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(caption)
            Text(caption)
                .font(.caption)
                .foregroundStyle(.themeSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
        }
    }
}
