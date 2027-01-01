import NisabCore
import SwiftUI

struct TokenHeatmapSection: View {
    static let cellSize: CGFloat = 11
    static let spacing: CGFloat = 2
    static let levelOpacities: [Double] = [0.25, 0.45, 0.7, 1.0]

    @Environment(\.themeStyle) private var style
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize

    let heatmap: TokenHeatmap

    private var weekCount: Int {
        (heatmap.days.map(\.week).max() ?? -1) + 1
    }

    private var grid: [[HeatmapDay?]] {
        var columns = Array(repeating: [HeatmapDay?](repeating: nil, count: 7), count: weekCount)
        for day in heatmap.days where (1...7).contains(day.weekday) && columns.indices.contains(day.week) {
            columns[day.week][day.weekday - 1] = day
        }
        return columns
    }

    private var caption: String { Self.caption(for: heatmap) }

    static func caption(for heatmap: TokenHeatmap) -> String {
        let tokens = String(localized: "\(CostFormatter.tokens(heatmap.totalTokens)) tokens", locale: DisplayLocale.current, comment: "A short count, such as 1.2M")
        let days = String(localized: "\(heatmap.activeDays) active days", locale: DisplayLocale.current, comment: "Number of days with any usage")
        return DisplayText.joined([tokens, DisplayText.keepingCount(days)], .dot)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Daily tokens")
                .font(.subheadline.weight(.medium))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Self.spacing) {
                    ForEach(Array(grid.enumerated()), id: \.offset) { _, column in
                        VStack(spacing: Self.spacing) {
                            ForEach(0..<7, id: \.self) { row in
                                cell(column[row])
                            }
                        }
                    }
                }
            }
            .defaultScrollAnchor(.trailing)
            .defaultScrollAnchor(sizeClass == .regular ? .leading : .trailing, for: .alignment)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(
                "\(caption), busiest day \(CostFormatter.tokens(heatmap.maxTokens))",
                comment: "Read by VoiceOver: a summary, then the tokens used on the busiest day"
            ))
            Group {
                if typeSize.isAccessibilitySize {
                    ViewThatFits(in: .horizontal) {
                        captionRow
                        VStack(alignment: .leading, spacing: 8) {
                            Text(caption)
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 6) { scale }
                                VStack(alignment: .leading, spacing: 4) {
                                    less
                                    HStack(spacing: 6) { levels }
                                    more
                                }
                            }
                        }
                    }
                } else {
                    captionRow
                }
            }
            .font(.caption)
            .foregroundStyle(.themeSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .detailCard()
    }

    private var captionRow: some View {
        HStack(spacing: 6) {
            Text(caption)
            Spacer()
            scale
        }
    }

    @ViewBuilder
    private var scale: some View {
        less
        levels
        more
    }

    private var less: some View {
        Text("Less", comment: "Start of the color scale: days with fewer tokens").accessibilityHidden(true)
    }

    private var more: some View {
        Text("More", comment: "End of the color scale: days with more tokens").accessibilityHidden(true)
    }

    private var levels: some View {
        ForEach(0..<5, id: \.self) { level in
            cellShape(level: level)
                .frame(width: Self.cellSize, height: Self.cellSize)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func cell(_ day: HeatmapDay?) -> some View {
        Group {
            if let day {
                cellShape(level: day.level)
            } else {
                Color.clear
            }
        }
        .frame(width: Self.cellSize, height: Self.cellSize)
    }

    @ViewBuilder
    private func cellShape(level: Int?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 2, style: .continuous)
        switch level {
        case nil:
            shape.stroke(style.secondaryColor.opacity(0.3), lineWidth: 0.5)
        case 0:
            shape.fill(style.secondaryColor.opacity(0.15))
        case let level?:
            shape.fill(style.tintColor.opacity(Self.levelOpacities[min(max(level, 1), 4) - 1]))
        }
    }
}
