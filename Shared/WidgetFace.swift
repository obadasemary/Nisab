import NisabCore
import SwiftUI
import WidgetKit

struct WidgetFace: View {
    @Environment(\.themeStyle) private var style
    let entry: WidgetReadingEntry
    let family: WidgetFamily

    private var providers: [WidgetContent.ProviderEntry] { entry.content.providers }
    private var readingDate: Date? { entry.content.isStale ? entry.content.generatedAt : nil }

    var body: some View {
        Group {
            switch family {
            case .accessoryCircular where providers.count > 1:
                rings(.circle)
            case .accessoryRectangular where providers.count > 1:
                rings(.rectangle)
            case .accessoryCircular:
                WidgetCircle(provider: providers.first, readingDate: readingDate, date: entry.date)
                    .widgetURL(Self.lockScreenLink(providers))
            case .accessoryRectangular:
                rectangle
                    .widgetURL(Self.lockScreenLink(providers))
            case .systemLarge:
                large
                    .widgetURL(WidgetLink.url())
            case .systemExtraLarge:
                extraLarge
                    .widgetURL(WidgetLink.url())
            case .systemMedium:
                home(medium: true)
                    .widgetURL(WidgetLink.url())
            default:
                home(medium: false)
                    .widgetURL(WidgetLink.url(provider: providers.first?.identifier))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    static func lockScreenLink(_ providers: [WidgetContent.ProviderEntry]) -> URL? {
        WidgetLink.url(provider: providers.count > 1 ? nil : providers.first?.identifier)
    }

    private func rings(_ layout: WidgetRings.Layout) -> some View {
        WidgetRings(providers: providers, readingDate: readingDate, date: entry.date, layout: layout)
            .widgetURL(Self.lockScreenLink(providers))
    }

    private func home(medium: Bool) -> some View {
        Group {
            if providers.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "gauge.with.dots.needle.50percent")
                        .font(.title3)
                        .widgetAccentable()
                        .accessibilityHidden(true)
                    Group {
                        if entry.content.hasNoData {
                            Text("Open Nisab to connect your Mac", tableName: "Shared")
                        } else {
                            Text("No providers available", tableName: "Shared")
                        }
                    }
                    .font(.subheadline.weight(.medium))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    if medium, providers.count == 3, style.theme.letters.hasLargeThinNumbers {
                        ViewThatFits(in: [.horizontal, .vertical]) {
                            EqualColumns(spacing: 12) { homeCards(medium: true, hasLargeNumbers: true) }
                            HStack(alignment: .top, spacing: 12) { homeCards(medium: true) }
                        }
                        .frame(maxHeight: .infinity, alignment: .top)
                    } else {
                        HStack(alignment: .top, spacing: 12) { homeCards(medium: medium) }
                    }
                    if let readingDate {
                        readingTime(readingDate)
                            .font(.caption2)
                            .foregroundStyle(.themeSecondary)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .padding(14)
    }

    private func homeCards(medium: Bool, hasLargeNumbers: Bool = false) -> some View {
        ForEach(providers, id: \.identifier) { provider in
            if medium, let url = WidgetLink.url(provider: provider.identifier) {
                Link(destination: url) {
                    card(provider, compact: providers.count == 3, hasLargeNumbers: hasLargeNumbers)
                }
                .buttonStyle(.plain)
            } else {
                card(provider, compact: false)
            }
        }
    }

    private var large: some View {
        Group {
            if providers.isEmpty {
                home(medium: true)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    if providers.count <= 3 {
                        ForEach(providers, id: \.identifier) { provider in
                            largeCard(provider, layout: .wide)
                        }
                    } else if providers.count == 4 {
                        grid(columns: 2, spacing: 16, layout: .home)
                    } else {
                        grid(columns: 3, spacing: 12, layout: .narrow)
                    }
                    if let readingDate {
                        readingTime(readingDate)
                            .font(.caption2)
                            .foregroundStyle(.themeSecondary)
                            .accessibilityHidden(true)
                    }
                }
                .padding(14)
            }
        }
    }

    private var extraLarge: some View {
        Group {
            if providers.isEmpty {
                home(medium: true)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    if providers.count <= 3 {
                        grid(columns: providers.count, rows: 1, spacing: 20, layout: .detailed)
                    } else {
                        grid(columns: providers.count == 4 ? 2 : 3, spacing: 20, layout: .detailed)
                    }
                    if let readingDate {
                        readingTime(readingDate)
                            .font(.caption2)
                            .foregroundStyle(.themeSecondary)
                            .accessibilityHidden(true)
                    }
                }
                .padding(14)
            }
        }
    }

    private func grid(columns: Int, rows: Int = 2, spacing: CGFloat, layout: WidgetProviderCard.Layout) -> some View {
        ForEach(0..<rows, id: \.self) { row in
            HStack(alignment: .top, spacing: spacing) {
                ForEach(0..<columns, id: \.self) { column in
                    let index = row * columns + column
                    if index < providers.count {
                        largeCard(providers[index], layout: layout)
                    } else {
                        Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }

    private func largeCard(_ provider: WidgetContent.ProviderEntry, layout: WidgetProviderCard.Layout) -> some View {
        Group {
            if let url = WidgetLink.url(provider: provider.identifier) {
                Link(destination: url) {
                    WidgetProviderCard(provider: provider, readingDate: readingDate, date: entry.date, layout: layout)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var rectangle: some View {
        Group {
            if let provider = providers.first {
                WidgetProviderCard(provider: provider, readingDate: readingDate, date: entry.date, layout: .rectangle)
            } else {
                Label {
                    if entry.content.hasNoData {
                        Text("Open Nisab to connect", tableName: "Shared")
                    } else {
                        Text("No providers", tableName: "Shared")
                    }
                } icon: {
                    Image(systemName: "gauge.with.dots.needle.50percent")
                }
                .font(.caption)
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
    }

    private func card(_ provider: WidgetContent.ProviderEntry, compact: Bool, hasLargeNumbers: Bool = false) -> some View {
        WidgetProviderCard(
            provider: provider, readingDate: readingDate, date: entry.date, layout: compact ? .narrow : .home, hasOnlyLargeNumbers: hasLargeNumbers
        )
    }

    private func readingTime(_ readingDate: Date) -> some View {
        Text(WidgetReadingDate.formatted(readingDate, relativeTo: entry.date))
            .lineLimit(1)
    }
}

enum WidgetReadingDate {
    static func day(_ date: Date, locale: Locale = DisplayLocale.current) -> String {
        guard locale.isArabic || locale.language.languageCode == .portuguese else { return date.formatted(.display(locale: locale).month(.abbreviated).day()) }
        return locale.displayCalendar().dayAndMonth(date)
    }

    static func formatted(_ date: Date, relativeTo reference: Date, locale: Locale = DisplayLocale.current) -> String {
        let calendar = locale.displayCalendar()
        var format = Date.FormatStyle.display(locale: locale).hour().minute()
        if !calendar.isDate(date, inSameDayAs: reference) {
            format = format.month(.abbreviated).day()
            if calendar.component(.year, from: date) != calendar.component(.year, from: reference) {
                format = format.year()
            }
        }
        return date.formatted(format)
    }
}

extension WidgetContent.WindowEntry {
    func widgetPercent(locale: Locale = DisplayLocale.current) -> String {
        Self.percentText(usedPercent, locale: locale)
    }

    static func percentText(_ usedPercent: Double, locale: Locale) -> String {
        DisplayText.percent(usedPercent, locale: locale)
    }

    func usageText(locale: Locale = DisplayLocale.current) -> String {
        String(localized: LocalizedStringResource(
            "\(label) \(widgetPercent(locale: locale)) used", table: "Shared", locale: locale, comment: "The limit, then a percentage"
        ))
    }
}

extension WidgetContent.ProviderEntry {
    func spokenUsage(isHidden: Bool, locale: Locale = DisplayLocale.current) -> String {
        if let error { return error.message(locale: locale) }
        if windows.isEmpty { return String(localized: LocalizedStringResource("No limits reported", table: "Shared", locale: locale)) }
        if isHidden { return String(localized: LocalizedStringResource("Usage hidden", table: "Shared", locale: locale)) }
        let limits = windows.map { window in
            let usage = window.usageText(locale: locale)
            return window.countdown.map { DisplayText.joined([usage, $0], .comma, locale: locale) } ?? usage
        }
        return DisplayText.joined(limits + [pace?.headline].compactMap(\.self), .comma, locale: locale)
    }
}

private struct EqualColumns: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let gaps = spacing * CGFloat(max(subviews.count - 1, 0))
        let count = CGFloat(max(subviews.count, 1))
        let column = proposal.width.map { max(($0 - gaps) / count, 0) }
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: column, height: nil)) }
        return CGSize(width: proposal.width ?? (sizes.map(\.width).max() ?? 0) * count + gaps, height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let count = CGFloat(max(subviews.count, 1))
        let column = (bounds.width - spacing * (count - 1)) / count
        for (index, subview) in subviews.enumerated() {
            let origin = CGPoint(x: bounds.minX + CGFloat(index) * (column + spacing), y: bounds.minY)
            subview.place(at: origin, proposal: ProposedViewSize(width: column, height: bounds.height))
        }
    }
}
