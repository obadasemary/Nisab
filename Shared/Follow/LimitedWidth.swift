import SwiftUI

struct LimitedWidth<Content: View>: View {
    @ViewBuilder let content: (Bool) -> Content

    var body: some View {
        #if canImport(SwiftUI, _version: 8.0.85)
        if #available(iOS 27.0, *) {
            LimitedWidthReader(content: content)
        } else {
            content(false)
        }
        #else
        content(false)
        #endif
    }
}

#if canImport(SwiftUI, _version: 8.0.85)
@available(iOS 27.0, *)
private struct LimitedWidthReader<Content: View>: View {
    @Environment(\.isDynamicIslandLimitedInWidth) private var isLimited
    @ViewBuilder let content: (Bool) -> Content

    var body: some View {
        content(isLimited)
    }
}
#endif

struct LimitedSize: Layout {
    var width: CGFloat = .infinity
    var height: CGFloat = .infinity

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(limited(proposal)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: limited(ProposedViewSize(width: bounds.width, height: proposal.height)))
    }

    private func limited(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(
            width: width.isFinite ? min(proposal.width ?? width, width) : proposal.width,
            height: height.isFinite ? height : proposal.height
        )
    }
}
