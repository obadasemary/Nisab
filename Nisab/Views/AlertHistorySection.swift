import NisabCore
import SwiftUI

struct AlertRowModel: Equatable {
    let title: String
    let body: String
    let time: String
    let provider: String
    let isNavigable: Bool

    init(_ event: AlertEvent, providers: Set<String>, timeZone: TimeZone, locale: Locale = DisplayLocale.current) {
        let message = AlertMessage(provider: event.provider, title: event.title, body: event.body)
        title = message?.title(locale: locale) ?? DisplayText.isolated(event.title, locale: locale)
        body = message?.body(locale: locale) ?? DisplayText.isolated(event.body, locale: locale)
        provider = event.provider
        isNavigable = providers.contains(event.provider)
        time = event.firedAt.formatted(.display(locale: locale, timeZone: timeZone).hour().minute())
    }
}

struct AlertHistorySection: View {
    let days: [AlertDay]
    let providers: Set<String>
    var onSelect: ((String) -> Void)?

    static func dayTitle(_ day: Date, timeZone: TimeZone, locale: Locale) -> String {
        day.formatted(.display(locale: locale, timeZone: timeZone).weekday(.wide).month().day())
    }

    var body: some View {
        if days.isEmpty {
            Section("History") {
                Text("No alerts yet")
                    .foregroundStyle(.themeSecondary)
            }
        } else {
            ForEach(days) { day in
                Section(Self.dayTitle(day.day, timeZone: .current, locale: DisplayLocale.current)) {
                    ForEach(day.events) { event in
                        row(AlertRowModel(event, providers: providers, timeZone: .current))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ model: AlertRowModel) -> some View {
        if model.isNavigable, let onSelect {
            Button { onSelect(model.provider) } label: {
                HStack(spacing: 8) {
                    AlertHistoryRow(model: model)
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else if model.isNavigable {
            NavigationLink(value: model.provider) { AlertHistoryRow(model: model) }
        } else {
            AlertHistoryRow(model: model)
        }
    }
}

struct AlertHistoryRow: View {
    let model: AlertRowModel
    @Environment(\.themeStyle) private var style
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(style.provider(model.provider))
                .frame(width: 10, height: 10)
                .padding(.top, 5)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.title).font(.headline)
                Text(model.body).font(.subheadline).foregroundStyle(.themeSecondary)
                if typeSize.isAccessibilitySize { time }
            }
            if !typeSize.isAccessibilitySize {
                Spacer(minLength: 8)
                time
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .wholeText()
        .accessibilityElement(children: .combine)
    }

    private var time: some View {
        Text(model.time)
            .font(.caption)
            .foregroundStyle(.themeSecondary)
    }
}
