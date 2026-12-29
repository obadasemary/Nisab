import AppIntents
import NisabCore
import SwiftUI

enum FollowPlace {
    case lockScreen, expanded

    func maximumHeight(isShort: Bool) -> CGFloat {
        switch self {
        case .lockScreen: 160 - 2 * padding
        case .expanded: (isShort ? 109 : 116) - cornerInset
        }
    }

    var padding: CGFloat { self == .lockScreen ? 14 : 0 }
    var cornerInset: CGFloat { self == .lockScreen ? 0 : 7 }
}

struct FollowLockScreenView: View {
    private struct Arrangement: Hashable {
        let layout: FollowRowView.Layout
        let spacing: CGFloat
        var minimumRowHeight: CGFloat = 0

        static let bars = [
            Self(layout: .barAndStatus, spacing: 0, minimumRowHeight: 33),
            Self(layout: .barAndStatus, spacing: 3),
            Self(layout: .barAndStatus, spacing: 0),
            Self(layout: .barOrStatus, spacing: 3),
            Self(layout: .barOrStatus, spacing: 0),
            Self(layout: .noBar, spacing: 0)
        ]
        static let short = [Self(layout: .short, spacing: 4), Self(layout: .short, spacing: 2), Self(layout: .short, spacing: 0)]
    }

    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    let state: FollowState
    let isStale: Bool
    let isSample: Bool
    var place = FollowPlace.lockScreen

    static func maximumTextSize(providers: Int) -> DynamicTypeSize {
        switch providers {
        case ...3: .xxxLarge
        case 4: .xxLarge
        default: .xLarge
        }
    }

    static func isShort(providers: Int) -> Bool { providers > 3 }

    var body: some View {
        let model = FollowModel(state, isStale: isStale, isHidden: redactionReasons.contains(.privacy), locale: locale)
        LimitedHeight(maximum: place.maximumHeight(isShort: Self.isShort(providers: model.rows.count))) {
            ViewThatFits(in: .vertical) {
                ForEach(Self.isShort(providers: model.rows.count) ? Arrangement.short : Arrangement.bars, id: \.self) { arrangement in
                    content(model, arrangement)
                }
            }
        }
        .padding(place.padding)
        .padding(.bottom, place.cornerInset)
        .dynamicTypeSize(...Self.maximumTextSize(providers: model.rows.count))
    }

    private func content(_ model: FollowModel, _ arrangement: Arrangement) -> some View {
        VStack(alignment: .leading, spacing: arrangement.spacing == 0 && arrangement.minimumRowHeight == 0 ? 1 : 4) {
            VStack(alignment: .leading, spacing: arrangement.spacing) {
                ForEach(model.rows) { row in
                    link(row) {
                        FollowRowView(row: row, rows: model.rows, layout: arrangement.layout)
                            .frame(minHeight: arrangement.minimumRowHeight)
                    }
                }
            }
            if let pace = model.pace {
                Label(pace, systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(FollowPaceStyle())
            }
            if place == .lockScreen || !Self.isShort(providers: model.rows.count) {
                HStack(spacing: 8) {
                    FollowReadingLabel(text: model.readingTime)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    FollowStopButton(isSample: isSample)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func link(_ row: FollowRowModel, @ViewBuilder content: () -> some View) -> some View {
        if let url = WidgetLink.url(provider: row.provider, isSample: isSample) {
            Link(destination: url, label: content)
                .buttonStyle(.plain)
        } else {
            content()
        }
    }
}

private struct FollowPaceStyle: LabelStyle {
    @Environment(\.colorScheme) private var colorScheme

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.foregroundStyle(.orange)
            configuration.title
                .foregroundStyle(colorScheme == .dark ? AnyShapeStyle(.orange) : AnyShapeStyle(.primary))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .font(.caption)
    }
}

private struct FollowReadingLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .accessibilityHidden(true)
    }
}

struct FollowReadingTime: View {
    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    let state: FollowState
    let isStale: Bool

    var body: some View {
        let model = FollowModel(state, isStale: isStale, isHidden: redactionReasons.contains(.privacy), locale: locale)
        HStack(spacing: 3) {
            Image(systemName: model.isOld ? "clock.fill" : "clock")
            Text(model.shortReadingTime)
                .minimumScaleFactor(0.75)
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .accessibilityHidden(true)
    }
}

struct FollowStopButton: View {
    let isSample: Bool
    var isBesideSensor = false

    var body: some View {
        Button(intent: StopFollowingIntent(isSample: isSample)) {
            Text("Stop", tableName: "Shared", comment: "Live Activity: button that stops following")
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 2)
                .background(.primary.opacity(0.14), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .dynamicTypeSize(...(isBesideSensor ? DynamicTypeSize.large : .xxxLarge))
        .accessibilityLabel(Text("Stop Following", tableName: "Shared", comment: "Read by VoiceOver: button in the Live Activity"))
    }
}
