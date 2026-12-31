import NisabCore
import SwiftUI

struct FollowCompactView: View {
    enum Side { case leading, trailing, minimal }

    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    let state: FollowState
    let isStale: Bool
    let side: Side
    var isNarrow = false

    var body: some View {
        let model = FollowModel(state, isStale: isStale, isHidden: redactionReasons.contains(.privacy), locale: locale)
        content(model)
            .font(.system(size: 13, weight: .semibold))
            .lineLimit(1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.spoken)
            .accessibilityHidden(side == .trailing)
    }

    @ViewBuilder
    private func content(_ model: FollowModel) -> some View {
        switch side {
        case .minimal:
            if let first = model.rows.first { FollowRing(row: first, size: 24) }
        case .leading:
            if let first = model.rows.first { leading(first, isAlone: model.rows.count == 1) }
        case .trailing:
            trailing(model.rows, clock: model.oldReadingClock)
        }
    }

    @ViewBuilder
    private func leading(_ row: FollowRowModel, isAlone: Bool) -> some View {
        if isNarrow || state.look.compact == .rings {
            FollowRing(row: row, size: 24)
        } else if FollowCompactStack.fits(row) {
            FollowCompactStack(row: row, showsCountdown: !isAlone)
        } else if isAlone {
            figure(row)
        } else {
            countdownOrFigure(row)
        }
    }

    @ViewBuilder
    private func trailing(_ rows: [FollowRowModel], clock: String?) -> some View {
        if rows.count == 1 {
            alone(rows[0], clock: clock)
        } else if isNarrow || rows.count == 2 && state.look.compact == .rings {
            FollowRing(row: rows[1], size: 24)
        } else if rows.count == 2 {
            countdownOrFigure(rows[1])
        } else {
            HStack(spacing: 6) {
                ForEach(rows.dropFirst().prefix(2)) { FollowRing(row: $0, size: 22) }
            }
        }
    }

    @ViewBuilder
    private func countdownOrFigure(_ row: FollowRowModel) -> some View {
        if FollowCompactStack.fits(row) {
            FollowCompactStack(row: row, showsCountdown: true)
        } else if let timer = row.countdown {
            FollowCompactCountdown(range: timer, row: row)
        } else {
            figure(row)
        }
    }

    @ViewBuilder
    private func alone(_ row: FollowRowModel, clock: String?) -> some View {
        if isNarrow {
            if let number = row.number {
                Text(verbatim: number)
                    .monospacedDigit()
                    .fixedSize()
                    .opacity(row.isDimmed ? FollowRowView.dimmed : 1)
                    .privacySensitive()
            }
        } else if let clock {
            Text(clock)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: 52)
                .fixedSize(horizontal: false, vertical: true)
                .opacity(FollowRowView.dimmed)
        } else if state.look.besideOne == .resetTimer || row.mark == .waiting {
            switch row.time {
            case let .timer(range): FollowCompactCountdown(range: range, row: row)
            case let .days(count): Text(DisplayDuration.short(.days(count, hours: 0), locale: locale)).fixedSize()
            case nil: EmptyView()
            }
        }
    }

    private func figure(_ row: FollowRowModel) -> some View {
        HStack(spacing: 3) {
            FollowRing(row: row, size: row.mark == .waiting || row.mark == .back ? 22 : 16)
            if row.mark == .none || row.mark == .old, let percent = row.percent {
                Text(percent)
                    .monospacedDigit()
                    .fixedSize()
                    .opacity(row.isDimmed ? FollowRowView.dimmed : 1)
                    .privacySensitive()
            }
        }
    }
}

struct FollowCompactMargin: ViewModifier {
    static let width: CGFloat = 7
    static let narrowWidth: CGFloat = 2

    @Environment(\.layoutDirection) private var layoutDirection
    let side: FollowCompactView.Side
    var isNarrow = false

    func body(content: Content) -> some View {
        content.padding(edges, side == .minimal ? 0 : isNarrow ? Self.narrowWidth : Self.width)
    }

    private var edges: Edge.Set {
        guard layoutDirection == .leftToRight else { return .horizontal }
        return side == .leading ? .leading : .trailing
    }
}

extension FollowRowModel {
    var countdown: ClosedRange<Date>? {
        guard mark == .waiting, case let .timer(range) = time else { return nil }
        return range
    }
}
