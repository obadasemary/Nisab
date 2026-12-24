import NisabCore
import SwiftUI
import WidgetKit

struct WidgetProviderCard: View {
    enum Layout {
        case wide
        case home
        case narrow
        case rectangle
        case detailed

        var usesLargeText: Bool { self == .home || self == .wide || self == .detailed }

        var spacing: CGFloat {
            switch self {
            case .rectangle: 4
            case .detailed: 4
            default: 7
            }
        }
    }

    struct Amount: Hashable {
        let limits: Int
        var showsPace = false
        let showsCountdown: Bool

        static let standard = [
            Self(limits: 2, showsCountdown: true),
            Self(limits: 2, showsCountdown: false),
            Self(limits: 1, showsCountdown: false),
            Self(limits: 0, showsCountdown: false)
        ]

        static func detailed(limitCount: Int) -> [Self] {
            stride(from: max(2, limitCount), through: 2, by: -1).map { Self(limits: $0, showsPace: true, showsCountdown: true) } + standard
        }
    }

    @Environment(\.redactionReasons) private var redactionReasons
    let provider: WidgetContent.ProviderEntry
    let readingDate: Date?
    let date: Date
    let layout: Layout

    var body: some View {
        ViewThatFits(in: .vertical) {
            ForEach(amounts, id: \.self) { amount in
                rows(amount)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(provider.spokenUsage(isHidden: redactionReasons.contains(.privacy)))
    }

    private var amounts: [Amount] {
        layout == .detailed ? Amount.detailed(limitCount: provider.windows.count) : Amount.standard
    }

    private func rows(_ amount: Amount) -> some View {
        VStack(alignment: .leading, spacing: layout.spacing) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(provider.title)
                    .font(layout.usesLargeText ? .headline : .subheadline.weight(.semibold))
                    .lineLimit(1)
                    .layoutPriority(1)
                if layout == .rectangle, let readingDate {
                    Spacer(minLength: 0)
                    Text(WidgetReadingDate.formatted(readingDate, relativeTo: date))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            if let error = provider.error {
                Text(error.message())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if provider.windows.isEmpty {
                Text("No limits reported", tableName: "Shared")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                if layout == .wide {
                    HStack(alignment: .top, spacing: 16) {
                        windows(amount)
                    }
                } else {
                    windows(amount)
                }
                if amount.showsPace, let pace = provider.pace {
                    WidgetPaceLine(pace: pace)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func windows(_ amount: Amount) -> some View {
        ForEach(Array(provider.windows.prefix(amount.limits).enumerated()), id: \.offset) { _, window in
            WidgetWindowRow(window: window, provider: provider.identifier, date: date, layout: layout, showCountdown: amount.showsCountdown)
        }
    }

    private var accessibilityLabel: Text {
        let name = Text(provider.title)
        guard let readingDate else { return name }
        let formatted = WidgetReadingDate.formatted(readingDate, relativeTo: date)
        return Text("\(provider.title), last reading \(formatted)", tableName: "Shared", comment: "Read by VoiceOver: a provider or its usage, then the time of the reading")
    }
}

private struct WidgetWindowRow: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    @Environment(\.redactionReasons) private var redactionReasons
    let window: WidgetContent.WindowEntry
    let provider: String
    let date: Date
    let layout: WidgetProviderCard.Layout
    let showCountdown: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: layout == .rectangle ? 2 : 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(DisplayText.isolated(window.label))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if layout == .rectangle, showCountdown, let reset = window.resetsAt, reset.timeIntervalSince(date) > 60 {
                    Text(CountdownFormatter.short(reset, now: date))
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                }
                Text(window.widgetPercent())
                    .monospacedDigit()
                    .fixedSize()
                    .privacySensitive()
            }
            .font(layout.usesLargeText ? .caption : .caption2)
            bar
            if layout != .rectangle, showCountdown, let countdown = window.countdown {
                ViewThatFits(in: .horizontal) {
                    Text(countdown).fixedSize(horizontal: true, vertical: false)
                    if let reset = window.resetsAt {
                        Text(CountdownFormatter.short(reset, now: date)).lineLimit(1)
                    }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
    }

    private var bar: some View {
        GeometryReader { geometry in
            Capsule()
                .fill(.primary.opacity(0.13))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(renderingMode == .fullColor ? ProviderStyle.accent(provider) : Color.primary)
                        .frame(width: geometry.size.width * window.fraction)
                        .opacity(redactionReasons.contains(.privacy) ? 0 : 1)
                        .widgetAccentable()
                }
        }
        .frame(height: layout == .rectangle ? 3 : 5)
        .privacySensitive()
        .accessibilityHidden(true)
    }
}
