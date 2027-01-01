import NisabCore
import SwiftUI

struct ReturnModel: Equatable {
    let title: String
    let status: String
    let time: String?
    let spoken: String

    init(_ item: PlannedReturn, isLate: Bool, locale: Locale) {
        let clock = FollowText.clock(item.resetsAt, locale)
        title = item.provider.prefix(1).uppercased() + item.provider.dropFirst()
        if isLate {
            status = FollowText.backSince(clock, locale)
            time = nil
            spoken = DisplayText.joined([title, status], .comma, locale: locale)
        } else {
            let text = FollowText.status(.shouldBeBack, isSession: true, locale)
            status = text.prefix(1).uppercased(with: locale) + text.dropFirst()
            time = clock
            spoken = DisplayText.joined([title, text, clock], .comma, locale: locale)
        }
    }
}

private struct ReturnMark: View {
    @Environment(\.themeStyle) private var style
    let size: CGFloat

    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .resizable()
            .scaledToFit()
            .foregroundStyle(style.good)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct ReturnCompactView: View {
    @Environment(\.locale) private var locale
    let item: PlannedReturn
    let isLate: Bool
    let side: FollowCompactView.Side
    var isNarrow = false

    var body: some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ReturnModel(item, isLate: isLate, locale: locale).spoken)
            .accessibilityHidden(side == .trailing)
    }

    @ViewBuilder
    private var content: some View {
        if side != .trailing {
            ReturnMark(size: side == .minimal || isNarrow ? 24 : 22)
        } else if !isNarrow {
            Text("Back", tableName: "Shared", comment: "Dynamic Island: beside a check mark. The provider can probably be used again. Very little room")
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: 52)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ReturnLockScreenView: View {
    @Environment(\.locale) private var locale
    let item: PlannedReturn
    let isLate: Bool
    var place = FollowPlace.lockScreen

    var body: some View {
        let model = ReturnModel(item, isLate: isLate, locale: locale)
        HStack(spacing: 12) {
            ReturnMark(size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(model.status)
                    .font(.subheadline)
                    .foregroundStyle(.themeSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let time = model.time {
                Text(time)
                    .font(.headline)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .padding(place.padding)
        .padding(.horizontal, place.cornerInset)
        .padding(.bottom, place.cornerInset)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.spoken)
    }
}
