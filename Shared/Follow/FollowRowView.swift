import NisabCore
import SwiftUI

struct FollowRing: View {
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
        let line = size * 0.16
        ZStack {
            Circle()
                .inset(by: line / 2)
                .stroke(.primary.opacity(0.22), lineWidth: line)
            Circle()
                .inset(by: line / 2)
                .trim(from: 0, to: row.mark == .back ? 1 : row.fraction)
                .stroke(row.mark == .back ? .green : ProviderStyle.accent(row.provider), style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .environment(\.layoutDirection, .leftToRight)
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.42, weight: .bold))
                    .foregroundStyle(row.mark == .back ? .green : .primary)
            }
        }
        .frame(width: size, height: size)
        .opacity(row.isDimmed ? FollowRowView.dimmed : 1)
    }
}

struct FollowRowView: View {
    enum Layout: Hashable {
        case barAndStatus, barOrStatus, noBar, short

        var hasBar: Bool { self == .barAndStatus || self == .barOrStatus }
    }

    static let dimmed = 0.55

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    let row: FollowRowModel
    let rows: [FollowRowModel]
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
        return row.percent != nil || alignsWithOtherRows && rows.contains { $0.percent != nil }
    }
    private var showsTime: Bool {
        row.time != nil || alignsWithOtherRows && rows.contains { $0.time != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                if layout == .short { symbol }
                name
                if let statusInLine {
                    HStack(spacing: 3) {
                        if layout != .short { statusSymbol }
                        Text(statusInLine)
                            .lineLimit(1)
                            .minimumScaleFactor(layout == .short ? 0.7 : 0.65)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                } else if layout.hasBar {
                    bar
                } else {
                    Spacer(minLength: 0)
                }
                if showsPercent { percent }
                if showsTime { time }
            }
            if layout == .barAndStatus, let status = row.status {
                HStack(spacing: 3) {
                    statusSymbol
                    Text(status)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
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
                ForEach(rows) { Text($0.title).hidden() }
            }
            Text(row.title)
        }
        .fontWeight(.semibold)
        .lineLimit(1)
        .layoutPriority(1)
    }

    private var bar: some View {
        GeometryReader { geometry in
            Capsule()
                .fill(.primary.opacity(0.15))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(ProviderStyle.accent(row.provider))
                        .frame(width: geometry.size.width * row.fraction)
                }
        }
        .frame(minWidth: 40)
        .frame(height: 6)
    }

    private var percent: some View {
        ZStack(alignment: .trailing) {
            if alignsWithOtherRows {
                ForEach(rows) { percent($0).hidden() }
            }
            percent(row)
        }
        .fixedSize()
        .privacySensitive()
    }

    private func percent(_ row: FollowRowModel) -> some View {
        HStack(spacing: 2) {
            if row.mark == .old {
                Image(systemName: "clock.fill")
                    .font(.caption2)
            }
            Text(row.percent ?? "")
                .monospacedDigit()
        }
    }

    private var time: some View {
        ZStack(alignment: .trailing) {
            if alignsWithOtherRows {
                ForEach(rows) { row in
                    if let time = row.time { Self.widest(time, locale: locale).lineLimit(1).hidden() }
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

    private var timeStyle: AnyShapeStyle {
        guard row.mark == .waiting else { return row.isDimmed ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary) }
        return colorScheme == .dark ? AnyShapeStyle(ProviderStyle.accent(row.provider)) : AnyShapeStyle(.primary)
    }

    @ViewBuilder
    private var symbol: some View {
        Group {
            switch row.mark {
            case .waiting, .back: statusSymbol
            case .none, .old: FollowRing(row: row.unmarked, size: 13)
            }
        }
        .frame(width: 14)
    }

    @ViewBuilder
    private var statusSymbol: some View {
        switch row.mark {
        case .waiting: Image(systemName: "hourglass").foregroundStyle(ProviderStyle.accent(row.provider))
        case .back: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .none, .old: EmptyView()
        }
    }
}
