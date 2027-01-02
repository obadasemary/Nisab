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
        let steps: [FollowSteps.Step]

        init(_ layout: FollowRowsLayout, _ spacings: [CGFloat], minimumRowHeight: CGFloat? = nil) {
            self.layout = layout
            steps = (minimumRowHeight.map { [.init(spacing: 0, minimumRowHeight: $0)] } ?? []) + spacings.map { .init(spacing: $0) }
        }

        static let bars = [
            Self(.oneLimit(.barAndStatus), [3, 0], minimumRowHeight: 33), Self(.oneLimit(.barOrStatus), [3, 0]), Self(.oneLimit(.noBar), [0])
        ]
        static let short = [Self(.oneLimit(.short), [4, 2, 0, -2])]
        static let columns = [Self(.columns, [4, 1.5, 0, -0.8, -1.4])]

        static func twoBars(_ model: FollowModel, closest: [CGFloat] = []) -> [Self] {
            let below = Self(.twoBars(putsStatusBelow: true), [7, 4] + closest)
            return model.rows.contains(where: \.isBlocked) ? [below, Self(.twoBars(putsStatusBelow: false), [7, 4])] : [below]
        }

        static func smallWeek(_ spacings: [CGFloat]) -> [Self] {
            [Self(.twoBars(putsStatusBelow: false, keepsWeekSmall: true), spacings)]
        }

        @MainActor static func all(_ model: FollowModel, look: FollowLook, size: DynamicTypeSize, place: FollowPlace, hasTopLine: Bool) -> [Self] {
            let isShort = look.layout == .columns || FollowLockScreenView.isShort(providers: model.rows.count)
            let hasLabels = model.rows.contains { $0.week != nil || look.shows != .both && $0.label != nil }
            guard hasLabels else { return isShort ? short : bars }
            guard !isShort else { return columns }
            guard size <= .xLarge else { return (place == .expanded && hasTopLine ? [] : twoBars(model)) + columns }
            guard place == .expanded else { return twoBars(model) + smallWeek([3]) + columns }
            return twoBars(model, closest: [3]) + smallWeek([3, 1]) + columns
        }
    }

    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var nameHeight: CGFloat = 20
    @ScaledMetric(relativeTo: .caption2) private var statusHeight: CGFloat = 15
    @ScaledMetric(relativeTo: .caption) private var paceHeight: CGFloat = 20
    @ScaledMetric(relativeTo: .caption) private var footerHeight: CGFloat = 24
    let state: FollowState
    let isStale: Bool
    let isSample: Bool
    var place = FollowPlace.lockScreen
    var offersContinue = false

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
        let arrangements = arrangements(model, hasTopLine: hasTopLine)
        LimitedSize(height: place.maximumHeight(hasTopLine: hasTopLine)) {
            if arrangements.count == 1 {
                content(model, arrangements[0])
            } else {
                ViewThatFits(in: .vertical) {
                    ForEach(arrangements, id: \.self) { content(model, $0) }
                }
            }
        }
        .padding(place.padding)
        .padding(place.cornerInsets(hasTopLine: hasTopLine))
        .dynamicTypeSize(...Self.maximumTextSize(providers: model.rows.count))
    }

    private func arrangements(_ model: FollowModel, hasTopLine: Bool) -> [Arrangement] {
        let all = Arrangement.all(model, look: state.look, size: dynamicTypeSize, place: place, hasTopLine: hasTopLine)
        guard let first = all.first, all.count > 1, let step = first.steps.last else { return all }
        let parts = [model.pace == nil ? nil : paceHeight, hasFooter ? footerHeight : nil].compactMap(\.self)
        let height = step.height(rows: model.rows.map { highest($0, first.layout) }, parts: parts)
        return height <= place.maximumHeight(hasTopLine: hasTopLine) ? [first] : all
    }

    private func highest(_ row: FollowRowModel, _ layout: FollowRowsLayout) -> CGFloat {
        switch layout {
        case .oneLimit: nameHeight + (row.status == nil ? 0 : statusHeight)
        case .twoBars, .columns: nameHeight + (row.week == nil ? 0 : statusHeight) + (row.isBlocked ? statusHeight : 0)
        }
    }

    private var hasFooter: Bool { place == .lockScreen || !Self.hasTopLine(state) }

    private func content(_ model: FollowModel, _ arrangement: Arrangement) -> some View {
        FollowSteps(steps: arrangement.steps) {
            rows(model, arrangement.layout)
            if let pace = model.pace {
                Label(pace, systemImage: "exclamationmark.triangle.fill")
                    .labelStyle(FollowPaceStyle())
                    .layoutValue(key: FollowPart.self, value: true)
            }
            if hasFooter {
                footer(model).layoutValue(key: FollowPart.self, value: true)
            }
        }
    }

    @ViewBuilder
    private func footer(_ model: FollowModel) -> some View {
        if offersContinue, place == .lockScreen {
            FollowContinueFooter(isSample: isSample) {
                FollowReadingLabel(text: model.readingTime)
            } shortReading: {
                FollowReadingTime(state: state, isStale: isStale)
            }
        } else {
            HStack(spacing: 8) {
                FollowReadingLabel(text: model.readingTime)
                    .frame(maxWidth: .infinity, alignment: .leading)
                FollowStopButton(isSample: isSample)
            }
        }
    }

    @ViewBuilder
    private func rows(_ model: FollowModel, _ layout: FollowRowsLayout) -> some View {
        switch layout {
        case let .oneLimit(layout):
            let rulers = FollowRulers(model.rows, locale: locale)
            ForEach(model.rows) { row in
                link(row) { FollowRowView(row: row, rulers: rulers, layout: layout) }
            }
        case let .twoBars(putsStatusBelow, keepsWeekSmall):
            let rulers = FollowRulers(model.rows, locale: locale)
            ForEach(model.rows) { row in
                link(row) { FollowTwoBarRow(row: row, rulers: rulers, putsStatusBelow: putsStatusBelow, keepsWeekSmall: keepsWeekSmall) }
            }
        case .columns:
            let rulers = FollowColumnsRow.Rulers(model.rows, locale: locale)
            if rulers.hasHeadings { FollowColumnsRow(content: .headings, rulers: rulers) }
            ForEach(model.rows) { row in
                link(row) { FollowColumnsRow(content: .row(row), rulers: rulers) }
            }
        }
    }

    @ViewBuilder
    private func link(_ row: FollowRowModel, @ViewBuilder content: () -> some View) -> some View {
        let content = content().fixedSize(horizontal: false, vertical: true).frame(maxHeight: .infinity)
        if let url = WidgetLink.url(provider: row.provider, isSample: isSample) {
            content
                .accessibilityHidden(true)
                .overlay {
                    Link(destination: url) { Color.clear.contentShape(.rect) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(row.spoken)
                }
        } else {
            content
        }
    }
}

private struct FollowPaceStyle: LabelStyle {
    @Environment(\.themeStyle) private var style

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.foregroundStyle(style.warning)
            configuration.title
                .foregroundStyle(style.warningText)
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
            .foregroundStyle(.themeSecondary)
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
        .foregroundStyle(.themeSecondary)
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
                .followCapsule()
        }
        .buttonStyle(.plain)
        .fixedSize()
        .dynamicTypeSize(...(isBesideSensor ? DynamicTypeSize.large : .xxxLarge))
        .accessibilityLabel(Text("Stop Following", tableName: "Shared", comment: "Read by VoiceOver: button in the Live Activity"))
    }
}
