import NisabCore
import SwiftUI

struct FollowColumnsRow: View {
    enum Content { case headings, row(FollowRowModel) }

    struct Rulers {
        let session: String
        let hasHeadings: Bool
        let percents: FollowRuler
        let weekPercents: FollowRuler
        let times: FollowRuler

        init(_ rows: [FollowRowModel], locale: Locale) {
            let both = rows.filter { $0.week != nil }
            let names = Set(both.compactMap(\.label))
            session = (names.count == 1 ? names.first : .session)?.text(locale) ?? ""
            hasHeadings = !both.isEmpty
            percents = FollowRulers.percents(both)
            weekPercents = FollowRulers.weekPercents(both)
            times = FollowRulers.times(rows.filter { FollowColumnsRow.status($0, locale: locale) == nil }, isWeek: false, locale: locale)
        }
    }

    @Environment(\.locale) private var locale
    @ScaledMetric(relativeTo: .footnote) private var height = 16
    let content: Content
    let rulers: Rulers

    var body: some View {
        switch content {
        case .headings:
            HStack(spacing: 6) {
                Spacer(minLength: 0)
                column(nil, isWeek: false) { heading(rulers.session) }
                column(nil, isWeek: true) { heading(FollowLimitName.week.text(locale)) }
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

    private func status(_ row: FollowRowModel) -> String? { Self.status(row, locale: locale) }

    private static func status(_ row: FollowRowModel, locale: Locale) -> String? {
        row.mark == .waiting && !row.isBlocked && row.percent != nil ? nil : row.shortStatus(locale: locale)
    }

    @ViewBuilder
    private func values(_ row: FollowRowModel) -> some View {
        if let week = row.week {
            column(row, isWeek: false) { FollowPercent(row: row) }
            column(row, isWeek: true) { Text(week.percent).monospacedDigit() }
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

    private func column(_ row: FollowRowModel?, isWeek: Bool, @ViewBuilder content: () -> some View) -> some View {
        ZStack(alignment: .trailing) {
            heading(isWeek ? FollowLimitName.week.text(locale) : rulers.session).hidden().frame(height: 0)
            Group {
                if isWeek {
                    ForEach(rulers.weekPercents.others(than: row)) { Text($0.row.week?.percent ?? "").monospacedDigit() }
                } else {
                    ForEach(rulers.percents.others(than: row)) { FollowPercent(row: $0.row) }
                }
            }
            .hidden()
            .frame(height: 0)
            content()
        }
        .fixedSize()
        .privacySensitive()
    }

    private func time(_ row: FollowRowModel?) -> some View {
        ZStack(alignment: .trailing) {
            ForEach(rulers.times.others(than: row)) {
                FollowLimitTime(row: $0.row, isWeek: false, isLive: false, hasMark: false).hidden().frame(height: 0)
            }
            if let row { FollowLimitTime(row: row, isWeek: false, isLive: true, hasMark: false) }
        }
        .fixedSize()
    }
}
