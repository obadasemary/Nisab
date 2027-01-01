import NisabCore
import SwiftUI

struct FollowCompactStack: View {
    @Environment(\.themeStyle) private var style
    @Environment(\.locale) private var locale
    let row: FollowRowModel
    let showsCountdown: Bool

    static func fits(_ row: FollowRowModel) -> Bool {
        row.week != nil || row.label != nil && row.percent != nil && row.mark != .waiting
    }

    var body: some View {
        LimitedSize(width: 52) {
            ViewThatFits(in: .horizontal) {
                ForEach([12.0, 11, 10, 9, 8.5], id: \.self) { size in
                    lines(size).font(.system(size: size, weight: .semibold))
                }
            }
        }
    }

    private func lines(_ size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let week = row.week {
                if showsCountdown, let range = row.countdown {
                    FollowCompactCountdown(range: range, row: row)
                } else {
                    HStack(spacing: size < 10 ? 2 : 3) {
                        name(row.label)
                        session(size)
                    }
                    .opacity(row.isDimmed ? FollowRowView.dimmed : 1)
                }
                HStack(spacing: size < 10 ? 2 : 3) {
                    name(.week)
                    if week.isUsedUp { hourglass(size) } else { number(week.percent) }
                }
                .opacity(week.isDimmed ? FollowRowView.dimmed : 1)
            } else {
                Group {
                    if let label = row.label { text(label.text(locale)).foregroundStyle(accent) }
                    session(size)
                }
                .opacity(row.isDimmed ? FollowRowView.dimmed : 1)
            }
        }
    }

    private var accent: Color { style.provider(row.provider) }

    @ViewBuilder
    private func session(_ size: CGFloat) -> some View {
        if row.mark == .back {
            Image(systemName: "checkmark").font(.system(size: size * 0.83, weight: .bold)).foregroundStyle(style.good)
        } else if row.mark == .waiting, !row.isBlocked {
            hourglass(size)
        } else {
            HStack(spacing: 1) {
                if row.mark == .old { Image(systemName: "clock.fill").font(.system(size: size * 0.67)) }
                number(row.percent ?? FollowRowModel.unknownPercent)
            }
        }
    }

    private func hourglass(_ size: CGFloat) -> some View {
        Image(systemName: "hourglass").font(.system(size: size * 0.83, weight: .semibold)).foregroundStyle(accent)
    }

    @ViewBuilder
    private func name(_ name: FollowLimitName?) -> some View {
        if let name = name?.shortText(locale) { text(name).foregroundStyle(accent) }
    }

    private func number(_ percent: String) -> some View {
        text(percent).monospacedDigit().privacySensitive()
    }

    private func text(_ text: String) -> some View {
        Text(text).fixedSize()
    }
}

struct FollowCompactCountdown: View {
    @Environment(\.themeStyle) private var style
    let range: ClosedRange<Date>
    let row: FollowRowModel

    var body: some View {
        FollowTimer(range: range, alignment: .center)
            .font(.system(size: FollowTimer.isLong(range) ? 11 : 12, weight: .semibold))
            .fixedSize()
            .foregroundStyle(row.mark == .waiting ? AnyShapeStyle(style.provider(row.provider)) : AnyShapeStyle(.primary))
    }
}
