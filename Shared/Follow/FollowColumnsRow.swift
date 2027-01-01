import NisabCore
import SwiftUI

struct FollowColumnsRow: View {
    enum Content { case headings, row(FollowRowModel) }

    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .footnote) private var height = 16
    let content: Content
    let rows: [FollowRowModel]

    private var session: String {
        let names = Set(rows.filter { $0.week != nil }.compactMap(\.label))
        return (names.count == 1 ? names.first : .session)?.text(locale) ?? ""
    }

    var body: some View {
        switch content {
        case .headings:
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                column(isWeek: false) { heading(session) }
                column(isWeek: true) { heading(FollowLimitName.week.text(locale)) }
                time(nil)
            }
            .font(.footnote)
            .frame(height: 13)
            .accessibilityHidden(true)
        case let .row(row):
            line(row)
                .font(.footnote)
                .frame(height: height)
                .opacity(row.isDimmed ? FollowRowView.dimmed : 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.spoken)
        }
    }

    private func line(_ row: FollowRowModel) -> some View {
        HStack(spacing: 6) {
            Group {
                switch row.mark {
                case .waiting, .back: FollowMark(row: row)
                case .none, .old: FollowRing(row: row.unmarked, size: 13)
                }
            }
            .frame(width: 14)
            Text(row.title)
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .layoutPriority(1)
            if let status = status(row) {
                Text(status)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else {
                Spacer(minLength: 0)
                values(row)
                time(row)
            }
        }
    }

    private func status(_ row: FollowRowModel) -> String? {
        row.mark == .waiting && !row.isBlocked && row.percent != nil ? nil : row.shortStatus(locale: locale)
    }

    @ViewBuilder
    private func values(_ row: FollowRowModel) -> some View {
        if let week = row.week {
            column(isWeek: false) { FollowPercent(row: row) }
            column(isWeek: true) { Text(week.percent).monospacedDigit() }
        } else {
            HStack(spacing: 4) {
                if let label = row.label { heading(label.text(locale)) }
                FollowPercent(row: row)
            }
            .fixedSize()
            .privacySensitive()
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .dynamicTypeSize(...DynamicTypeSize.large)
            .foregroundStyle(.themeSecondary)
            .lineLimit(1)
    }

    private func column(isWeek: Bool, @ViewBuilder content: () -> some View) -> some View {
        ZStack(alignment: .trailing) {
            heading(isWeek ? FollowLimitName.week.text(locale) : session).hidden().frame(height: 0)
            ForEach(rows.filter { $0.week != nil }) { row in
                Group {
                    if isWeek { Text(row.week?.percent ?? "").monospacedDigit() } else { FollowPercent(row: row) }
                }
                .hidden()
                .frame(height: 0)
            }
            content()
        }
        .fixedSize()
        .privacySensitive()
    }

    private func time(_ row: FollowRowModel?) -> some View {
        ZStack(alignment: .trailing) {
            ForEach(rows.filter { status($0) == nil }) {
                FollowLimitTime(row: $0, isWeek: false, isLive: false, hasMark: false).hidden().frame(height: 0)
            }
            if let row { FollowLimitTime(row: row, isWeek: false, isLive: true, hasMark: false) }
        }
        .fixedSize()
    }
}
