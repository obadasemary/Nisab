import AppIntents
import NisabCore
import SwiftUI

enum FollowPlace {
    case lockScreen, expanded

    func maximumHeight(hasTopLine: Bool) -> CGFloat {
        switch self {
        case .lockScreen: 160 - 2 * padding
        case .expanded: (hasTopLine ? 100 : 116) - cornerInsets(hasTopLine: hasTopLine).bottom
        }
    }

    func cornerInsets(hasTopLine: Bool) -> EdgeInsets {
        self == .expanded && hasTopLine
            ? EdgeInsets(top: 0, leading: 13, bottom: 5.5, trailing: 13)
            : EdgeInsets(top: 0, leading: 0, bottom: cornerInset, trailing: 0)
    }

    var padding: CGFloat { self == .lockScreen ? 14 : 0 }
    var cornerInset: CGFloat { self == .lockScreen ? 0 : 7 }
}

enum FollowRowsLayout: Hashable {
    case oneLimit(FollowRowView.Layout), twoBars(putsStatusBelow: Bool, keepsWeekSmall: Bool = false), columns
}

struct FollowLockScreenView: View {
    private struct Arrangement: Hashable {
        let layout: FollowRowsLayout
        let spacing: CGFloat
        var minimumRowHeight: CGFloat = 0

        static let bars = [
            Self(layout: .oneLimit(.barAndStatus), spacing: 0, minimumRowHeight: 33),
            Self(layout: .oneLimit(.barAndStatus), spacing: 3),
            Self(layout: .oneLimit(.barAndStatus), spacing: 0),
            Self(layout: .oneLimit(.barOrStatus), spacing: 3),
            Self(layout: .oneLimit(.barOrStatus), spacing: 0),
            Self(layout: .oneLimit(.noBar), spacing: 0)
        ]
        static let short = [4, 2, 0, -2].map { Self(layout: .oneLimit(.short), spacing: $0) }
        static let columns = [4, 1.5, 0, -0.8, -1.4].map { Self(layout: .columns, spacing: $0) }
        static let twoBars = [
            Self(layout: .twoBars(putsStatusBelow: true), spacing: 7),
            Self(layout: .twoBars(putsStatusBelow: true), spacing: 4),
            Self(layout: .twoBars(putsStatusBelow: false), spacing: 7),
            Self(layout: .twoBars(putsStatusBelow: false), spacing: 4)
        ]
        static let closeTwoBars = Self(layout: .twoBars(putsStatusBelow: true), spacing: 3)
        static let smallWeek = Self(layout: .twoBars(putsStatusBelow: false, keepsWeekSmall: true), spacing: 3)
        static let closeSmallWeek = Self(layout: .twoBars(putsStatusBelow: false, keepsWeekSmall: true), spacing: 1)

        @MainActor static func all(_ model: FollowModel, look: FollowLook, size: DynamicTypeSize, place: FollowPlace, hasTopLine: Bool) -> [Self] {
            let isShort = look.layout == .columns || FollowLockScreenView.isShort(providers: model.rows.count)
            let hasLabels = model.rows.contains { $0.week != nil || look.shows != .both && $0.label != nil }
            guard hasLabels else { return isShort ? short : bars }
            guard !isShort else { return columns }
            guard size <= .xLarge else { return (place == .expanded && hasTopLine ? [] : twoBars) + columns }
            guard place == .expanded else { return twoBars + [smallWeek] + columns }
            return twoBars.prefix(2) + [closeTwoBars] + twoBars.dropFirst(2) + [smallWeek, closeSmallWeek] + columns
        }
    }

    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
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

    static func hasTopLine(_ state: FollowState) -> Bool {
        isShort(providers: state.rows.count) || state.rows.count == 3 && state.rows.contains { state.shows(of: $0, isStale: false) == .both }
    }

    var body: some View {
        let model = FollowModel(state, isStale: isStale, isHidden: redactionReasons.contains(.privacy), locale: locale)
        let hasTopLine = Self.hasTopLine(state)
        LimitedSize(height: place.maximumHeight(hasTopLine: hasTopLine)) {
            ViewThatFits(in: .vertical) {
                ForEach(Arrangement.all(model, look: state.look, size: dynamicTypeSize, place: place, hasTopLine: hasTopLine), id: \.self) { arrangement in
                    content(model, arrangement)
                }
            }
        }
        .padding(place.padding)
        .padding(place.cornerInsets(hasTopLine: hasTopLine))
        .dynamicTypeSize(...Self.maximumTextSize(providers: model.rows.count))
    }

    private func content(_ model: FollowModel, _ arrangement: Arrangement) -> some View {
        VStack(alignment: .leading, spacing: arrangement.spacing <= 0 && arrangement.minimumRowHeight == 0 ? 1 : 4) {
            VStack(alignment: .leading, spacing: arrangement.spacing) {
                if arrangement.layout == .columns, model.rows.contains(where: { $0.week != nil }) {
                    FollowColumnsRow(content: .headings, rows: model.rows)
                }
                ForEach(model.rows) { row in
                    link(row) {
                        self.row(row, rows: model.rows, arrangement.layout)
                            .frame(minHeight: arrangement.minimumRowHeight)
                    }
                }
            }
            if let pace = model.pace {
                Label(pace, systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(FollowPaceStyle())
            }
            if place == .lockScreen || !Self.hasTopLine(state) {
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
    private func row(_ row: FollowRowModel, rows: [FollowRowModel], _ layout: FollowRowsLayout) -> some View {
        switch layout {
        case let .oneLimit(layout): FollowRowView(row: row, rows: rows, layout: layout)
        case let .twoBars(putsStatusBelow, keepsWeekSmall): FollowTwoBarRow(row: row, rows: rows, putsStatusBelow: putsStatusBelow, keepsWeekSmall: keepsWeekSmall)
        case .columns: FollowColumnsRow(content: .row(row), rows: rows)
        }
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
