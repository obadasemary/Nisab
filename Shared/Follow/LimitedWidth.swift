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

struct LimitedHeight: Layout {
    let maximum: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.first?.sizeThatFits(limited(proposal.width)) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: limited(bounds.width))
    }

    private func limited(_ width: CGFloat?) -> ProposedViewSize {
        ProposedViewSize(width: width, height: maximum)
    }
}
