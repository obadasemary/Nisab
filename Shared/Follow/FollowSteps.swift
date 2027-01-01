import SwiftUI

struct FollowSteps: Layout {
    struct Step: Hashable {
        let spacing: CGFloat
        var minimumRowHeight: CGFloat = 0

        var partSpacing: CGFloat { spacing <= 0 && minimumRowHeight == 0 ? 1 : 4 }

        func height(rows: [CGFloat], parts: [CGFloat]) -> CGFloat {
            rows.reduce(0) { $0 + max($1, minimumRowHeight) } + spacing * CGFloat(max(rows.count - 1, 0))
                + parts.reduce(0) { $0 + $1 + partSpacing }
        }
    }

    struct Cache {
        var width: CGFloat?
        var sizes: [CGSize] = []
    }

    let steps: [Step]

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        measure(subviews, width: proposal.width, cache: &cache)
        let (rows, parts) = heights(subviews, cache)
        return CGSize(
            width: cache.sizes.map(\.width).max() ?? 0,
            height: step(rows: rows, parts: parts, limit: proposal.height).height(rows: rows, parts: parts)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        measure(subviews, width: proposal.width, cache: &cache)
        let (rows, parts) = heights(subviews, cache)
        let step = step(rows: rows, parts: parts, limit: bounds.height)
        var top = bounds.minY
        for (index, subview) in subviews.enumerated() {
            let isPart = subview[FollowPart.self]
            let height = isPart ? cache.sizes[index].height : max(cache.sizes[index].height, step.minimumRowHeight)
            if index > 0 { top += isPart ? step.partSpacing : step.spacing }
            subview.place(at: CGPoint(x: bounds.minX, y: top), proposal: ProposedViewSize(width: proposal.width, height: height))
            top += height
        }
    }

    private func step(rows: [CGFloat], parts: [CGFloat], limit: CGFloat?) -> Step {
        let fitting = limit.flatMap { limit in steps.first { $0.height(rows: rows, parts: parts) <= limit + 0.01 } }
        return fitting ?? steps[steps.count - 1]
    }

    private func heights(_ subviews: Subviews, _ cache: Cache) -> (rows: [CGFloat], parts: [CGFloat]) {
        let all = zip(subviews, cache.sizes).map { (isPart: $0[FollowPart.self], height: $1.height) }
        return (all.filter { !$0.isPart }.map(\.height), all.filter(\.isPart).map(\.height))
    }

    private func measure(_ subviews: Subviews, width: CGFloat?, cache: inout Cache) {
        guard cache.sizes.count != subviews.count || cache.width != width else { return }
        cache = Cache(width: width, sizes: subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) })
    }
}

struct FollowPart: LayoutValueKey {
    static let defaultValue = false
}
