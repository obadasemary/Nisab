import NisabCore
import SwiftUI

struct WindowBarView: View {
    let row: WindowRow
    let accent: Color

    @Environment(\.dynamicTypeSize) private var typeSize

    private static let tickFractions: [Double] = [0.2, 0.4, 0.6, 0.8]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if typeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    HStack { titles }
                    VStack(alignment: .leading, spacing: 4) {
                        label
                        percent
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                HStack { titles }
            }
            bar
            if let countdown = row.countdown {
                Text(countdown)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.label)
        .accessibilityValue(accessibilityValue)
    }

    @ViewBuilder
    private var titles: some View {
        label
        Spacer()
        percent
    }

    private var label: some View {
        Text(DisplayText.isolated(row.label))
            .font(.subheadline.weight(.medium))
    }

    private var percent: some View {
        Text(percentText)
            .font(.subheadline.monospacedDigit())
    }

    private var accessibilityValue: String {
        guard let countdown = row.countdown else {
            return String(localized: "\(percentText) used", locale: DisplayLocale.current, comment: "A percentage, such as 42%")
        }
        return String(localized: "\(percentText) used, \(countdown)", locale: DisplayLocale.current, comment: "A percentage, then when the limit resets")
    }

    private var percentText: String {
        DisplayText.percent(row.usedPercent.formatted(.number.precision(.fractionLength(0...1)).locale(DisplayLocale.numbers(for: DisplayLocale.current))))
    }

    private var bar: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let fill = width * min(max(row.usedPercent, 0), 100) / 100
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(accent).frame(width: fill)
                ForEach(Self.tickFractions, id: \.self) { fraction in
                    Rectangle()
                        .fill(.background.opacity(0.7))
                        .frame(width: 1)
                        .offset(x: width * fraction)
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 8)
    }
}
