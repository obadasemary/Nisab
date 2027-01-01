import NisabCore
import SwiftUI

struct FollowRing: View {
    @Environment(\.themeStyle) private var style
    let row: FollowRowModel
    let size: CGFloat

    private var symbol: String? {
        switch row.mark {
        case .none: nil
        case .old: "clock.fill"
        case .waiting: "hourglass"
        case .back: "checkmark"
        }
    }

    var body: some View {
        let line = size * (row.week == nil ? 0.16 : 0.13)
        ZStack {
            circle(row.mark == .back ? 1 : row.fraction, color: row.mark == .back ? style.good : style.provider(row.provider), line: line)
                .opacity(row.isDimmed ? FollowRowView.dimmed : 1)
            if let week = row.week {
                circle(week.fraction, color: style.provider(row.provider), line: line)
                    .padding(line * 1.4)
                    .opacity(week.isDimmed ? FollowRowView.dimmed : 1)
            }
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: size * (row.week == nil ? 0.42 : 0.3), weight: .bold))
                    .foregroundStyle(row.mark == .back ? AnyShapeStyle(style.good) : AnyShapeStyle(.primary))
                    .opacity(row.isDimmed ? FollowRowView.dimmed : 1)
            }
        }
        .frame(width: size, height: size)
    }

    private func circle(_ fraction: Double, color: Color, line: CGFloat) -> some View {
        ZStack {
            Circle()
                .inset(by: line / 2)
                .stroke(.primary.opacity(0.22), lineWidth: line)
            Circle()
                .inset(by: line / 2)
                .trim(from: 0, to: fraction)
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}

struct FollowRowView: View {
    enum Layout: Hashable {
        case barAndStatus, barOrStatus, noBar, short

        var hasBar: Bool { self == .barAndStatus || self == .barOrStatus }
    }

    static let dimmed = 0.55

    @Environment(\.themeStyle) private var style
    @Environment(\.locale) private var locale
    let row: FollowRowModel
    let rulers: FollowRulers
    let layout: Layout

    private var statusInLine: String? {
        switch layout {
        case .barAndStatus: nil
        case .barOrStatus, .noBar: row.status
        case .short: row.shortStatus(locale: locale)
        }
    }
    private var alignsWithOtherRows: Bool { statusInLine == nil && layout != .noBar }
    private var showsPercent: Bool {
        guard statusInLine == nil else { return row.mark == .none && layout != .short }
        return row.percent != nil || alignsWithOtherRows && rulers.percents.widest.contains { $0.row.percent != nil }
    }
    private var showsTime: Bool {
        row.time != nil || alignsWithOtherRows && !rulers.times.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                if layout == .short { symbol }
                name
                if let statusInLine {
                    HStack(spacing: 3) {
                        if layout != .short { FollowMark(row: row) }
                        Text(statusInLine)
                            .lineLimit(1)
                            .minimumScaleFactor(layout == .short ? 0.7 : 0.65)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                } else if layout.hasBar {
                    FollowBar(provider: row.provider, fraction: row.fraction, place: .activity)
                } else {
                    Spacer(minLength: 0)
                }
                if showsPercent { percent }
                if showsTime { time }
            }
            if layout == .barAndStatus, let status = row.status {
                HStack(spacing: 3) {
                    FollowMark(row: row)
                    Text(status)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .font(.caption2)
                .foregroundStyle(.themeSecondary)
            }
        }
        .font(.footnote)
        .opacity(row.isDimmed ? Self.dimmed : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }

    private var name: some View {
        ZStack(alignment: .leading) {
            if alignsWithOtherRows, layout.hasBar {
                ForEach(rulers.titles.others(than: row)) { Text($0.row.title).hidden() }
            }
            Text(row.title)
        }
        .fontWeight(.semibold)
        .lineLimit(1)
        .layoutPriority(1)
    }

    private var percent: some View {
        ZStack(alignment: .trailing) {
            if alignsWithOtherRows {
                ForEach(rulers.percents.others(than: row)) { FollowPercent(row: $0.row).hidden() }
            }
            FollowPercent(row: row)
        }
        .fixedSize()
        .privacySensitive()
    }

    private var time: some View {
        ZStack(alignment: .trailing) {
            if alignsWithOtherRows {
                ForEach(rulers.times.others(than: row)) { mark in
                    if let time = mark.row.time { Self.widest(time, locale: locale).lineLimit(1).hidden() }
                }
            }
            time(row)
        }
        .fixedSize()
        .foregroundStyle(timeStyle)
    }

    @ViewBuilder
    private func time(_ row: FollowRowModel) -> some View {
        switch row.time {
        case let .timer(range): FollowTimer(range: range)
        case let .days(count): Text(FollowRowModel.days(count, locale: locale)).lineLimit(1)
        case nil: EmptyView()
        }
    }

    static func widest(_ time: FollowRowModel.Time, locale: Locale) -> Text {
        switch time {
        case let .timer(range): FollowTimer.widest(range)
        case let .days(count): Text(FollowRowModel.days(count, locale: locale))
        }
    }

    static func widestText(_ time: FollowRowModel.Time, locale: Locale) -> String {
        switch time {
        case let .timer(range): FollowTimer.widestText(range)
        case let .days(count): FollowRowModel.days(count, locale: locale)
        }
    }

    private var timeStyle: AnyShapeStyle {
        guard row.mark == .waiting else { return row.isDimmed ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary) }
        return style.countdown(row.provider)
    }

    @ViewBuilder
    private var symbol: some View {
        Group {
            switch row.mark {
            case .waiting, .back: FollowMark(row: row)
            case .none, .old: FollowRing(row: row.unmarked, size: 13)
            }
        }
        .frame(width: 14)
    }
}
