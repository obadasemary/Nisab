import NisabCore
import SwiftUI
import WidgetKit

struct WidgetCircle: View {
    @Environment(\.locale) private var locale
    @Environment(\.themeStyle) private var style
    @Environment(\.redactionReasons) private var redactionReasons
    let provider: WidgetContent.ProviderEntry?
    let readingDate: Date?
    let date: Date

    var body: some View {
        GeometryReader { geometry in
            face(isSmall: min(geometry.size.width, geometry.size.height) < 70)
        }
    }

    private func face(isSmall: Bool) -> some View {
        ZStack {
            AccessoryWidgetBackground()
            Circle().strokeBorder(.primary.opacity(0.18), lineWidth: 3)
            if let provider, let window = provider.windows.first {
                gauge(provider, window: window, isSmall: isSmall)
                    .accessibilityLabel(provider.title)
                    .accessibilityValue(accessibilityReading(window))
            } else if let provider {
                let isUnavailable = provider.error == .unavailable
                let reason = provider.error?.message(locale: locale) ?? String(localized: LocalizedStringResource("No limits reported", table: "Shared", locale: locale))
                (isUnavailable ? Text("Unavailable", tableName: "Shared") : Text("No usage", tableName: "Shared"))
                    .font(isSmall ? .system(size: 8) : .caption2)
                    .padding(.horizontal, isSmall ? 5 : locale.language.languageCode == .english ? 0 : 8)
                    .accessibilityLabel(Text(verbatim: DisplayText.joined([provider.title, reason], .comma, locale: locale)))
            } else {
                Text("Open Nisab", tableName: "Shared")
                    .font(isSmall ? .system(size: 8, weight: .medium) : .caption2.weight(.medium))
                    .padding(.horizontal, isSmall ? 5 : 0)
                    .accessibilityLabel(Text("Open Nisab to connect your Mac", tableName: "Shared"))
            }
        }
        .multilineTextAlignment(.center)
        .fontDesign(design)
        .padding(2)
    }

    private var design: Font.Design? {
        let design = style.design(for: locale)
        return design == .monospaced ? nil : design
    }

    private func gauge(_ provider: WidgetContent.ProviderEntry, window: WidgetContent.WindowEntry, isSmall: Bool) -> some View {
        ZStack {
            Circle()
                .inset(by: 1.5)
                .trim(from: 0, to: window.fraction)
                .stroke(style.provider(provider.identifier), lineWidth: 3)
                .rotationEffect(.degrees(-90))
                .environment(\.layoutDirection, .leftToRight)
                .opacity(redactionReasons.contains(.privacy) ? 0 : 1)
                .widgetAccentable()
                .privacySensitive()
            VStack(spacing: 0) {
                caption(provider, isSmall: isSmall)
                    .minimumScaleFactor(isSmall ? 0.6 : 1)
                    .frame(maxWidth: isSmall ? 34 : nil)
                Text(window.widgetPercent(locale: locale))
                    .font(.headline.monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(isSmall ? 0.6 : 1)
                    .frame(maxWidth: isSmall ? 38 : nil)
                    .privacySensitive()
                if !isSmall { footer(window) }
            }
            .padding(.horizontal, 6)
        }
        .accessibilityElement(children: .ignore)
    }

    static func oldReading(_ readingDate: Date?, at date: Date, isSmall: Bool, locale: Locale) -> String? {
        guard let readingDate else { return nil }
        guard locale.displayCalendar().isDate(readingDate, inSameDayAs: date) else {
            return WidgetReadingDate.day(readingDate, locale: locale)
        }
        return isSmall ? readingDate.formatted(.display(locale: locale).hour().minute()) : nil
    }

    private func caption(_ provider: WidgetContent.ProviderEntry, isSmall: Bool) -> some View {
        Group {
            if let reading = Self.oldReading(readingDate, at: date, isSmall: isSmall, locale: locale) {
                Text(reading)
                    .foregroundStyle(.themeSecondary)
            } else {
                Text(provider.title)
            }
        }
        .font(.caption2.weight(.medium))
        .lineLimit(1)
    }

    private func footer(_ window: WidgetContent.WindowEntry) -> some View {
        Group {
            if let readingDate {
                Text(readingDate.formatted(.display(locale: locale).hour().minute()))
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: locale.language.languageCode == .english ? nil : 44)
            } else if let reset = window.resetsAt, reset.timeIntervalSince(date) > 60 {
                Text(CountdownFormatter.short(reset, now: date, locale: locale))
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: locale.language.languageCode == .english ? nil : 48)
            }
        }
        .font(.caption2)
        .foregroundStyle(.themeSecondary)
        .lineLimit(1)
    }

    private func accessibilityReading(_ window: WidgetContent.WindowEntry) -> Text {
        let usage = redactionReasons.contains(.privacy) ? String(localized: LocalizedStringResource("Usage hidden", table: "Shared", locale: locale)) : window.usageText(locale: locale)
        let reading = window.countdown.map { DisplayText.joined([usage, $0], .comma, locale: locale) } ?? usage
        guard let readingDate else { return Text(reading) }
        let formatted = WidgetReadingDate.formatted(readingDate, relativeTo: date, locale: locale)
        return Text("\(reading), last reading \(formatted)", tableName: "Shared", comment: "Read by VoiceOver: a provider or its usage, then the time of the reading")
    }
}
