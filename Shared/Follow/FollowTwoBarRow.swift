import NisabCore
import SwiftUI

struct FollowTwoBarRow: View {
    private enum Line { case first, week }

    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .footnote) private var firstHeight = 16
    @ScaledMetric(relativeTo: .caption2) private var weekHeight = 13
    let row: FollowRowModel
    let rulers: FollowRulers
    let putsStatusBelow: Bool
    var keepsWeekSmall = false

    private var statusInLine: String? {
        switch row.mark {
        case .waiting where row.isBlocked: putsStatusBelow ? nil : row.shortStatus(locale: locale)
        case .waiting where row.percent != nil: nil
        case .old: nil
        case .none, .waiting, .back: row.shortStatus(locale: locale)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            line(.first)
            if row.week != nil { line(.week) }
            if row.isBlocked, putsStatusBelow, let status = row.status {
                HStack(spacing: 3) {
                    FollowMark(row: row)
                    Text(status)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .frame(height: weekHeight)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }

    private func line(_ line: Line) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 6) {
                if line == .first { name } else { titles(rulers.titles.widest).frame(height: 0) }
                label(line)
            }
            .layoutPriority(1)
            if line == .first, let statusInLine {
                HStack(spacing: 3) {
                    FollowMark(row: row)
                    Text(statusInLine)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                FollowBar(provider: row.provider, fraction: fraction(line), height: line == .first ? 6 : 4, minimumWidth: 16)
                    .opacity(dimming(line))
                percent(line)
                time(line)
            }
        }
        .font(line == .first ? .footnote : .caption2)
        .frame(height: line == .first ? firstHeight : keepsWeekSmall ? 13 : weekHeight)
    }

    private var weekSize: PartialRangeThrough<DynamicTypeSize> { ...(keepsWeekSmall ? .large : .xxxLarge) }

    private func fraction(_ line: Line) -> Double {
        line == .first ? row.fraction : row.week?.fraction ?? 0
    }

    private func dimming(_ line: Line) -> Double {
        let isDimmed = line == .first ? row.isDimmed || row.isBlocked : row.week?.isDimmed == true
        return isDimmed ? FollowRowView.dimmed : 1
    }

    private var name: some View {
        ZStack(alignment: .leading) {
            titles(rulers.titles.others(than: row))
            Text(row.title)
        }
        .font(.footnote.weight(.semibold))
        .lineLimit(1)
        .fixedSize()
        .opacity(row.isDimmed ? FollowRowView.dimmed : 1)
    }

    private func titles(_ marks: [FollowRuler.Mark]) -> some View {
        ZStack {
            ForEach(marks) { Text($0.row.title) }
        }
        .font(.footnote.weight(.semibold))
        .lineLimit(1)
        .fixedSize()
        .hidden()
    }

    private func label(_ line: Line) -> some View {
        let text = (line == .first ? row.label : .week)?.text(locale) ?? ""
        return ZStack(alignment: .leading) {
            ForEach(rulers.labels.filter { $0 != text }, id: \.self) { Text($0).hidden() }
            Text(text)
        }
        .font(.caption2)
        .dynamicTypeSize(...(keepsWeekSmall || dynamicTypeSize > .xLarge ? DynamicTypeSize.large : .xLarge))
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .fixedSize()
        .opacity(dimming(line))
    }

    private func percent(_ line: Line) -> some View {
        ZStack(alignment: .trailing) {
            ForEach(line == .first ? rulers.percents.others(than: row) : rulers.percents.widest) { FollowPercent(row: $0.row).font(.footnote).hidden().frame(height: 0) }
            Group {
                if line == .first {
                    FollowPercent(row: row)
                } else {
                    Text(row.week?.percent ?? "").monospacedDigit().dynamicTypeSize(weekSize)
                }
            }
            .opacity(dimming(line))
        }
        .lineLimit(1)
        .fixedSize()
        .privacySensitive()
    }

    private func time(_ line: Line) -> some View {
        ZStack(alignment: .trailing) {
            ForEach(line == .first ? rulers.times.others(than: row) : rulers.times.widest) {
                FollowLimitTime(row: $0.row, isWeek: false, isLive: false).font(.footnote).hidden().frame(height: 0)
            }
            ForEach(rulers.weekTimes.widest) { FollowLimitTime(row: $0.row, isWeek: true, isLive: false).font(.caption2).hidden().frame(height: 0) }
            FollowLimitTime(row: row, isWeek: line == .week, isLive: true)
                .dynamicTypeSize(line == .week ? weekSize : ...(.xxxLarge))
                .opacity(dimming(line))
        }
        .fixedSize()
    }
}

struct FollowBar: View {
    let provider: String
    let fraction: Double
    let height: CGFloat
    var minimumWidth: CGFloat = 40

    var body: some View {
        GeometryReader { geometry in
            Capsule()
                .fill(.primary.opacity(0.15))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(ProviderStyle.accent(provider))
                        .frame(width: geometry.size.width * fraction)
                }
        }
        .frame(minWidth: minimumWidth)
        .frame(height: height)
    }
}

struct FollowPercent: View {
    let row: FollowRowModel

    var body: some View {
        HStack(spacing: 2) {
            if row.mark == .old {
                Image(systemName: "clock.fill")
                    .font(.caption2)
            }
            Text(row.percent ?? "")
                .monospacedDigit()
        }
    }
}

struct FollowMark: View {
    let row: FollowRowModel

    var body: some View {
        switch row.mark {
        case .waiting: Image(systemName: "hourglass").foregroundStyle(ProviderStyle.accent(row.provider))
        case .back: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .none, .old: EmptyView()
        }
    }
}

struct FollowLimitTime: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    let row: FollowRowModel
    let isWeek: Bool
    let isLive: Bool
    var hasMark = true

    static func isWaiting(_ row: FollowRowModel, isWeek: Bool) -> Bool { row.mark == .waiting && row.isBlocked == isWeek }

    private var isWaiting: Bool { Self.isWaiting(row, isWeek: isWeek) }

    var body: some View {
        if let time = row.time(isWeek: isWeek) {
            HStack(spacing: 3) {
                if isWaiting, hasMark { Image(systemName: "hourglass").imageScale(.small) }
                if isLive, case let .timer(range) = time {
                    FollowTimer(range: range)
                } else {
                    FollowRowView.widest(time, locale: locale)
                }
            }
            .lineLimit(1)
            .foregroundStyle(style)
        }
    }

    private var style: AnyShapeStyle {
        guard isWaiting, !isWeek else { return AnyShapeStyle(.secondary) }
        return colorScheme == .dark ? AnyShapeStyle(ProviderStyle.accent(row.provider)) : AnyShapeStyle(.primary)
    }
}
