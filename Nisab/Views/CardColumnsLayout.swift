import SwiftUI

enum CardColumn {
    case full, leading, trailing
}

struct CardColumnsLayout: Layout {
    static let minimumWidth: CGFloat = 640
    static let spacing: CGFloat = 16

    var stacks: Bool

    static func usesColumns(width: CGFloat, stacks: Bool) -> Bool {
        width >= minimumWidth && !stacks
    }

    static func frames(columns: [CardColumn], width: CGFloat, stacks: Bool, height: (Int, CGFloat) -> CGFloat) -> [CGRect] {
        let usesColumns = usesColumns(width: width, stacks: stacks)
        let half = (width - spacing) / 2
        var frames: [CGRect] = []
        var leadingY: CGFloat = 0
        var trailingY: CGFloat = 0
        for (index, column) in columns.enumerated() {
            if !usesColumns || column == .full || isAlone(index, in: columns) {
                let y = max(leadingY, trailingY)
                frames.append(CGRect(x: 0, y: y, width: width, height: height(index, width)))
                leadingY = frames[index].maxY + spacing
                trailingY = leadingY
            } else if column == .leading {
                frames.append(CGRect(x: 0, y: leadingY, width: half, height: height(index, half)))
                leadingY = frames[index].maxY + spacing
            } else {
                frames.append(CGRect(x: half + spacing, y: trailingY, width: half, height: height(index, half)))
                trailingY = frames[index].maxY + spacing
            }
        }
        return frames
    }

    private static func isAlone(_ index: Int, in columns: [CardColumn]) -> Bool {
        let before = columns[..<index].reversed().prefix { $0 != .full }
        let after = columns[index...].prefix { $0 != .full }
        return (before + after).allSatisfy { $0 == columns[index] }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
            ?? subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
        return CGSize(width: width, height: frames(subviews, width: width).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(subviews, width: bounds.width)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(width: frame.width, height: frame.height)
            )
        }
    }

    private func frames(_ subviews: Subviews, width: CGFloat) -> [CGRect] {
        Self.frames(columns: subviews.map { $0[CardColumnKey.self] }, width: width, stacks: stacks) { index, width in
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
    }
}

private struct CardColumnKey: LayoutValueKey {
    static let defaultValue = CardColumn.full
}

extension View {
    func cardColumn(_ column: CardColumn) -> some View {
        layoutValue(key: CardColumnKey.self, value: column)
    }
}
